import XCTest
@testable import ZeroControlMac

@MainActor
final class ServerStatusViewModelTests: XCTestCase {
    private var sut: ServerStatusViewModel!
    private var serverManager: ServerManager!

    override func setUp() async throws {
        URLProtocol.registerClass(MockURLProtocol.self)
        MockURLProtocol.reset()
        serverManager = ServerManager()
        for server in serverManager.servers {
            serverManager.remove(server)
        }
        sut = ServerStatusViewModel(serverManager: serverManager)
    }

    override func tearDown() {
        sut.stopPolling()
        URLProtocol.unregisterClass(MockURLProtocol.self)
        MockURLProtocol.reset()
    }

    // MARK: - Helpers

    @discardableResult
    private func addTestServer(url: String = "http://status-test.local") -> ServerConnection {
        let server = ServerConnection(id: UUID().uuidString, name: "Test", url: url)
        serverManager.add(server)
        return server
    }

    private func d(_ json: String) -> Data { json.data(using: .utf8)! }

    // MARK: - pollAll

    func testPollAll_emptyServers_leavesStatusesEmpty() async {
        await sut.pollAll()
        XCTAssertTrue(sut.statuses.isEmpty)
    }

    func testPollAll_healthy_withVersion() async {
        let server = addTestServer()
        MockURLProtocol.requestHandlers["/health"] = (
            d(#"{"paired":true,"runtime":{"components":{"core":{"status":"ok"}}}}"#), 200
        )
        MockURLProtocol.requestHandlers["/api/status"] = (
            d(#"{"version":"0.8.0","model":"claude-3-5-sonnet-20241022","autonomy":"full"}"#), 200
        )

        await sut.pollAll()

        if case .healthy(let version) = sut.statuses[server.id] {
            XCTAssertEqual(version, "0.8.0")
        } else {
            XCTFail("Expected .healthy(version: \"0.8.0\"), got \(String(describing: sut.statuses[server.id]))")
        }
    }

    func testPollAll_healthy_statusFails_versionNil() async {
        let server = addTestServer()
        MockURLProtocol.requestHandlers["/health"] = (
            d(#"{"paired":true,"runtime":{"components":{"core":{"status":"ok"}}}}"#), 200
        )
        MockURLProtocol.requestHandlers["/api/status"] = (Data(), 500)

        await sut.pollAll()

        if case .healthy(let version) = sut.statuses[server.id] {
            XCTAssertNil(version)
        } else {
            XCTFail("Expected .healthy(version: nil), got \(String(describing: sut.statuses[server.id]))")
        }
    }

    func testPollAll_degraded_componentError() async {
        let server = addTestServer()
        MockURLProtocol.requestHandlers["/health"] = (
            d(#"{"paired":true,"runtime":{"components":{"discord":{"status":"error","last_error":"reconnect failed"}}}}"#),
            200
        )

        await sut.pollAll()

        if case .degraded(let component, let detail) = sut.statuses[server.id] {
            XCTAssertEqual(component, "discord")
            XCTAssertEqual(detail, "reconnect failed")
        } else {
            XCTFail("Expected .degraded, got \(String(describing: sut.statuses[server.id]))")
        }
    }

    func testPollAll_degraded_noLastError() async {
        let server = addTestServer()
        MockURLProtocol.requestHandlers["/health"] = (
            d(#"{"paired":true,"runtime":{"components":{"telegram":{"status":"disconnected"}}}}"#),
            200
        )

        await sut.pollAll()

        if case .degraded(let component, let detail) = sut.statuses[server.id] {
            XCTAssertEqual(component, "telegram")
            XCTAssertNil(detail)
        } else {
            XCTFail("Expected .degraded, got \(String(describing: sut.statuses[server.id]))")
        }
    }

    func testPollAll_offline_http500() async {
        let server = addTestServer()
        MockURLProtocol.requestHandlers["/health"] = (Data(), 500)

        await sut.pollAll()

        if case .offline(let msg) = sut.statuses[server.id] {
            XCTAssertTrue(msg.contains("500"), "Expected '500' in message, got: \(msg)")
        } else {
            XCTFail("Expected .offline, got \(String(describing: sut.statuses[server.id]))")
        }
    }

    func testPollAll_offline_http401() async {
        let server = addTestServer()
        MockURLProtocol.requestHandlers["/health"] = (Data(), 401)

        await sut.pollAll()

        if case .offline(let msg) = sut.statuses[server.id] {
            XCTAssertTrue(msg.contains("401"), "Expected '401' in message, got: \(msg)")
        } else {
            XCTFail("Expected .offline, got \(String(describing: sut.statuses[server.id]))")
        }
    }

    func testPollAll_multipleServers_allReceiveStatus() async {
        let s1 = addTestServer(url: "http://server1.local")
        let s2 = addTestServer(url: "http://server2.local")
        MockURLProtocol.requestHandlers["/health"] = (d(#"{"paired":true}"#), 200)
        MockURLProtocol.requestHandlers["/api/status"] = (d(#"{"version":"0.8.0"}"#), 200)

        await sut.pollAll()

        XCTAssertNotNil(sut.statuses[s1.id])
        XCTAssertNotNil(sut.statuses[s2.id])
    }

    func testPollAll_multipleServers_perURLRouting() async {
        let s1 = addTestServer(url: "http://healthy.local")
        let s2 = addTestServer(url: "http://degraded.local")

        MockURLProtocol.requestHandlers["healthy.local/health"] = (
            d(#"{"paired":true,"runtime":{"components":{"core":{"status":"ok"}}}}"#), 200
        )
        MockURLProtocol.requestHandlers["healthy.local/api/status"] = (
            d(#"{"version":"1.0.0"}"#), 200
        )
        MockURLProtocol.requestHandlers["degraded.local/health"] = (
            d(#"{"paired":true,"runtime":{"components":{"net":{"status":"warning"}}}}"#), 200
        )

        await sut.pollAll()

        if case .healthy = sut.statuses[s1.id] { /* ok */ } else {
            XCTFail("s1 expected .healthy, got \(String(describing: sut.statuses[s1.id]))")
        }
        if case .degraded(let c, _) = sut.statuses[s2.id] {
            XCTAssertEqual(c, "net")
        } else {
            XCTFail("s2 expected .degraded(net), got \(String(describing: sut.statuses[s2.id]))")
        }
    }

    // MARK: - startPolling / stopPolling

    func testStartPolling_firesAtLeastOnePoll() async throws {
        let server = addTestServer()
        MockURLProtocol.requestHandlers["/health"] = (d(#"{"paired":true}"#), 200)
        MockURLProtocol.requestHandlers["/api/status"] = (d(#"{"version":"0.8.0"}"#), 200)

        sut.startPolling(interval: 60)
        try await Task.sleep(nanoseconds: 500_000_000) // 0.5 s

        XCTAssertNotNil(sut.statuses[server.id])
    }

    func testStopPolling_doesNotHang() async throws {
        addTestServer()
        MockURLProtocol.requestHandlers["/health"] = (d(#"{"paired":true}"#), 200)
        MockURLProtocol.requestHandlers["/api/status"] = (d(#"{"version":"0.8.0"}"#), 200)

        sut.startPolling(interval: 0.05) // 50 ms
        try await Task.sleep(nanoseconds: 150_000_000) // 0.15 s
        sut.stopPolling() // should return without hanging
    }

    func testStartPolling_replacesExistingLoop() async throws {
        let server = addTestServer()
        MockURLProtocol.requestHandlers["/health"] = (d(#"{"paired":true}"#), 200)
        MockURLProtocol.requestHandlers["/api/status"] = (d(#"{"version":"0.8.0"}"#), 200)

        sut.startPolling(interval: 60)
        sut.startPolling(interval: 60) // must not deadlock or hang

        try await Task.sleep(nanoseconds: 300_000_000) // 0.3 s
        XCTAssertNotNil(sut.statuses[server.id])
    }

    // MARK: - ServerHealthStatus unit tests

    func testServerHealthStatus_isHealthy() {
        XCTAssertTrue(ServerHealthStatus.healthy(version: "1.0").isHealthy)
        XCTAssertTrue(ServerHealthStatus.healthy(version: nil).isHealthy)
        XCTAssertFalse(ServerHealthStatus.unknown.isHealthy)
        XCTAssertFalse(ServerHealthStatus.degraded(component: "x", detail: nil).isHealthy)
        XCTAssertFalse(ServerHealthStatus.offline(error: "err").isHealthy)
    }

    func testServerHealthStatus_labels() {
        XCTAssertEqual(ServerHealthStatus.unknown.label, "Unknown")
        XCTAssertEqual(ServerHealthStatus.healthy(version: nil).label, "Online")
        XCTAssertEqual(ServerHealthStatus.healthy(version: "1.0").label, "Online")
        XCTAssertEqual(ServerHealthStatus.degraded(component: "net", detail: nil).label, "Degraded (net)")
        XCTAssertEqual(ServerHealthStatus.degraded(component: "net", detail: "err").label, "Degraded (net)")
        XCTAssertEqual(ServerHealthStatus.offline(error: "timeout").label, "Offline")
    }

    func testServerHealthStatus_equatable() {
        XCTAssertEqual(ServerHealthStatus.unknown, .unknown)
        XCTAssertEqual(ServerHealthStatus.healthy(version: "1.0"), .healthy(version: "1.0"))
        XCTAssertNotEqual(ServerHealthStatus.healthy(version: "1.0"), .healthy(version: "2.0"))
        XCTAssertEqual(
            ServerHealthStatus.degraded(component: "a", detail: "b"),
            .degraded(component: "a", detail: "b")
        )
        XCTAssertNotEqual(
            ServerHealthStatus.degraded(component: "a", detail: "b"),
            .degraded(component: "a", detail: nil)
        )
        XCTAssertEqual(ServerHealthStatus.offline(error: "x"), .offline(error: "x"))
        XCTAssertNotEqual(ServerHealthStatus.offline(error: "x"), .offline(error: "y"))
    }
}

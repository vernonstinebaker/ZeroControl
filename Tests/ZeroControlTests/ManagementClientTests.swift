import XCTest
@testable import ZeroControlMac

@MainActor
final class ManagementClientTests: XCTestCase {
    private var client: ManagementClient!

    override func setUp() {
        MockURLProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = ManagementClient(
            baseURL: "http://test.local",
            token: "test-token",
            session: URLSession(configuration: config)
        )
    }

    func testFetchHealth() async throws {
        MockURLProtocol.responseData = """
        {"paired":true,"runtime":{"components":{"discord":{"status":"ok"}}}}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let health = try await client.fetchHealth()
        XCTAssertTrue(health.paired ?? false)
        XCTAssertEqual(health.runtime?.components?["discord"]?.status, "ok")
    }

    func testFetchStatus() async throws {
        MockURLProtocol.responseData = """
        {"version":"0.7.5","model":"minimax-m2.7","autonomy":"full"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let status = try await client.fetchStatus()
        XCTAssertEqual(status["version"] as? String, "0.7.5")
    }

    func testHTTPError() async {
        MockURLProtocol.responseData = Data()
        MockURLProtocol.statusCode = 500
        do {
            _ = try await client.fetchHealth()
            XCTFail("Expected error")
        } catch let error as ManagementError {
            if case let .httpError(code, _) = error { XCTAssertEqual(code, 500) }
            else { XCTFail("Wrong error type") }
        } catch { XCTFail("Unexpected: \(error)") }
    }

    func testGetConfigProperty() async throws {
        MockURLProtocol.responseData = """
        {"path":"default_temperature","value":0.7,"warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let value = try await client.getConfigProperty("default_temperature")
        XCTAssertEqual(value?.doubleValue, 0.7)
    }

    func testGetConfigPropertyReturnsString() async throws {
        MockURLProtocol.responseData = """
        {"path":"agents.defaults.model.primary","value":"gpt-4o","warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let value = try await client.getConfigProperty("agents.defaults.model.primary")
        XCTAssertEqual(value?.stringValue, "gpt-4o")
    }

    func testSetConfigProperty() async throws {
        MockURLProtocol.responseData = """
        {"path":"default_temperature","value":0.5,"warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.setConfigProperty(path: "default_temperature", value: PropValue(0.5))

        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertTrue(request.url?.path.hasSuffix("/api/config/prop") ?? false)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(request.httpBody, "PUT request must have body")
        let json = try JSONSerialization.jsonObject(with: body)
        let dict = try XCTUnwrap(json as? [String: Any])
        XCTAssertEqual(dict["path"] as? String, "default_temperature")
        XCTAssertEqual(dict["value"] as? Double, 0.5)
    }

    func testResetConfigProperty() async throws {
        MockURLProtocol.responseData = """
        {"path":"default_temperature","value":1.0,"warnings":["reset to default"]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.resetConfigProperty("default_temperature")

        let request = MockURLProtocol.lastRequest
        XCTAssertEqual(request?.httpMethod, "DELETE")
    }

    func testSetConfigArrayProperty() async throws {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.allowed_commands","value":["git","npm"],"warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.setConfigArrayProperty(
            path: "risk_profiles.default.allowed_commands",
            values: ["git", "npm"]
        )

        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "PUT")
        let body = try XCTUnwrap(request.httpBody)
        let json = try JSONSerialization.jsonObject(with: body)
        let dict = try XCTUnwrap(json as? [String: Any])
        XCTAssertEqual(dict["path"] as? String, "risk_profiles.default.allowed_commands")
        XCTAssertEqual(dict["value"] as? [String], ["git", "npm"])
    }

    func testListModelProviders() async throws {
        MockURLProtocol.responseData = """
        {"model_providers":[{"name":"openai","display_name":"OpenAI","local":false},{"name":"ollama","display_name":"Ollama","local":true}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let providers = try await client.listModelProviders()
        XCTAssertEqual(providers.count, 2)
        XCTAssertEqual(providers.first?.name, "openai")
        XCTAssertTrue(providers.last?.local ?? false)
    }

    func testListSessions() async throws {
        MockURLProtocol.responseData = """
        {"sessions":[{"session_id":"s1","session_key":"gw_s1","created_at":"2026-01-01T00:00:00Z","last_activity":"2026-01-01T01:00:00Z","message_count":5,"agent_alias":"default"}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let sessions = try await client.listSessions()
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions.first?.sessionId, "s1")
        XCTAssertEqual(sessions.first?.agentAlias, "default")
    }

    func testDeleteSession() async throws {
        MockURLProtocol.responseData = """
        {"status":"ok","deleted":true}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.deleteSession(id: "gw_s1")
        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "DELETE")
    }

    func testAbortSession() async throws {
        MockURLProtocol.responseData = """
        {"status":"ok"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.abortSession(id: "gw_s1")
        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertTrue(request.url?.path.hasSuffix("/abort") ?? false)
    }

    func testListMemory() async throws {
        MockURLProtocol.responseData = """
        {"entries":[{"id":"mem1","key":"test-key","content":"test content","category":"core","timestamp":"2026-01-01T00:00:00Z"}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let entries = try await client.listMemory()
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.key, "test-key")
        XCTAssertEqual(entries.first?.content, "test content")
    }

    func testStoreMemory() async throws {
        MockURLProtocol.responseData = """
        {"status":"ok"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.storeMemory(key: "k", content: "c", category: "core")

        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertTrue(request.url?.path.hasSuffix("/api/memory") ?? false)
    }

    func testDeleteMemory() async throws {
        MockURLProtocol.responseData = """
        {"status":"ok","deleted":1}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.deleteMemory(key: "test-key")

        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "DELETE")
    }

    func testListChannels() async throws {
        MockURLProtocol.responseData = """
        {"channels":[{"name":"discord.main","type":"discord","alias":"main","owning_agent":"default","enabled":true,"status":"active","health":"healthy","message_count":0}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let channels = try await client.listChannels()
        XCTAssertEqual(channels.count, 1)
        XCTAssertEqual(channels.first?.type, "discord")
        XCTAssertEqual(channels.first?.owningAgent, "default")
    }

    func testCheckReloadStatus() async throws {
        MockURLProtocol.responseData = """
        {"pending_reload":true}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let pending = try await client.checkReloadStatus()
        XCTAssertTrue(pending)
    }
}

// MARK: - MockURLProtocol (extended)

final class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var responseData = Data()
    nonisolated(unsafe) static var statusCode = 200
    nonisolated(unsafe) static var lastRequest: URLRequest?

    static func reset() {
        responseData = Data()
        statusCode = 200
        lastRequest = nil
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func stopLoading() {}
    override func startLoading() {
        let captured = request
        Self.lastRequest = captured

        // Reconstruct httpBody from httpBodyStream if needed
        if captured.httpBody == nil, let stream = captured.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            let bufferSize = 4096
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
            defer { buffer.deallocate() }
            while stream.hasBytesAvailable {
                let bytesRead = stream.read(buffer, maxLength: bufferSize)
                guard bytesRead > 0 else { break }
                data.append(buffer, count: bytesRead)
            }
            var mutableRequest = captured
            mutableRequest.httpBody = data
            Self.lastRequest = mutableRequest
        }

        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: Self.statusCode,
            httpVersion: nil,
            headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.responseData)
        client?.urlProtocolDidFinishLoading(self)
    }
}
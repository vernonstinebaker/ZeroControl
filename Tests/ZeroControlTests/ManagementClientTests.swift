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
}

final class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var responseData = Data()
    nonisolated(unsafe) static var statusCode = 200

    static func reset() {
        responseData = Data()
        statusCode = 200
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func stopLoading() {}
    override func startLoading() {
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

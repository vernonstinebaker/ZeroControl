import XCTest
@testable import ZeroControlMac

@MainActor
final class AgentConfigViewModelTests: XCTestCase {
    private var mockClient: ManagementClient!
    private var viewModel: AgentConfigViewModel!

    override func setUp() {
        MockURLProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        mockClient = ManagementClient(baseURL: "http://test", token: "tok", session: session)
        viewModel = AgentConfigViewModel(client: mockClient)
    }

    // MARK: - Load

    func testLoadSuccess() async {
        // Single universal response satisfies all 8 parallel fetches non-deterministically:
        // - getConfigProperty* → {"value": ...} → PropValue
        // - checkReloadStatus → {"pending_reload": false}
        // - getApiStatus → StatusResponse (all fields optional → all nil; uses try?)
        MockURLProtocol.responseData = jsonData(["value": "gpt-4", "pending_reload": false])
        MockURLProtocol.statusCode = 200
        await viewModel.load()
        XCTAssertTrue(viewModel.isLoaded)
    }

    func testLoadFailure() async {
        MockURLProtocol.responseData = Data()
        MockURLProtocol.statusCode = 500
        await viewModel.load()
        XCTAssertFalse(viewModel.isLoaded)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    // MARK: - Setters

    func testSetTemperature() async {
        // Provider must be known before the setter can build the dynamic config path.
        await primeWithProvider()

        MockURLProtocol.responseData = jsonData(["message": "OK", "success": true, "reload_id": "r-1"])
        MockURLProtocol.statusCode = 200

        await viewModel.setTemperature(0.5)
        XCTAssertEqual(viewModel.config.temperature, 0.5)
        XCTAssertNotNil(viewModel.confirmationMessage)
    }

    func testSetPrimaryModel() async {
        // Provider must be known before the setter can build the dynamic config path.
        await primeWithProvider()

        MockURLProtocol.responseData = jsonData(["message": "OK", "success": true, "reload_id": "r-1"])
        MockURLProtocol.statusCode = 200

        await viewModel.setPrimaryModel("claude-3")
        XCTAssertEqual(viewModel.config.primaryModel, "claude-3")
    }

    func testSetPrimaryModelEmptyIgnored() async {
        await viewModel.setPrimaryModel("")
        XCTAssertEqual(viewModel.config.primaryModel, "")
    }

    func testSetMaxToolIterations() async {
        MockURLProtocol.responseData = jsonData(["message": "OK", "success": true, "reload_id": "r-1"])
        MockURLProtocol.statusCode = 200

        await viewModel.setMaxToolIterations(50)
        XCTAssertEqual(viewModel.config.maxToolIterations, 50)
    }

    func testSetMessageTimeout() async {
        MockURLProtocol.responseData = jsonData(["message": "OK", "success": true, "reload_id": "r-1"])
        MockURLProtocol.statusCode = 200

        await viewModel.setMessageTimeout(600)
        XCTAssertEqual(viewModel.config.messageTimeoutSecs, 600)
    }

    func testSetCompactContext() async {
        await viewModel.setCompactContext(true)
        XCTAssertTrue(viewModel.config.compactContext)
    }

    func testSetCompactionThreshold() async {
        await viewModel.setCompactionThreshold(16000)
        XCTAssertEqual(viewModel.config.compactionThreshold, 16000)
    }

    // MARK: - Error Handling

    func testSetPropertyAPIError() async {
        // Prime provider so the guard passes and we hit the actual HTTP error path.
        await primeWithProvider()

        MockURLProtocol.responseData = jsonData(["error": "internal"])
        MockURLProtocol.statusCode = 500

        await viewModel.setTemperature(0.5)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func testReloadPendingAfterNonHotReloadChange() async {
        await viewModel.setCompactContext(true)
        XCTAssertTrue(viewModel.pendingReload)
    }

    func testReloadClearsPendingReload() async {
        // Set up pending reload state.
        await viewModel.setCompactContext(true)
        XCTAssertTrue(viewModel.pendingReload)

        MockURLProtocol.responseData = jsonData(["success": true, "message": "Daemon reloaded."])
        MockURLProtocol.statusCode = 200
        await viewModel.reload()

        XCTAssertFalse(viewModel.pendingReload)
        XCTAssertEqual(viewModel.confirmationMessage, "Daemon reloaded.")
    }

    func testReloadAPIErrorSetsErrorMessage() async {
        MockURLProtocol.responseData = jsonData(["error": "unauthorized"])
        MockURLProtocol.statusCode = 401
        await viewModel.reload()
        XCTAssertNotNil(viewModel.errorMessage)
        XCTAssertTrue(viewModel.pendingReload == false) // no state change on error
    }

    // MARK: - 404 on optional config path

    func testLoadWith404CompactionThresholdStillSucceeds() async throws {
        // The compactionThreshold path (source-max-chars) returns 404 on real v0.8 servers.
        // getConfigPropertyOptional must return nil, and load must still succeed with the
        // default value of 8000.
        try MockURLProtocol.requestHandlers["source-max-chars"] =
            (XCTUnwrap("Not Found".data(using: .utf8)), 404)
        MockURLProtocol.responseData = jsonData(["value": 10, "pending_reload": false])
        MockURLProtocol.statusCode = 200

        await viewModel.load()

        XCTAssertTrue(viewModel.isLoaded, "isLoaded must be true even when compactionThreshold returns 404")
        XCTAssertEqual(
            viewModel.config.compactionThreshold,
            8000,
            "compactionThreshold must use default 8000 when path is absent (404)"
        )
        XCTAssertNil(viewModel.errorMessage, "No error should be surfaced for missing optional config path")
    }

    // MARK: - Helpers

    /// Runs a full load() with a mocked /api/status response that advertises the given
    /// provider alias.  After returning, config.provider is set and MockURLProtocol is
    /// reset so the caller can install its own mock responses.
    private func primeWithProvider(_ provider: String = "anthropic.custom") async {
        MockURLProtocol.requestHandlers["/api/status"] = (
            jsonData(["model_provider": provider, "model": "claude-3-5-sonnet-20241022", "temperature": 0.4]),
            200
        )
        // All other parallel fetches (config props + reload status) fall through to
        // the universal fallback below.
        MockURLProtocol.responseData = jsonData(["value": 10, "pending_reload": false])
        MockURLProtocol.statusCode = 200
        await viewModel.load()
        MockURLProtocol.reset()
    }

    private func jsonData(_ value: Any) -> Data {
        try! JSONSerialization.data(withJSONObject: value)
    }
}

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
        MockURLProtocol.responseData = jsonData(["value": ["raw": "gpt-4"]])
        MockURLProtocol.statusCode = 200
        MockURLProtocol.responseQueue = [
            jsonData(["value": ["raw": "gpt-4"]]),
            jsonData(["value": 0.7]),
            jsonData(["value": 25]),
            jsonData(["value": 300]),
            jsonData(["value": false]),
            jsonData(["value": 8000]),
            jsonData(["pending_reload": false]),
        ]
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
        MockURLProtocol.responseData = jsonData(["message": "OK", "success": true, "reload_id": "r-1"])
        MockURLProtocol.statusCode = 200

        await viewModel.setTemperature(0.5)
        XCTAssertEqual(viewModel.config.temperature, 0.5)
        XCTAssertNotNil(viewModel.confirmationMessage)
    }

    func testSetPrimaryModel() async {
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
        MockURLProtocol.responseData = jsonData(["error": "internal"])
        MockURLProtocol.statusCode = 500

        await viewModel.setTemperature(0.5)
        XCTAssertNotNil(viewModel.errorMessage)
    }

    func testReloadPendingAfterNonHotReloadChange() async {
        await viewModel.setCompactContext(true)
        XCTAssertTrue(viewModel.pendingReload)
    }

    // MARK: - Helpers

    private func jsonData(_ value: Any) -> Data {
        try! JSONSerialization.data(withJSONObject: value)
    }
}

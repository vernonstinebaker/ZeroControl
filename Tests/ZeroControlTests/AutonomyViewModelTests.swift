import XCTest
@testable import ZeroControlMac

@MainActor
final class AutonomyViewModelTests: XCTestCase {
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

    func testLoadSetsDefaults() async throws {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.level","value":"supervised","warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = AutonomyViewModel(client: client)
        await vm.load()

        XCTAssertTrue(vm.isLoaded)
        XCTAssertEqual(vm.config.level, "supervised")
    }

    func testSetLevel() async throws {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.level","value":"full","warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = AutonomyViewModel(client: client)
        await vm.setLevel("full")

        XCTAssertEqual(vm.config.level, "full")
        // Verify the PUT request was made
        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "PUT")
    }

    func testSetAllowedCommands() async throws {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.allowed_commands","value":["git","npm"],"warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = AutonomyViewModel(client: client)
        await vm.setAllowedCommands(["git", "npm"])

        XCTAssertEqual(vm.config.allowedCommands, ["git", "npm"])
    }

    func testErrorPropagates() async {
        MockURLProtocol.responseData = Data()
        MockURLProtocol.statusCode = 500

        let vm = AutonomyViewModel(client: client)
        await vm.setLevel("full")

        XCTAssertNotNil(vm.errorMessage)
    }

    func testLoadLoadingState() async {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.level","value":"restricted","warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = AutonomyViewModel(client: client)
        XCTAssertFalse(vm.isLoading)
        XCTAssertFalse(vm.isLoaded)

        await vm.load()
        XCTAssertFalse(vm.isLoading)
        XCTAssertTrue(vm.isLoaded)
    }

    func testSetSafetyToggle() async throws {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.block_high_risk_commands","value":true,"warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = AutonomyViewModel(client: client)
        await vm.setBlockHighRiskCommands(true)
        XCTAssertTrue(vm.config.blockHighRiskCommands)
    }

    func testMaxActionsPerHour() async throws {
        MockURLProtocol.responseData = """
        {"path":"runtime_profiles.default.max_actions_per_hour","value":50,"warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = AutonomyViewModel(client: client)
        XCTAssertEqual(vm.config.maxActionsPerHour, 20) // default
        await vm.setMaxActionsPerHour(50)
        XCTAssertEqual(vm.config.maxActionsPerHour, 50)
    }

    func testConfigDefaults() {
        let vm = AutonomyViewModel(client: client)
        XCTAssertEqual(vm.config.level, "supervised")
        XCTAssertTrue(vm.config.blockHighRiskCommands)
        XCTAssertTrue(vm.config.requireApprovalForMediumRisk)
        XCTAssertEqual(vm.config.maxActionsPerHour, 20)
        XCTAssertTrue(vm.config.allowedCommands.isEmpty)
    }
}

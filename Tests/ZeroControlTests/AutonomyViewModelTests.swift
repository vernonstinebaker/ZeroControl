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

    // MARK: - profilesMissing

    func testLoadWith404SetsProfilesMissingAndStillLoads() async {
        // All config paths return 404 → all optional fetches return nil.
        // The VM must still reach isLoaded=true and set profilesMissing=true.
        MockURLProtocol.responseData = "Not Found".data(using: .utf8)!
        MockURLProtocol.statusCode = 404

        let vm = AutonomyViewModel(client: client)
        await vm.load()

        XCTAssertTrue(vm.isLoaded, "isLoaded must be true even when profiles are missing")
        XCTAssertTrue(vm.profilesMissing, "profilesMissing must be true when level returns 404")
        XCTAssertNil(vm.errorMessage, "No error should be surfaced for missing optional profiles")
    }

    func testLoadWith200ProfileClearsMissingFlag() async {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.level","value":"supervised","warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = AutonomyViewModel(client: client)
        await vm.load()

        XCTAssertTrue(vm.isLoaded)
        XCTAssertFalse(vm.profilesMissing, "profilesMissing must be false when level is present")
    }

    // MARK: - pendingReload tracking

    func testPendingReloadSetAfterSetLevel() async {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.level","value":"full","warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = AutonomyViewModel(client: client)
        await vm.setLevel("full")
        XCTAssertTrue(vm.pendingReload, "setLevel must set pendingReload=true (requires daemon restart)")
    }

    func testPendingReloadSetAfterSetAllowedCommands() async {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.allowed_commands","value":["git"],"warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = AutonomyViewModel(client: client)
        await vm.setAllowedCommands(["git"])
        XCTAssertTrue(vm.pendingReload)
    }

    func testReloadClearsPendingReload() async {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.level","value":"full","warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let vm = AutonomyViewModel(client: client)
        await vm.setLevel("full")
        XCTAssertTrue(vm.pendingReload)

        MockURLProtocol.responseData = """
        {"success":true,"message":"Daemon reloaded."}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        await vm.reload()

        XCTAssertFalse(vm.pendingReload)
        XCTAssertEqual(vm.confirmationMessage, "Daemon reloaded.")
    }

    func testReloadAPIErrorSetsErrorMessage() async {
        MockURLProtocol.responseData = "Forbidden".data(using: .utf8)!
        MockURLProtocol.statusCode = 403

        let vm = AutonomyViewModel(client: client)
        await vm.reload()
        XCTAssertNotNil(vm.errorMessage)
    }
}

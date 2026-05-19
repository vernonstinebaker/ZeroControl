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
}

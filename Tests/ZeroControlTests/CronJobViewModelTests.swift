import XCTest
@testable import ZeroControlMac

@MainActor
final class CronJobViewModelTests: XCTestCase {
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

    func testListJobs() async throws {
        MockURLProtocol.responseData = """
        {"jobs":[{"id":"job1","name":"test","expression":"0 * * * *","command":"ls","prompt":null,"job_type":"shell","model":null,"agent_alias":"default","enabled":true,"session_target":null,"delete_after_run":false,"delivery":null,"allowed_tools":null,"created_at":"2026-01-01T00:00:00Z","next_run":"2026-01-01T01:00:00Z","last_run":null,"last_status":null,"last_output":null}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = CronJobViewModel(client: client)
        await vm.load()

        XCTAssertEqual(vm.jobs.count, 1)
        XCTAssertEqual(vm.jobs.first?.name, "test")
        XCTAssertEqual(vm.jobs.first?.expression, "0 * * * *")
    }

    func testDeleteJob() async throws {
        MockURLProtocol.responseData = """
        {"status":"ok"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = CronJobViewModel(client: client)
        vm.jobs = [CronJob(id: "job1", name: "test", expression: "0 * * * *",
                            command: "ls", prompt: nil, jobType: "shell", model: nil,
                            agentAlias: "default", enabled: true,
                            sessionTarget: nil, deleteAfterRun: false, delivery: nil,
                            allowedTools: nil, createdAt: nil, nextRun: nil,
                            lastRun: nil, lastStatus: nil, lastOutput: nil)]

        await vm.delete(id: "job1")
        XCTAssertTrue(vm.jobs.isEmpty)
        XCTAssertNotNil(vm.confirmationMessage)
    }

    func testRunJob() async throws {
        MockURLProtocol.responseData = """
        {"status":"ok","job_id":"job1","success":true,"output":"done"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let vm = CronJobViewModel(client: client)
        await vm.runNow(id: "job1")

        XCTAssertNotNil(vm.confirmationMessage)
        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertTrue(request.url?.path.hasSuffix("/run") ?? false)
    }
}

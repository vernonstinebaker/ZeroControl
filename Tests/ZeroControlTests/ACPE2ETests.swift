import XCTest
@testable import ZeroControlMac

@MainActor
final class ACPE2ETests: XCTestCase {
    private var client: ACPClient!

    override func setUp() async throws {
        // Skip the entire suite when the zeroclaw Docker container is not running.
        let available = (try? dockerContainerRunning()) ?? false
        try XCTSkipUnless(available, "ACPE2E tests require the 'zeroclaw' Docker container to be running")
        client = ACPClient()
    }

    /// Returns `true` when the `zeroclaw` Docker container is up and reachable.
    private nonisolated func dockerContainerRunning() throws -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/local/bin/docker")
        task.arguments = ["ps", "--filter", "name=zeroclaw", "--format", "{{.Names}}"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = Pipe() // suppress stderr
        try task.run()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { return false }
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return output.contains("zeroclaw")
    }

    override func tearDown() async throws {
        await client.disconnect()
    }

    func testPairAndInitialize() async throws {
        let token = try await pair()
        let config = ACPConnectionConfig(url: daemonURL, authToken: token)
        try await client.connect(to: config)
        let result = try await client.initialize()
        XCTAssertEqual(result.protocolVersion, 1)
    }

    func testCreateSession() async throws {
        try await pairAndConnect()
        let session = try await client.createSession(cwd: nil)
        XCTAssertFalse(session.sessionId.isEmpty)
    }

    func testPromptRoundTrip() async throws {
        try await pairAndConnect()
        let session = try await client.createSession(cwd: nil)
        let result = try await client.sendPrompt(
            sessionId: session.sessionId,
            prompt: "Reply with exactly the word pong",
            onUpdate: { _ in }
        )
        XCTAssertEqual(result.stopReason, "end_turn")
        XCTAssertFalse(result.content?.isEmpty ?? true)
    }

    func testCancel() async throws {
        try await pairAndConnect()
        let session = try await client.createSession(cwd: nil)
        await client.cancelPrompt(sessionId: session.sessionId)
    }

    func testStop() async throws {
        try await pairAndConnect()
        let session = try await client.createSession(cwd: nil)
        await client.stopSession(sessionId: session.sessionId)
    }

    // MARK: - Helpers

    private var daemonURL: String {
        ProcessInfo.processInfo.environment["ZEROCLAW_TEST_URL"] ?? "http://localhost:42617"
    }

    private func pair() async throws -> String {
        let code = try getPairingCode()
        return try await client.pair(baseURL: daemonURL, code: code)
    }

    private func pairAndConnect() async throws {
        let token = try await pair()
        let config = ACPConnectionConfig(url: daemonURL, authToken: token)
        try await client.connect(to: config)
        _ = try await client.initialize()
    }

    /// Returns the pairing code to use for E2E tests.
    ///
    /// The correct way to supply this is via the `ZEROCLAW_TEST_PAIRCODE` environment
    /// variable — generate it once with `zeroclaw gateway get-paircode --new` on the
    /// target server and export it before running tests. The app itself never reaches
    /// into a container to fetch pairing codes; tests must not either.
    private nonisolated func getPairingCode() throws -> String {
        let env = ProcessInfo.processInfo.environment
        if let code = env["ZEROCLAW_TEST_PAIRCODE"], !code.isEmpty { return code }
        throw XCTSkip(
            "Set ZEROCLAW_TEST_PAIRCODE to a fresh pairing code to run E2E pairing tests"
        )
    }
}

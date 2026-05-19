import XCTest
@testable import ZeroControlMac

@MainActor
final class ACPE2ETests: XCTestCase {
    private var client: ACPClient!

    override func setUp() async throws {
        client = ACPClient()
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
        let code = getPairingCode()
        return try await client.pair(baseURL: daemonURL, code: code)
    }

    private func pairAndConnect() async throws {
        let token = try await pair()
        let config = ACPConnectionConfig(url: daemonURL, authToken: token)
        try await client.connect(to: config)
        _ = try await client.initialize()
    }

    private nonisolated func getPairingCode() -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/local/bin/docker")
        task.arguments = ["exec", "zeroclaw", "zeroclaw", "gateway", "get-paircode", "--new"]
        let pipe = Pipe()
        task.standardOutput = pipe
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""
            if
                let match = try? NSRegularExpression(pattern: "│\\s*(\\d{6})\\s*│")
                    .firstMatch(in: output, range: NSRange(output.startIndex..., in: output)),
                let range = Range(match.range(at: 1), in: output)
            {
                return String(output[range])
            }
        } catch {}
        fatalError("Could not get pairing code")
    }
}

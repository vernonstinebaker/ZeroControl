import XCTest
@testable import ZeroControlUI

@MainActor
final class ACPE2ETests: XCTestCase {
    private var client: ACPClient!

    override func setUp() async throws {
        client = ACPClient()
    }

    override func tearDown() async throws {
        await client.disconnect()
    }

    func testPairConnectAndInitialize() async throws {
        let code = getPairingCode()
        let token = try await client.pair(baseURL: daemonURL, code: code)
        XCTAssertTrue(token.hasPrefix("zc_"), "Token should start with zc_")

        let config = ACPConnectionConfig(url: daemonURL, authToken: token)
        try await client.connect(to: config)

        let result = try await client.initialize()
        XCTAssertEqual(result.protocolVersion, 1)
        XCTAssertFalse(result.agentInfo.name.isEmpty)
    }

    func testSessionCreateAndPrompt() async throws {
        try await pairAndConnect()
        let session = try await client.createSession(cwd: nil)
        XCTAssertFalse(session.sessionId.isEmpty, "sessionId should not be empty")

        let result = try await client.sendPrompt(
            sessionId: session.sessionId,
            prompt: "Reply with exactly: pong",
            onUpdate: { _ in }
        )
        XCTAssertEqual(result.stopReason, "end_turn")
        XCTAssertFalse(result.content?.isEmpty ?? true)
    }

    func testSessionCancel() async throws {
        try await pairAndConnect()
        let session = try await client.createSession(cwd: nil)

        await client.cancelPrompt(sessionId: session.sessionId)
        // Should not throw
    }

    func testSessionStop() async throws {
        try await pairAndConnect()
        let session = try await client.createSession(cwd: nil)

        await client.stopSession(sessionId: session.sessionId)
        // Should not throw
    }

    // MARK: - Helpers

    private var daemonURL: String {
        ProcessInfo.processInfo.environment["ZEROCLAW_TEST_URL"] ?? "http://localhost:42617"
    }

    private nonisolated func getPairingCode() -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/local/bin/docker")
        task.arguments = ["exec", "zeroclaw", "zeroclaw", "gateway", "get-paircode", "--new"]

        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = nil

        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""

            let pattern = try NSRegularExpression(pattern: "│\\s*(\\d{6})\\s*│")
            if let match = pattern.firstMatch(in: output, range: NSRange(output.startIndex..., in: output)) {
                if let range = Range(match.range(at: 1), in: output) {
                    return String(output[range])
                }
            }

            // Fallback: grab any 6-digit number
            let fallback = try NSRegularExpression(pattern: "\\b(\\d{6})\\b")
            if
                let match = fallback.firstMatch(in: output, range: NSRange(output.startIndex..., in: output)),
                let range = Range(match.range(at: 1), in: output)
            {
                return String(output[range])
            }
        } catch {}
        fatalError("Could not get pairing code. Run: docker exec zeroclaw zeroclaw gateway get-paircode --new")
    }

    private func pairAndConnect() async throws {
        let code = getPairingCode()
        let token = try await client.pair(baseURL: daemonURL, code: code)
        let config = ACPConnectionConfig(url: daemonURL, authToken: token)
        try await client.connect(to: config)
        _ = try await client.initialize()
    }
}

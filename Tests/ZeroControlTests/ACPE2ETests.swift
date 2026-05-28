import SwiftData
import XCTest
@testable import ZeroControlMac

@MainActor
final class ACPE2ETests: XCTestCase {
    private var client: ACPClient!
    private var usesDirectConnectTarget = false

    override func setUp() async throws {
        clearPersistedServerState()
        usesDirectConnectTarget = ProcessInfo.processInfo.environment["ZEROCLAW_DIRECT_TEST_URL"] != nil
        if !usesDirectConnectTarget {
            // Skip the entire suite when the zeroclaw Docker container is not running.
            let available = (try? dockerContainerRunning()) ?? false
            try XCTSkipUnless(available, "ACPE2E tests require the 'zeroclaw' Docker container to be running")
        }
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
        clearPersistedServerState()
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

    func testDirectConnectPromptRoundTrip() async throws {
        try XCTSkipUnless(usesDirectConnectTarget, "Set ZEROCLAW_DIRECT_TEST_URL to run direct-connect ACP tests")
        try await pairAndConnect()
        let session = try await client.createSession(cwd: nil)
        let result = try await client.sendPrompt(
            sessionId: session.sessionId,
            prompt: "Reply with exactly the word pong",
            onUpdate: { _ in }
        )
        XCTAssertFalse(result.content?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    func testDirectConnectSwitchingServersRestoresEachConversation() async throws {
        try XCTSkipUnless(usesDirectConnectTarget, "Set ZEROCLAW_DIRECT_TEST_URL to run direct-connect ACP tests")

        let firstURL = try requireEnvironmentValue("ZEROCLAW_DIRECT_TEST_URL")
        let secondURL = try requireEnvironmentValue("ZEROCLAW_DIRECT_TEST_URL_SECONDARY")
        try XCTSkipIf(firstURL == secondURL, "Provide two different direct-connect URLs")

        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: ConversationRecord.self,
            MessageRecord.self,
            configurations: configuration
        )
        let conversationStore = ConversationStore(container: container)
        let serverManager = ServerManager()
        let chatViewModel = ChatViewModel(
            client: client,
            serverManager: serverManager,
            conversationStore: conversationStore
        )

        let firstServer = ServerConnection(name: "Local", url: firstURL)
        let secondServer = ServerConnection(name: "Radxa", url: secondURL)
        serverManager.add(firstServer)
        serverManager.add(secondServer)

        let firstPrompt = "Reply with a short greeting for local-switch-check"
        let secondPrompt = "Reply with a short greeting for radxa-switch-check"
        let firstFollowUp = "Reply with a short follow-up for local-switch-check"

        chatViewModel.selectServer(firstServer)
        try await waitUntil("first server session started") {
            chatViewModel.isConnected
                && chatViewModel.serverURL == firstURL
                && chatViewModel.sessionId != nil
                && chatViewModel.connectionStatus == .connected
        }

        _ = try XCTUnwrap(chatViewModel.sessionId)
        await chatViewModel.send(firstPrompt)
        try await waitForAssistantReply(in: chatViewModel, afterUserPrompt: firstPrompt)

        let firstMessages = chatViewModel.messages
        let firstConversationID = chatViewModel.conversationStore.activeConversation?.id
        XCTAssertEqual(chatViewModel.messages.first?.content, firstPrompt)
        XCTAssertFalse(chatViewModel.messages.last?.content.trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty ?? true)

        chatViewModel.selectServer(secondServer)
        try await waitUntil("second server session started") {
            chatViewModel.isConnected
                && chatViewModel.serverURL == secondURL
                && chatViewModel.sessionId != nil
                && chatViewModel.connectionStatus == .connected
        }

        _ = try XCTUnwrap(chatViewModel.sessionId)
        await chatViewModel.send(secondPrompt)
        try await waitForAssistantReply(in: chatViewModel, afterUserPrompt: secondPrompt)

        let secondMessages = chatViewModel.messages
        let secondConversationID = chatViewModel.conversationStore.activeConversation?.id
        XCTAssertEqual(chatViewModel.messages.first?.content, secondPrompt)
        XCTAssertFalse(chatViewModel.messages.last?.content.trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty ?? true)

        chatViewModel.selectServer(firstServer)
        try await waitUntil("first server conversation restored") {
            chatViewModel.serverURL == firstURL
                && chatViewModel.connectionStatus == .connected
                && chatViewModel.sessionId != nil
                && chatViewModel.messages == firstMessages
        }

        XCTAssertEqual(chatViewModel.conversationStore.activeConversation?.id, firstConversationID)
        await chatViewModel.send(firstFollowUp)
        try await waitForAssistantReply(in: chatViewModel, afterUserPrompt: firstFollowUp)
        XCTAssertTrue(chatViewModel.messages.contains { $0.role == .user && $0.content == firstPrompt })
        XCTAssertTrue(chatViewModel.messages.contains { $0.role == .user && $0.content == firstFollowUp })

        chatViewModel.selectServer(secondServer)
        try await waitUntil("second server conversation restored") {
            chatViewModel.serverURL == secondURL
                && chatViewModel.connectionStatus == .connected
                && chatViewModel.sessionId != nil
                && chatViewModel.messages == secondMessages
        }

        XCTAssertEqual(chatViewModel.conversationStore.activeConversation?.id, secondConversationID)
        XCTAssertTrue(chatViewModel.messages.contains { $0.role == .user && $0.content == secondPrompt })
        XCTAssertFalse(chatViewModel.messages.contains { $0.role == .user && $0.content == firstFollowUp })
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
        ProcessInfo.processInfo.environment["ZEROCLAW_DIRECT_TEST_URL"]
            ?? ProcessInfo.processInfo.environment["ZEROCLAW_TEST_URL"]
            ?? "http://localhost:42617"
    }

    private func clearPersistedServerState() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "serverConnections_v1")
        defaults.removeObject(forKey: "selectedChatServerID")
        defaults.removeObject(forKey: "activeServerID")

        let knownURLs = Set([
            "http://localhost:42617",
            "http://radxa:8080",
            ProcessInfo.processInfo.environment["ZEROCLAW_DIRECT_TEST_URL"] ?? "",
            ProcessInfo.processInfo.environment["ZEROCLAW_DIRECT_TEST_URL_SECONDARY"] ?? "",
            ProcessInfo.processInfo.environment["ZEROCLAW_TEST_URL"] ?? ""
        ])

        for url in knownURLs where !url.isEmpty {
            defaults.removeObject(forKey: "authToken_\(url)")
        }
    }

    private func requireEnvironmentValue(_ key: String) throws -> String {
        let env = ProcessInfo.processInfo.environment
        if let value = env[key], !value.isEmpty {
            return value
        }
        throw XCTSkip("Set \(key) to run direct-connect ACP tests")
    }

    private func waitUntil(
        _ description: String,
        timeoutNanoseconds: UInt64 = 30_000_000_000,
        pollIntervalNanoseconds: UInt64 = 100_000_000,
        condition: @escaping () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now.advanced(by: .nanoseconds(Int64(timeoutNanoseconds)))
        while !condition() {
            if ContinuousClock.now >= deadline {
                XCTFail("Timed out waiting for \(description)")
                return
            }
            try await Task.sleep(nanoseconds: pollIntervalNanoseconds)
        }
    }

    private func waitForAssistantReply(
        in viewModel: ChatViewModel,
        afterUserPrompt prompt: String,
        timeoutNanoseconds: UInt64 = 60_000_000_000
    ) async throws {
        try await waitUntil("assistant reply for '\(prompt)'", timeoutNanoseconds: timeoutNanoseconds) {
            guard !viewModel.isStreaming else { return false }
            guard let userIndex = viewModel.messages.lastIndex(where: { $0.role == .user && $0.content == prompt }) else {
                return false
            }

            let subsequentMessages = viewModel.messages.dropFirst(userIndex + 1)
            return subsequentMessages.contains {
                $0.role == .assistant && !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        }
    }

    private func pair() async throws -> String {
        if usesDirectConnectTarget {
            return ""
        }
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

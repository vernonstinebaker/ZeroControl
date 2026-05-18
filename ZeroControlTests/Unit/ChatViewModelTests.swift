import XCTest
@testable import ZeroControl

final class ChatViewModelTests: XCTestCase {
    func testInitialState() {
        let client = MockACPClient()
        let vm = ChatViewModel(client: client)
        XCTAssertTrue(vm.messages.isEmpty)
        XCTAssertFalse(vm.isStreaming)
        XCTAssertNil(vm.sessionId)
        XCTAssertFalse(vm.isConnected)
        XCTAssertNil(vm.errorMessage)
    }

    func testSendEmptyMessage() async {
        let client = MockACPClient()
        let vm = ChatViewModel(client: client)
        vm.sessionId = "test-session"

        await vm.send("")
        XCTAssertTrue(vm.messages.isEmpty)
    }

    func testSendWhitespaceMessage() async {
        let client = MockACPClient()
        let vm = ChatViewModel(client: client)
        vm.sessionId = "test-session"

        await vm.send("   \n  ")
        XCTAssertTrue(vm.messages.isEmpty)
    }

    func testSendAddsUserMessage() async {
        let client = MockACPClient()
        let vm = ChatViewModel(client: client)
        vm.sessionId = "test-session"

        await vm.send("Hello")
        XCTAssertEqual(vm.messages.count, 2) // user + streaming assistant
        XCTAssertEqual(vm.messages.first?.role, .user)
        XCTAssertEqual(vm.messages.first?.content, "Hello")
        XCTAssertTrue(vm.messages.last?.isStreaming == true)
    }

    func testClearMessages() async {
        let client = MockACPClient()
        let vm = ChatViewModel(client: client)
        vm.sessionId = "test-session"

        await vm.send("Hello")
        vm.clearMessages()
        XCTAssertTrue(vm.messages.isEmpty)
    }

    func testDisconnect() {
        let client = MockACPClient()
        let vm = ChatViewModel(client: client)
        vm.isConnected = true
        vm.connectionStatus = .connected

        vm.disconnect()
        XCTAssertFalse(vm.isConnected)
        XCTAssertEqual(vm.connectionStatus, .disconnected)
    }

    func testConnectionStateTransitions() {
        let client = MockACPClient()
        let vm = ChatViewModel(client: client)
        vm.serverURL = "http://localhost:42617"

        Task { await vm.connect() }
        let exp = expectation(description: "connected")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if vm.connectionStatus == .connected {
                exp.fulfill()
            }
        }
        wait(for: [exp], timeout: 2)
    }
}

// MARK: - Mock ACP Client

final class MockACPClient: ACPClientProtocol, @unchecked Sendable {
    var isConnected = false
    var shouldFailConnect = false
    var shouldFailSession = false
    var initializeResult = InitializeResult(
        protocolVersion: 1,
        agentCapabilities: AgentCapabilities(
            loadSession: false,
            promptCapabilities: PromptCapabilities(image: false, audio: false, embeddedContext: false),
            mcpCapabilities: MCPCapabilities(http: false, sse: false),
            sessionCapabilities: SessionCapabilities()
        ),
        agentInfo: AgentInfo(name: "test", title: "Test Agent", version: "0.7.5"),
        authMethods: [],
        meta: ZeroClawMeta(zeroclaw: ZeroClawMetaInfo(defaultModel: "test-model", maxSessions: 10, sessionTimeoutSecs: 3600))
    )

    nonisolated func connect(to config: ACPConnectionConfig) async throws {
        if shouldFailConnect { throw ACPClientError.serverError("mock failure") }
        isConnected = true
    }

    nonisolated func initialize() async throws -> InitializeResult {
        initializeResult
    }

    nonisolated func createSession(cwd: String?) async throws -> SessionNewResult {
        if shouldFailSession { throw ACPClientError.serverError("mock failure") }
        return SessionNewResult(sessionId: "mock-session", workspaceDir: cwd)
    }

    nonisolated func sendPrompt(sessionId: String, prompt: String) -> AsyncThrowingStream<SessionUpdate, Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(SessionUpdate(
                sessionUpdate: "agent_message_chunk",
                toolCallId: nil,
                title: nil,
                kind: nil,
                status: nil,
                rawInput: nil,
                rawOutput: nil,
                content: [ContentPart(type: "text", text: "Mock response", content: nil)]
            ))
            continuation.finish()
        }
    }

    nonisolated func cancelPrompt(sessionId: String) async {}
    nonisolated func stopSession(sessionId: String) async {}
    nonisolated func respondToPermission(id: String, outcome: PermissionOutcome) async {}
    nonisolated func disconnect() { isConnected = false }
}

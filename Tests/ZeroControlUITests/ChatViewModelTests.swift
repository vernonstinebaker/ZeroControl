import XCTest
@testable import ZeroControlUI

@MainActor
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
        XCTAssertEqual(vm.messages.count, 2)
        XCTAssertEqual(vm.messages.first?.role, .user)
        XCTAssertEqual(vm.messages.first?.content, "Hello")
    }

    func testClearMessages() async {
        let client = MockACPClient()
        let vm = ChatViewModel(client: client)
        vm.sessionId = "test-session"

        await vm.send("Hello")
        vm.clearMessages()
        XCTAssertTrue(vm.messages.isEmpty)
    }

    func testDisconnect() async {
        let client = MockACPClient()
        let vm = ChatViewModel(client: client)
        vm.isConnected = true
        vm.connectionStatus = .connected

        await vm.disconnect()
        XCTAssertFalse(vm.isConnected)
        XCTAssertEqual(vm.connectionStatus, .disconnected)
    }

    func testConnectionStateTransitions() async {
        let client = MockACPClient()
        let vm = ChatViewModel(client: client)
        vm.serverURL = "http://localhost:42617"

        await vm.connect()
        XCTAssertEqual(vm.connectionStatus, .connected)
        XCTAssertTrue(vm.isConnected)
    }
}

// MARK: - Mock ACP Client

@MainActor
final class MockACPClient: ACPClientProtocol {
    var connected = false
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
        meta: ZeroClawMeta(zeroclaw: ZeroClawMetaInfo(
            defaultModel: "test-model", maxSessions: 10, sessionTimeoutSecs: 3600
        ))
    )

    func connect(to config: ACPConnectionConfig) async throws {
        if shouldFailConnect { throw ACPClientError.serverError("mock failure") }
        connected = true
    }

    func pair(baseURL: String, code: String) async throws -> String {
        "mock-token-\(code)"
    }

    func initialize() async throws -> InitializeResult {
        initializeResult
    }

    func createSession(cwd: String?, agentAlias: String?) async throws -> SessionNewResult {
        if shouldFailSession { throw ACPClientError.serverError("mock failure") }
        return SessionNewResult(sessionId: "mock-session", workspaceDir: cwd)
    }

    func sendPrompt(
        sessionId: String,
        prompt: String,
        onUpdate: @escaping (SessionUpdate) -> Void
    ) async throws -> SessionPromptResult {
        onUpdate(SessionUpdate(
            sessionUpdate: "agent_message_chunk",
            toolCallId: nil, title: nil, kind: nil, status: nil,
            rawInput: nil, rawOutput: nil,
            content: [ContentPart(type: "text", text: "Mock response", content: nil)]
        ))
        return SessionPromptResult(sessionId: sessionId, stopReason: "end_turn", content: "Mock response")
    }

    func cancelPrompt(sessionId: String) async {}
    func stopSession(sessionId: String) async {}
    func respondToPermission(id: String, outcome: PermissionOutcome) async {}
    func disconnect() async {
        connected = false
    }
}

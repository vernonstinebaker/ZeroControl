import SwiftData
import XCTest
@testable import ZeroControlMac

@MainActor
final class ChatViewModelTests: XCTestCase {
    private var mockClient: MockACPClient!
    private var viewModel: ChatViewModel!
    private var serverManager: ServerManager!
    private var conversationStore: ConversationStore!
    private var container: ModelContainer!

    override func setUp() {
        UserDefaults.standard.removeObject(forKey: "serverConnections_v1")
        UserDefaults.standard.removeObject(forKey: "selectedChatServerID")
        UserDefaults.standard.removeObject(forKey: "activeServerID")
        UserDefaults.standard.removeObject(forKey: "authToken_http://localhost:42617")
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try! ModelContainer(for: ConversationRecord.self, MessageRecord.self, configurations: config)
        mockClient = MockACPClient()
        serverManager = ServerManager()
        conversationStore = ConversationStore(container: container)
        viewModel = ChatViewModel(
            client: mockClient,
            serverManager: serverManager,
            conversationStore: conversationStore
        )
        viewModel.serverURL = "http://localhost:42617"
    }

    // MARK: - Connection

    func testConnectSuccess() async {
        await viewModel.connect()
        XCTAssertTrue(viewModel.isConnected)
        XCTAssertEqual(viewModel.connectionStatus, .connected)
    }

    func testConnectFailure() async {
        mockClient.connectResult = .failure(ACPClientError.serverError("Connection refused"))
        await viewModel.connect()
        XCTAssertFalse(viewModel.isConnected)
        if case let .error(msg) = viewModel.connectionStatus {
            XCTAssertTrue(msg.contains("Connection refused"))
        } else {
            XCTFail("Expected error status")
        }
    }

    func testConnectWithInvalidURL() async {
        viewModel.serverURL = ""
        await viewModel.connect()
        XCTAssertFalse(viewModel.isConnected)
        if case let .error(msg) = viewModel.connectionStatus {
            XCTAssertEqual(msg, "Invalid server URL")
        } else {
            XCTFail("Expected error status")
        }
    }

    func testPairAndConnectSuccess() async {
        await viewModel.pairAndConnect(code: "abc123")
        XCTAssertTrue(viewModel.isConnected)
        XCTAssertEqual(viewModel.authToken, "mock-token")
    }

    func testPairAndConnectEmptyCode() async {
        // Empty code means require_pairing: false — skip pairing, connect directly.
        await viewModel.pairAndConnect(code: "")
        XCTAssertTrue(viewModel.isConnected)
        XCTAssertEqual(viewModel.connectionStatus, .connected)
    }

    func testPairFailure() async {
        mockClient.pairResult = .failure(ACPClientError.serverError("Invalid code"))
        await viewModel.pairAndConnect(code: "bad")
        if case let .error(msg) = viewModel.connectionStatus {
            XCTAssertTrue(msg.contains("Invalid code"))
        } else {
            XCTFail("Expected error status")
        }
    }

    func testConnectLoadsSavedToken() async {
        UserDefaults.standard.set("saved-token", forKey: "authToken_http://localhost:42617")
        viewModel.serverURL = "http://localhost:42617"
        await viewModel.connect()
        XCTAssertEqual(viewModel.authToken, "saved-token")
        UserDefaults.standard.removeObject(forKey: "authToken_http://localhost:42617")
    }

    // MARK: - Session

    func testStartSessionSuccess() async {
        await viewModel.connect()
        await viewModel.startSession()
        XCTAssertEqual(viewModel.sessionId, "mock-session-1")
    }

    func testStartSessionFailure() async {
        mockClient.createSessionResult = .failure(ACPClientError.serverError("Limit reached"))
        await viewModel.startSession()
        XCTAssertNotNil(viewModel.errorMessage)
    }

    // MARK: - Send

    func testSendWithoutSessionShowsError() async {
        await viewModel.send("Hello")
        XCTAssertEqual(viewModel.errorMessage, "No active session")
    }

    func testSendAddsMessages() async throws {
        await viewModel.connect()
        await viewModel.startSession()
        mockClient.sendPromptResult = try .success(
            JSONDecoder().decode(SessionPromptResult.self, from: XCTUnwrap("""
            {"sessionId":"mock-session-1","stopReason":"endTurn","content":"Hello!"}
            """.data(using: .utf8)))
        )
        await viewModel.send("Hello")
        await Task.yield()
        XCTAssertEqual(viewModel.messages.count, 2)
        XCTAssertEqual(viewModel.messages[0].role, .user)
        XCTAssertEqual(viewModel.messages[0].content, "Hello")
        XCTAssertEqual(viewModel.messages[1].role, .assistant)
        XCTAssertEqual(viewModel.messages[1].content, "Hello!")
    }

    func testSendUsesPromptResultContentWhenNoStreamingChunksArrive() async throws {
        await viewModel.connect()
        await viewModel.startSession()
        mockClient.sendPromptResult = try .success(
            JSONDecoder().decode(SessionPromptResult.self, from: XCTUnwrap("""
            {"sessionId":"mock-session-1","stopReason":"endTurn","content":"Final result reply"}
            """.data(using: .utf8)))
        )

        await viewModel.send("Hello")
        await Task.yield()

        XCTAssertEqual(viewModel.messages.count, 2)
        XCTAssertEqual(viewModel.messages[1].content, "Final result reply")
        XCTAssertFalse(viewModel.messages[1].isStreaming)
    }

    func testSendEmptyTextIgnored() async {
        await viewModel.send("   ")
        XCTAssertEqual(viewModel.messages.count, 0)
    }

    // MARK: - Tool Calls

    private func makeUpdate(
        _ sessionUpdate: String, toolCallId: String? = nil, title: String? = nil,
        rawInput: String? = nil, rawOutput: String? = nil,
        status: String? = nil, text: String? = nil
    ) -> SessionUpdate {
        SessionUpdate(
            sessionUpdate: sessionUpdate,
            toolCallId: toolCallId,
            title: title,
            kind: nil,
            status: status,
            rawInput: rawInput.map { AnyCodable($0) },
            rawOutput: rawOutput,
            content: text.map { [ContentPart(type: "text", text: $0)] }
        )
    }

    func testToolCallUpdateDisplaysToolCall() async {
        await viewModel.connect()
        await viewModel.startSession()
        await viewModel.send("Run tool")
        await Task.yield()

        let update = makeUpdate("tool_call", toolCallId: "tc-1", title: "calculator", rawInput: "1+1")
        mockClient.onUpdate?(update)
        await Task.yield()
        XCTAssertEqual(viewModel.messages.last?.toolCalls?.count, 1)
        XCTAssertEqual(viewModel.messages.last?.toolCalls?.first?.name, "calculator")
    }

    func testToolResultUpdate() async {
        await viewModel.connect()
        await viewModel.startSession()
        await viewModel.send("Run tool")
        await Task.yield()

        let callUpdate = makeUpdate("tool_call", toolCallId: "tc-1", title: "calc", rawInput: "1+1")
        mockClient.onUpdate?(callUpdate)

        let resultUpdate = makeUpdate("tool_call_update", toolCallId: "tc-1", rawOutput: "2", status: "finished")
        mockClient.onUpdate?(resultUpdate)
        await Task.yield()
        XCTAssertEqual(viewModel.messages.last?.toolCalls?.first?.result, "2")
        XCTAssertEqual(viewModel.messages.last?.toolCalls?.first?.status, .finished)
    }

    // MARK: - Streaming Content

    func testStreamingContentAppends() async throws {
        await viewModel.connect()
        await viewModel.startSession()
        mockClient.sendPromptResult = try .success(
            JSONDecoder().decode(SessionPromptResult.self, from: XCTUnwrap("""
            {"sessionId":"mock-session-1","stopReason":"endTurn"}
            """.data(using: .utf8)))
        )
        await viewModel.send("Write")
        await Task.yield()

        let chunk = makeUpdate("agent_message_chunk", text: "Hello")
        mockClient.onUpdate?(chunk)

        let chunk2 = makeUpdate("agent_message_chunk", text: " World")
        mockClient.onUpdate?(chunk2)
        await Task.yield()
        XCTAssertEqual(viewModel.messages.last?.content, "Hello World")
    }

    func testStreamingThoughtBlocks() async {
        await viewModel.connect()
        await viewModel.startSession()
        await viewModel.send("Think")
        await Task.yield()

        let thought = makeUpdate("agent_thought_chunk", text: "Thinking step 1")
        mockClient.onUpdate?(thought)
        await Task.yield()
        XCTAssertTrue(viewModel.messages.last?.isThinking == true)
        XCTAssertEqual(viewModel.messages.last?.reasoningContent, "Thinking step 1")
    }

    // MARK: - Stop & Disconnect

    func testStopCancelsStreaming() async {
        await viewModel.connect()
        await viewModel.startSession()
        await viewModel.send("test")
        await Task.yield()
        XCTAssertTrue(viewModel.messages.count >= 2)
        await viewModel.stop()
        XCTAssertTrue(mockClient.cancelCalled)
    }

    func testDisconnect() async {
        await viewModel.connect()
        await viewModel.disconnect()
        XCTAssertFalse(viewModel.isConnected)
        XCTAssertEqual(viewModel.connectionStatus, .disconnected)
        XCTAssertTrue(mockClient.disconnectCalled)
    }

    func testEndSessionStopsAndDisconnects() async {
        await viewModel.connect()
        await viewModel.startSession()
        await viewModel.endSession()
        XCTAssertTrue(mockClient.stopCalled)
        XCTAssertTrue(mockClient.disconnectCalled)
    }

    func testClearMessages() async {
        await viewModel.connect()
        await viewModel.startSession()
        await viewModel.send("Hello")
        await Task.yield()
        XCTAssertFalse(viewModel.messages.isEmpty)
        viewModel.clearMessages()
        XCTAssertTrue(viewModel.messages.isEmpty)
    }

    // MARK: - Conversation

    func testLoadConversations() {
        viewModel.loadConversations()
        XCTAssertNotNil(viewModel.conversationStore)
    }

    func testSelectServerWithFirstServerTriggersConnect() async {
        let server = ServerConnection(name: "Test", url: "http://localhost:42617")
        viewModel.serverManager.add(server)
        viewModel.selectServer(server)
        await Task.yield()
        XCTAssertEqual(viewModel.serverURL, "http://localhost:42617")
        XCTAssertEqual(viewModel.serverManager.selectedChatServerID, server.id)
    }

    func testSelectServerStartsFreshSession() async {
        let server = ServerConnection(name: "Radxa", url: "http://radxa:8080")
        viewModel.serverManager.add(server)
        viewModel.selectServer(server)
        await Task.yield()
        XCTAssertEqual(viewModel.serverManager.selectedChatServerID, server.id)
        XCTAssertTrue(viewModel.isConnected)
        XCTAssertEqual(viewModel.sessionId, "mock-session-1")
    }

    func testAddingFirstServerAndSelectingItStartsConnection() async {
        let server = ServerConnection(name: "vdsmini", url: "http://vdsmini:42617")

        viewModel.serverManager.add(server)
        viewModel.selectServer(server)
        await Task.yield()

        XCTAssertEqual(viewModel.serverManager.selectedChatServerID, server.id)
        XCTAssertEqual(viewModel.serverURL, server.url)
        XCTAssertTrue(viewModel.isConnected)
        XCTAssertEqual(viewModel.connectionStatus, .connected)
        XCTAssertEqual(viewModel.sessionId, "mock-session-1")
    }

    func testChatTargetTitleUsesSelectedServerDisplayName() async {
        let server = ServerConnection(name: "DoubleZero", url: "http://localhost:42617")
        viewModel.serverManager.add(server)

        viewModel.selectServer(server)
        await Task.yield()

        XCTAssertEqual(viewModel.chatTargetTitle, "DoubleZero")
        XCTAssertEqual(viewModel.selectedChatServerDisplayName, "DoubleZero")
    }

    func testSwitchingConnectedServersReconnectsAndStartsNewSession() async {
        let first = ServerConnection(name: "Local", url: "http://localhost:42617")
        let second = ServerConnection(name: "Radxa", url: "http://radxa:8080")
        viewModel.serverManager.add(first)
        viewModel.serverManager.add(second)

        viewModel.prepareServer(first)
        await viewModel.connect()
        await viewModel.startSession()

        let initialConnects = mockClient.connectCallCount
        let initialSessions = mockClient.createSessionCallCount

        viewModel.selectServer(second)
        await Task.yield()

        XCTAssertEqual(viewModel.serverManager.selectedChatServerID, second.id)
        XCTAssertEqual(mockClient.lastConnectionConfig?.url, second.url)
        XCTAssertGreaterThan(mockClient.connectCallCount, initialConnects)
        XCTAssertGreaterThan(mockClient.createSessionCallCount, initialSessions)
        XCTAssertTrue(mockClient.disconnectCalled)
        XCTAssertEqual(viewModel.sessionId, "mock-session-1")
    }

    func testStartNewConversationCreatesNewSession() async throws {
        let server = ServerConnection(name: "Radxa", url: "http://radxa:8080")
        viewModel.serverManager.add(server)
        viewModel.prepareServer(server)
        await viewModel.connect()
        await viewModel.startSession()
        mockClient.createSessionResult = try .success(
            JSONDecoder().decode(SessionNewResult.self, from: XCTUnwrap("""
            {"sessionId":"mock-session-2"}
            """.data(using: .utf8)))
        )

        viewModel.startNewConversation()
        await Task.yield()

        XCTAssertEqual(viewModel.sessionId, "mock-session-2")
        XCTAssertTrue(viewModel.messages.isEmpty)
    }

    func testSwitchingBackToServerRestoresPreviousConversationState() async {
        let first = ServerConnection(name: "Local", url: "http://localhost:42617")
        let second = ServerConnection(name: "Radxa", url: "http://radxa:8080")
        viewModel.serverManager.add(first)
        viewModel.serverManager.add(second)

        viewModel.selectServer(first)
        await Task.yield()
        await viewModel.send("Hello first")
        await Task.yield()

        let firstMessages = viewModel.messages
        let firstSessionID = viewModel.sessionId

        viewModel.selectServer(second)
        await Task.yield()
        await viewModel.send("Hello second")
        await Task.yield()

        XCTAssertEqual(viewModel.messages.first?.content, "Hello second")

        viewModel.selectServer(first)
        await Task.yield()

        XCTAssertEqual(viewModel.serverManager.selectedChatServerID, first.id)
        XCTAssertEqual(viewModel.messages, firstMessages)
        XCTAssertNotNil(viewModel.sessionId)
        XCTAssertEqual(viewModel.messages.first?.content, "Hello first")
        XCTAssertEqual(viewModel.conversationStore.activeConversation?.sessionId, viewModel.sessionId)
    }

    func testSelectingServerRestoresPersistedConversationWhenNoInMemorySlotExists() async {
        let server = ServerConnection(name: "Radxa", url: "http://radxa:8080")
        viewModel.serverManager.add(server)
        let record = conversationStore.startNewRecord(
            title: "Persisted Chat",
            modelName: "saved-model",
            serverURL: server.url,
            sessionId: "persisted-session"
        )
        conversationStore.saveMessages([
            ChatMessage.userMessage("Saved question"),
            ChatMessage(role: .assistant, content: "Saved answer")
        ], to: record)
        conversationStore.clearActiveConversation()

        viewModel.selectServer(server)
        await Task.yield()

        XCTAssertEqual(viewModel.messages.count, 2)
        XCTAssertEqual(viewModel.messages.first?.content, "Saved question")
        XCTAssertEqual(viewModel.messages.last?.content, "Saved answer")
        XCTAssertEqual(viewModel.conversationStore.activeConversation?.sessionId, viewModel.sessionId)
        XCTAssertNotNil(viewModel.sessionId)
        XCTAssertEqual(viewModel.modelPicker.selectedModel, "saved-model")
        XCTAssertEqual(viewModel.conversationStore.activeConversation?.id, record.id)
    }

    func testCanceledServerActivationDoesNotSurfaceCanceledError() async {
        let first = ServerConnection(name: "Local", url: "http://localhost:42617")
        let second = ServerConnection(name: "Radxa", url: "http://radxa:8080")
        viewModel.serverManager.add(first)
        viewModel.serverManager.add(second)
        mockClient.connectDelayNanoseconds = 50_000_000

        viewModel.selectServer(first)
        try? await Task.sleep(nanoseconds: 10_000_000)
        viewModel.selectServer(second)

        try? await Task.sleep(nanoseconds: 150_000_000)

        XCTAssertEqual(viewModel.serverManager.selectedChatServerID, second.id)
        XCTAssertEqual(viewModel.serverURL, second.url)
        XCTAssertTrue(viewModel.isConnected)
        XCTAssertEqual(viewModel.connectionStatus, .connected)
        XCTAssertNil(viewModel.errorMessage)
        XCTAssertEqual(viewModel.sessionId, "mock-session-1")
    }

    func testRemoveOnlyActiveServerClearsConnectionState() async {
        let server = ServerConnection(name: "Radxa", url: "http://radxa:8080")
        viewModel.serverManager.add(server)
        viewModel.prepareServer(server)
        await viewModel.connect()
        await viewModel.startSession()

        viewModel.removeServer(server)
        await Task.yield()

        XCTAssertNil(viewModel.serverManager.selectedChatServerID)
        XCTAssertTrue(viewModel.serverManager.servers.isEmpty)
        XCTAssertFalse(viewModel.isConnected)
        XCTAssertNil(viewModel.sessionId)
        XCTAssertEqual(viewModel.connectionStatus, .disconnected)
        XCTAssertTrue(mockClient.disconnectCalled)
    }

    func testNoActiveServerStartNewConversationDoesNotReconnect() {
        viewModel.startNewConversation()

        XCTAssertFalse(viewModel.isConnected)
        XCTAssertNil(viewModel.sessionId)
        XCTAssertEqual(viewModel.connectionStatus, .disconnected)
        XCTAssertEqual(mockClient.connectCallCount, 0)
    }

    // MARK: - Reconnecting

    func testIsReconnecting() {
        XCTAssertFalse(viewModel.isReconnecting)
        mockClient.isReconnecting = true
        XCTAssertTrue(viewModel.isReconnecting)
    }
}

import XCTest
@testable import ZeroControlMac

@MainActor
final class ChatViewModelTests: XCTestCase {
    private var mockClient: MockACPClient!
    private var viewModel: ChatViewModel!

    override func setUp() {
        mockClient = MockACPClient()
        viewModel = ChatViewModel(client: mockClient)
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
        if case .error(let msg) = viewModel.connectionStatus {
            XCTAssertTrue(msg.contains("Connection refused"))
        } else {
            XCTFail("Expected error status")
        }
    }

    func testConnectWithInvalidURL() async {
        viewModel.serverURL = ""
        await viewModel.connect()
        XCTAssertFalse(viewModel.isConnected)
        if case .error(let msg) = viewModel.connectionStatus {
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
        if case .error(let msg) = viewModel.connectionStatus {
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

    func testSendAddsMessages() async {
        await viewModel.connect()
        await viewModel.startSession()
        await viewModel.send("Hello")
        XCTAssertEqual(viewModel.messages.count, 2)
        XCTAssertEqual(viewModel.messages[0].role, .user)
        XCTAssertEqual(viewModel.messages[0].content, "Hello")
        XCTAssertEqual(viewModel.messages[1].role, .assistant)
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

    func testStreamingContentAppends() async {
        await viewModel.connect()
        await viewModel.startSession()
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
        XCTAssertEqual(viewModel.serverURL, "http://localhost:42617")
    }

    // MARK: - Reconnecting

    func testIsReconnecting() {
        XCTAssertFalse(viewModel.isReconnecting)
        mockClient.isReconnecting = true
        XCTAssertTrue(viewModel.isReconnecting)
    }
}

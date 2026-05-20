import Foundation
import Observation

@MainActor
@Observable
final class ChatViewModel {
    private(set) var messages: [ChatMessage] = []
    private(set) var isStreaming = false
    private(set) var errorMessage: String?
    internal(set) var sessionId: String?
    internal(set) var isConnected = false
    internal(set) var connectionStatus: ConnectionStatus = .disconnected

    var serverURL: String = ""
    var authToken: String?
    var pairingCode: String = ""

    private let client: any ACPClientProtocol

    var isReconnecting: Bool { client.isReconnecting }
    private var currentStreamTask: Task<Void, Error>?
    private var meta: ZeroClawMetaInfo?

    let appearanceManager: AppearanceManager
    let serverManager: ServerManager
    let serverStatusVM: ServerStatusViewModel
    let conversationStore: ConversationStore
    let modelPicker: ModelPickerViewModel
    let permissionApproval: PermissionApprovalViewModel

    var displayModel: String {
        modelPicker.selectedModel.isEmpty ? "unknown" : modelPicker.selectedModel
    }

    enum ConnectionStatus: Equatable {
        case disconnected, connecting, connected
        case error(String)
    }

    init(client: some ACPClientProtocol) {
        self.client = client
        appearanceManager = AppearanceManager()
        serverManager = ServerManager()
        serverStatusVM = ServerStatusViewModel(serverManager: serverManager)
        conversationStore = ConversationStore()
        modelPicker = ModelPickerViewModel()
        permissionApproval = PermissionApprovalViewModel()
        permissionApproval.configure(client: client)

        if let acpClient = client as? ACPClient {
            acpClient.onDisconnect = { [weak self] in
                self?.connectionStatus = .error("Reconnecting...")
                self?.isConnected = false
            }
        }

        if let firstServer = serverManager.activeServer {
            serverURL = firstServer.url
            authToken = firstServer.authToken
        }
    }

    func selectServer(_ server: ServerConnection) {
        serverManager.selectServer(server.id)
        serverURL = server.url
        authToken = server.authToken
        if !isConnected {
            Task { await connect() }
        }
    }

    func pairAndConnect(code: String) async {
        // Empty code means the server has require_pairing: false — skip pairing and connect directly.
        guard !code.isEmpty else {
            await connect()
            return
        }
        connectionStatus = .connecting
        do {
            let token = try await client.pair(baseURL: serverURL, code: code)
            authToken = token
            UserDefaults.standard.set(token, forKey: "authToken_\(serverURL)")
            // Keep server.authToken as source of truth so management works without
            // an active chat connection (effectiveToken fallback in ServerDetailView).
            if let activeID = serverManager.activeServerID {
                serverManager.updateToken(id: activeID, token: token)
            }
            let config = ACPConnectionConfig(url: serverURL, authToken: token)
            try await client.connect(to: config)
            let initResult = try await client.initialize()
            meta = initResult.meta?.zeroclaw
            modelPicker.loadFromMetadata(meta ?? ZeroClawMetaInfo(
                defaultModel: nil, maxSessions: nil, sessionTimeoutSecs: nil
            ))
            isConnected = true
            connectionStatus = .connected
        } catch {
            errorMessage = error.localizedDescription
            connectionStatus = .error(error.localizedDescription)
        }
    }

    func connect() async {
        errorMessage = nil
        connectionStatus = .connecting
        if authToken == nil, let saved = UserDefaults.standard.string(forKey: "authToken_\(serverURL)") {
            authToken = saved
        }
        let config = ACPConnectionConfig(url: serverURL, authToken: authToken)
        guard config.isValid else {
            connectionStatus = .error("Invalid server URL")
            return
        }
        do {
            try await client.connect(to: config)
            let initResult = try await client.initialize()
            meta = initResult.meta?.zeroclaw
            modelPicker.loadFromMetadata(meta ?? ZeroClawMetaInfo(
                defaultModel: nil, maxSessions: nil, sessionTimeoutSecs: nil
            ))
            isConnected = true
            connectionStatus = .connected
        } catch {
            errorMessage = error.localizedDescription
            connectionStatus = .error(error.localizedDescription)
        }
    }

    func startSession(cwd: String? = nil) async {
        do {
            let result = try await client.createSession(cwd: cwd, agentAlias: "default")
            sessionId = result.sessionId
            conversationStore.startNew(
                title: "New Chat",
                modelName: modelPicker.selectedModel,
                serverURL: serverURL
            )
        } catch {
            errorMessage = "Failed to create session: \(error.localizedDescription)"
        }
    }

    func restoreConversation(_ conversation: ConversationRecord) {
        messages = conversationStore.restoreMessages(from: conversation)
        conversationStore.selectConversation(conversation)
        if !conversation.modelName.isEmpty {
            modelPicker.selectModel(conversation.modelName)
        }
    }

    func send(_ text: String) async {
        guard let sessionId, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "No active session"
            return
        }

        let userMsg = ChatMessage.userMessage(text)
        messages.append(userMsg)

        let assistantID = UUID().uuidString
        let assistantMsg = ChatMessage.streamingAssistant(id: assistantID)
        messages.append(assistantMsg)

        isStreaming = true
        errorMessage = nil

        currentStreamTask = Task {
            do {
                _ = try await client.sendPrompt(
                    sessionId: sessionId,
                    prompt: text,
                    onUpdate: { [weak self] update in
                        Task { @MainActor in
                            await self?.applyUpdate(update, to: assistantID)
                        }
                    }
                )
                await finalizeMessage(assistantID)
                await persistIfNeeded()
            } catch {
                if !Task.isCancelled {
                    errorMessage = error.localizedDescription
                    await finalizeMessage(assistantID)
                }
            }
            isStreaming = false
        }
    }

    func stop() async {
        currentStreamTask?.cancel()
        if let sessionId {
            await client.cancelPrompt(sessionId: sessionId)
        }
        isStreaming = false
    }

    func endSession() async {
        if let sessionId {
            await client.stopSession(sessionId: sessionId)
        }
        await disconnect()
    }

    func disconnect() async {
        await client.disconnect()
        isConnected = false
        connectionStatus = .disconnected
    }

    func clearMessages() {
        messages.removeAll()
    }

    func loadConversations() {
        conversationStore.refresh()
    }

    func deleteConversation(_ conversation: ConversationRecord) {
        conversationStore.deleteConversation(conversation)
        if conversationStore.activeConversation == nil {
            clearMessages()
        }
    }

    // MARK: - Private

    private func applyUpdate(_ update: SessionUpdate, to messageId: String) {
        guard let idx = messages.firstIndex(where: { $0.id == messageId }) else { return }

        switch update.sessionUpdate {
        case "agent_message_chunk":
            if let content = update.content?.first?.text {
                messages[idx].content += content
            }
        case "agent_thought_chunk":
            if let content = update.content?.first?.text {
                messages[idx].isThinking = true
                if messages[idx].reasoningContent == nil {
                    messages[idx].reasoningContent = content
                } else {
                    messages[idx].reasoningContent? += content
                }
            }
        case "tool_call":
            let call = ChatMessage.ToolCallData(
                id: update.toolCallId ?? UUID().uuidString,
                name: update.title ?? "unknown",
                arguments: String(describing: update.rawInput ?? AnyCodable("")),
                status: .running
            )
            if messages[idx].toolCalls == nil {
                messages[idx].toolCalls = [call]
            } else {
                messages[idx].toolCalls?.append(call)
            }
        case "tool_call_update":
            if
                let callId = update.toolCallId,
                let callIdx = messages[idx].toolCalls?.firstIndex(where: { $0.id == callId })
            {
                messages[idx].toolCalls?[callIdx].result = update.rawOutput
                messages[idx].toolCalls?[callIdx].status = update.status == "finished" ? .finished : .error
            }
        default:
            break
        }
    }

    private func finalizeMessage(_ messageId: String) {
        guard let idx = messages.firstIndex(where: { $0.id == messageId }) else { return }
        messages[idx].isStreaming = false
        messages[idx].isThinking = false
    }

    private func persistIfNeeded() async {
        guard let active = conversationStore.activeConversation else { return }
        conversationStore.saveMessages(messages, to: active)
    }
}

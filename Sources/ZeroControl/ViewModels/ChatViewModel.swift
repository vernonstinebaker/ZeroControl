import Foundation
import Observation

@MainActor
@Observable
final class ChatViewModel {
    private struct ServerChatSlot {
        var messages: [ChatMessage]
        var sessionId: String?
        var conversationID: String?
        var modelName: String
    }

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

    var isReconnecting: Bool {
        client.isReconnecting
    }

    private var currentStreamTask: Task<Void, Error>?
    private var serverSelectionTask: Task<Void, Never>?
    private var didRestoreInitialServer = false
    private var meta: ZeroClawMetaInfo?
    private var chatSlotsByServerURL: [String: ServerChatSlot] = [:]

    @ObservationIgnored let appearanceManager: AppearanceManager
    @ObservationIgnored let serverManager: ServerManager
    @ObservationIgnored let serverStatusVM: ServerStatusViewModel
    @ObservationIgnored let conversationStore: ConversationStore
    @ObservationIgnored let modelPicker: ModelPickerViewModel
    @ObservationIgnored let permissionApproval: PermissionApprovalViewModel

    var displayModel: String {
        modelPicker.selectedModel.isEmpty ? "unknown" : modelPicker.selectedModel
    }

    var selectedChatServerDisplayName: String {
        serverManager.selectedChatServer?.displayName ?? "ZeroClaw"
    }

    var chatTargetTitle: String {
        selectedChatServerDisplayName
    }

    var selectedChatModelName: String {
        guard let server = serverManager.selectedChatServer else {
            return displayModel == "unknown" ? "" : displayModel
        }

        let summaryModel = serverStatusVM.summary(for: server).model?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let summaryModel, !summaryModel.isEmpty {
            return summaryModel
        }

        return displayModel == "unknown" ? "" : displayModel
    }

    var hasMultipleServers: Bool {
        serverManager.servers.count > 1
    }

    var hasSelectedChatServer: Bool {
        serverManager.selectedChatServer != nil
    }

    var canSendMessages: Bool {
        isConnected && sessionId != nil && !isReconnecting
    }

    enum ConnectionStatus: Equatable {
        case disconnected, connecting, connected
        case error(String)
    }

    init(
        client: some ACPClientProtocol,
        serverManager: ServerManager = ServerManager(),
        conversationStore: ConversationStore = ConversationStore(),
        appearanceManager: AppearanceManager = AppearanceManager(),
        modelPicker: ModelPickerViewModel = ModelPickerViewModel(),
        permissionApproval: PermissionApprovalViewModel = PermissionApprovalViewModel()
    ) {
        self.client = client
        self.serverManager = serverManager
        self.conversationStore = conversationStore
        self.appearanceManager = appearanceManager
        self.modelPicker = modelPicker
        self.permissionApproval = permissionApproval
        serverStatusVM = ServerStatusViewModel(serverManager: serverManager)
        permissionApproval.configure(client: client)

        if let acpClient = client as? ACPClient {
            acpClient.onDisconnect = { [weak self] in
                guard let self, self.serverManager.selectedChatServer != nil else { return }
                connectionStatus = .error("Reconnecting...")
                isConnected = false
            }
        }

        if let selectedServer = serverManager.selectedChatServer {
            serverURL = selectedServer.url
            authToken = selectedServer.authToken
        }
    }

    func selectServer(_ server: ServerConnection) {
        serverSelectionTask?.cancel()
        serverSelectionTask = Task { [weak self] in
            let hasExistingConversation = self?.hasSavedConversation(for: server.url) ?? false
            await self?.activateServer(server, startFreshConversation: !hasExistingConversation)
        }
    }

    func prepareServer(_ server: ServerConnection) {
        serverManager.selectChatServer(server.id)
        serverURL = server.url
        authToken = server.authToken
    }

    func restoreSelectedChatServerIfNeeded() {
        guard !didRestoreInitialServer else { return }
        didRestoreInitialServer = true
        guard let server = serverManager.selectedChatServer else { return }
        selectServer(server)
    }

    func startNewConversation() {
        guard let server = serverManager.selectedChatServer else {
            resetConversationState(clearMessages: true)
            isConnected = false
            connectionStatus = .disconnected
            return
        }

        serverSelectionTask?.cancel()
        serverSelectionTask = Task { [weak self] in
            await self?.activateServer(server, startFreshConversation: true, forceReconnect: false)
        }
    }

    func pairAndConnect(code: String) async {
        // Empty code means the server has require_pairing: false — skip pairing and connect directly.
        guard !code.isEmpty else {
            resetConversationState(clearMessages: true)
            await connect()
            if isConnected {
                await startSession()
            }
            return
        }
        resetConversationState(clearMessages: true)
        connectionStatus = .connecting
        do {
            let token = try await client.pair(baseURL: serverURL, code: code)
            authToken = token
            UserDefaults.standard.set(token, forKey: "authToken_\(serverURL)")
            // Keep server.authToken as source of truth so management works without
            // an active chat connection (effectiveToken fallback in ServerDetailView).
            if let selectedID = serverManager.selectedChatServerID {
                serverManager.updateToken(id: selectedID, token: token)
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
            await startSession()
        } catch {
            guard !isCancellationError(error) else {
                if !Task.isCancelled {
                    connectionStatus = .disconnected
                }
                return
            }
            errorMessage = error.localizedDescription
            connectionStatus = .error(error.localizedDescription)
        }
    }

    func connect() async {
        errorMessage = nil
        isConnected = false
        connectionStatus = .connecting
        let savedToken = UserDefaults.standard.string(forKey: "authToken_\(serverURL)")
        if let saved = savedToken {
            authToken = saved
            if let selectedID = serverManager.selectedChatServerID {
                serverManager.updateToken(id: selectedID, token: saved)
            }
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
            guard !isCancellationError(error) else {
                if !Task.isCancelled {
                    connectionStatus = .disconnected
                }
                return
            }
            errorMessage = error.localizedDescription
            connectionStatus = .error(error.localizedDescription)
        }
    }

    func startSession(cwd: String? = nil, createConversationRecord: Bool = false) async {
        guard isConnected else {
            errorMessage = "Not connected to a ZeroClaw server"
            return
        }

        do {
            let result = try await client.createSession(cwd: cwd, agentAlias: "default")
            sessionId = result.sessionId
            if createConversationRecord {
                conversationStore.startNew(
                    title: "New Chat",
                    modelName: modelPicker.selectedModel,
                    serverURL: serverURL,
                    sessionId: result.sessionId
                )
            }
        } catch {
            guard !isCancellationError(error) else { return }
            errorMessage = "Failed to create session: \(error.localizedDescription)"
        }
    }

    func restoreConversation(_ conversation: ConversationRecord) {
        serverSelectionTask?.cancel()
        serverSelectionTask = Task { [weak self] in
            await self?.restoreConversationState(conversation)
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
                let result = try await client.sendPrompt(
                    sessionId: sessionId,
                    prompt: text,
                    onUpdate: { [weak self] update in
                        Task { @MainActor in
                            await self?.applyUpdate(update, to: assistantID)
                        }
                    }
                )
                if let content = result.content, !content.isEmpty {
                    await applyPromptResultContent(content, to: assistantID)
                }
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
        currentStreamTask?.cancel()
        await client.disconnect()
        isConnected = false
        sessionId = nil
        connectionStatus = .disconnected
    }

    func clearMessages() {
        messages.removeAll()
    }

    func addServer(_ server: ServerConnection) {
        let previouslySelectedServerID = serverManager.selectedChatServerID
        serverManager.add(server)

        guard previouslySelectedServerID == nil, serverManager.selectedChatServerID == server.id else {
            return
        }

        selectServer(server)
    }

    func removeServer(_ server: ServerConnection) {
        let removedSelectedChatServer = serverManager.selectedChatServerID == server.id
        serverManager.remove(server)

        if removedSelectedChatServer {
            if let nextServer = serverManager.selectedChatServer {
                serverSelectionTask?.cancel()
                serverSelectionTask = Task { [weak self] in
                    await self?.activateServer(nextServer, startFreshConversation: true)
                }
            } else {
                serverSelectionTask?.cancel()
                isConnected = false
                Task { await disconnect() }
                serverURL = ""
                authToken = nil
                resetConversationState(clearMessages: true)
                connectionStatus = .disconnected
            }
        }
    }

    func loadConversations() {
        conversationStore.refresh()
    }

    func deleteConversation(_ conversation: ConversationRecord) {
        if !conversation.serverURL.isEmpty {
            if chatSlotsByServerURL[conversation.serverURL]?.conversationID == conversation.id {
                chatSlotsByServerURL.removeValue(forKey: conversation.serverURL)
            }
        }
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

    private func applyPromptResultContent(_ content: String, to messageId: String) {
        guard let idx = messages.firstIndex(where: { $0.id == messageId }) else { return }
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if messages[idx].content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages[idx].content = trimmed
        }
    }

    private func persistIfNeeded() async {
        let active = ensureActiveConversationRecord()
        conversationStore.saveMessages(messages, to: active)
        storeCurrentChatSlot(using: active)
    }

    private func restoreConversationState(_ conversation: ConversationRecord) async {
        if let server = serverManager.servers.first(where: { $0.url == conversation.serverURL }) {
            await activateServer(server, startFreshConversation: false)
        }

        messages = conversationStore.restoreMessages(from: conversation)
        conversationStore.selectConversation(conversation)
        sessionId = conversation.sessionId
        if !conversation.modelName.isEmpty {
            modelPicker.selectModel(conversation.modelName)
        }
        storeCurrentChatSlot(using: conversation)
    }

    private func activateServer(
        _ server: ServerConnection,
        startFreshConversation: Bool,
        forceReconnect: Bool = true
    ) async {
        guard !server.url.isEmpty else {
            resetConversationState(clearMessages: true)
            connectionStatus = .disconnected
            return
        }

        let previousServerID = serverManager.selectedChatServerID
        let previousServerURL = serverURL
        let previousAuthToken = authToken

        if !previousServerURL.isEmpty, previousServerURL != server.url {
            storeCurrentChatSlot()
        }

        serverManager.selectChatServer(server.id)
        serverURL = server.url
        authToken = server.authToken

        let serverChanged = previousServerID != server.id || previousServerURL != server
            .url || previousAuthToken != server.authToken
        let shouldRestoreExistingConversation = !startFreshConversation && hasSavedConversation(for: server.url)

        let requiresReconnect = forceReconnect || serverChanged || !isConnected

        if requiresReconnect {
            if isConnected || connectionStatus == .connecting {
                await disconnect()
            }
            resetConversationState(clearMessages: false)
            await connect()
        } else {
            currentStreamTask?.cancel()
            currentStreamTask = nil
            sessionId = nil
            isStreaming = false
            errorMessage = nil
        }

        guard !Task.isCancelled, isConnected else { return }
        if startFreshConversation {
            clearCurrentChatState(clearMessages: true)
            await startSession()
            if let conversation = conversationStore.activeConversation {
                storeCurrentChatSlot(using: conversation)
            } else {
                storeCurrentChatSlot()
            }
        } else if shouldRestoreExistingConversation {
            restoreChatState(for: server.url)
            if requiresReconnect {
                // The UI can restore a prior transcript locally, but a new ACP socket
                // still needs a fresh live session before follow-up prompts will work.
                await startSession()
                if let conversation = conversationStore.activeConversation {
                    conversationStore.updateConversationContext(
                        conversation,
                        modelName: modelPicker.selectedModel,
                        serverURL: serverURL,
                        sessionId: sessionId
                    )
                    storeCurrentChatSlot(using: conversation)
                } else {
                    storeCurrentChatSlot()
                }
            }
        } else {
            clearCurrentChatState(clearMessages: true)
            await startSession()
            storeCurrentChatSlot()
        }
    }

    private func resetConversationState(clearMessages: Bool) {
        currentStreamTask?.cancel()
        currentStreamTask = nil
        sessionId = nil
        isStreaming = false
        errorMessage = nil
        conversationStore.clearActiveConversation()
        if clearMessages {
            messages.removeAll()
        }
    }

    private func clearCurrentChatState(clearMessages: Bool) {
        currentStreamTask?.cancel()
        currentStreamTask = nil
        sessionId = nil
        isStreaming = false
        errorMessage = nil
        conversationStore.clearActiveConversation()
        if clearMessages {
            messages.removeAll()
        }
    }

    private func ensureActiveConversationRecord() -> ConversationRecord {
        if let active = conversationStore.activeConversation {
            conversationStore.updateConversationContext(
                active,
                modelName: modelPicker.selectedModel,
                serverURL: serverURL,
                sessionId: sessionId
            )
            return active
        }

        return conversationStore.startNewRecord(
            title: "New Chat",
            modelName: modelPicker.selectedModel,
            serverURL: serverURL,
            sessionId: sessionId
        )
    }

    private func storeCurrentChatSlot(using conversation: ConversationRecord? = nil) {
        guard !serverURL.isEmpty else { return }

        let activeConversation = conversation ?? conversationStore.activeConversation
        let slot = ServerChatSlot(
            messages: messages,
            sessionId: sessionId,
            conversationID: activeConversation?.id,
            modelName: modelPicker.selectedModel
        )
        chatSlotsByServerURL[serverURL] = slot
    }

    private func restoreChatState(for serverURL: String) {
        if let slot = chatSlotsByServerURL[serverURL] {
            messages = slot.messages
            sessionId = slot.sessionId
            if
                let conversationID = slot.conversationID,
                let conversation = conversationStore.conversation(id: conversationID)
            {
                conversationStore.selectConversation(conversation)
            } else {
                conversationStore.clearActiveConversation()
            }
            if !slot.modelName.isEmpty {
                modelPicker.selectModel(slot.modelName)
            }
            return
        }

        if let conversation = conversationStore.mostRecentConversation(for: serverURL) {
            messages = conversationStore.restoreMessages(from: conversation)
            sessionId = conversation.sessionId
            conversationStore.selectConversation(conversation)
            if !conversation.modelName.isEmpty {
                modelPicker.selectModel(conversation.modelName)
            }
            chatSlotsByServerURL[serverURL] = ServerChatSlot(
                messages: messages,
                sessionId: sessionId,
                conversationID: conversation.id,
                modelName: conversation.modelName
            )
            return
        }

        conversationStore.clearActiveConversation()
        messages.removeAll()
        sessionId = nil
    }

    private func hasSavedConversation(for serverURL: String) -> Bool {
        chatSlotsByServerURL[serverURL] != nil || conversationStore.mostRecentConversation(for: serverURL) != nil
    }

    private func isCancellationError(_ error: Error) -> Bool {
        if error is CancellationError {
            return true
        }

        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }
}

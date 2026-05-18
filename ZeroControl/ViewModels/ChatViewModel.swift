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

    private let client: any ACPClientProtocol
    private var currentStreamTask: Task<Void, Error>?
    private var meta: ZeroClawMetaInfo?
    private var modelName: String?

    var displayModel: String {
        modelName ?? meta?.defaultModel ?? "unknown"
    }

    enum ConnectionStatus: Equatable {
        case disconnected
        case connecting
        case connected
        case error(String)
    }

    init(client: some ACPClientProtocol) {
        self.client = client
    }

    func connect() async {
        connectionStatus = .connecting
        let config = ACPConnectionConfig(url: serverURL, authToken: authToken)
        guard config.isValid else {
            connectionStatus = .error("Invalid server URL")
            return
        }
        do {
            try await client.connect(to: config)
            let initResult = try await client.initialize()
            meta = initResult.meta?.zeroclaw
            isConnected = true
            connectionStatus = .connected
        } catch {
            connectionStatus = .error(error.localizedDescription)
        }
    }

    func startSession(cwd: String? = nil) async {
        do {
            let result = try await client.createSession(cwd: cwd)
            sessionId = result.sessionId
        } catch {
            errorMessage = "Failed to create session: \(error.localizedDescription)"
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
            } catch {
                if !Task.isCancelled {
                    errorMessage = error.localizedDescription
                    await finalizeMessage(assistantID)
                }
            }
            isStreaming = false
        }
    }

    func stop() {
        currentStreamTask?.cancel()
        if let sessionId {
            Task { await client.cancelPrompt(sessionId: sessionId) }
        }
        isStreaming = false
    }

    func endSession() {
        if let sessionId {
            Task { await client.stopSession(sessionId: sessionId) }
        }
        Task { await disconnect() }
    }

    func disconnect() async {
        await client.disconnect()
        isConnected = false
        connectionStatus = .disconnected
    }

    func clearMessages() {
        messages.removeAll()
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
                let idx = messages[idx].toolCalls?.firstIndex(where: { $0.id == callId })
            {
                messages[idx].toolCalls?[idx].result = update.rawOutput
                messages[idx].toolCalls?[idx].status = update.status == "finished" ? .finished : .error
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
}

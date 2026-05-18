import Foundation

enum ChatRole: String, Codable, Sendable {
    case user
    case assistant
}

struct ChatMessage: Identifiable, Equatable, Sendable {
    let id: String
    let role: ChatRole
    var content: String
    var reasoningContent: String?
    var toolCalls: [ToolCallData]?
    var isStreaming: Bool
    var isThinking: Bool
    var timestamp: Date

    init(
        id: String = UUID().uuidString,
        role: ChatRole,
        content: String = "",
        reasoningContent: String? = nil,
        toolCalls: [ToolCallData]? = nil,
        isStreaming: Bool = false,
        isThinking: Bool = false,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.reasoningContent = reasoningContent
        self.toolCalls = toolCalls
        self.isStreaming = isStreaming
        self.isThinking = isThinking
        self.timestamp = timestamp
    }

    struct ToolCallData: Identifiable, Equatable, Sendable {
        let id: String
        let name: String
        let arguments: String
        var result: String?
        var status: ToolCallStatus

        enum ToolCallStatus: String, Sendable, Equatable {
            case pending
            case running
            case finished
            case error
        }
    }
}

extension ChatMessage {
    static func userMessage(_ text: String) -> ChatMessage {
        ChatMessage(role: .user, content: text)
    }

    static func streamingAssistant(id: String? = nil) -> ChatMessage {
        ChatMessage(
            id: id ?? UUID().uuidString,
            role: .assistant,
            content: "",
            isStreaming: true
        )
    }
}

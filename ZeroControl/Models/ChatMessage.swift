import Foundation

enum ChatRole: String, Codable {
    case user
    case assistant
}

enum ToolCallStatus: String, Equatable {
    case pending
    case running
    case finished
    case error
}

struct ChatMessage: Identifiable, Equatable {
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

    struct ToolCallData: Identifiable, Equatable {
        let id: String
        let name: String
        let arguments: String
        var result: String?
        var status: ToolCallStatus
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

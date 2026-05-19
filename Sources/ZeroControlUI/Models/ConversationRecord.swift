import Foundation
import SwiftData

@Model
final class ConversationRecord {
    var id: String
    var title: String
    var modelName: String
    var serverURL: String
    var sessionId: String?
    var createdAt: Date
    var updatedAt: Date
    var lastPreview: String

    @Relationship(deleteRule: .cascade) var messages: [MessageRecord]?

    init(
        id: String = UUID().uuidString,
        title: String = "New Chat",
        modelName: String = "",
        serverURL: String = "",
        sessionId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.modelName = modelName
        self.serverURL = serverURL
        self.sessionId = sessionId
        createdAt = Date()
        updatedAt = Date()
        lastPreview = ""
    }
}

@Model
final class MessageRecord {
    var id: String
    var recordID: String
    var role: String
    var content: String
    var reasoningContent: String?
    var toolCallsJSON: String?
    var toolResultsJSON: String?
    var messageOrder: Int
    var timestamp: Date

    @Relationship(inverse: \ConversationRecord.messages) var conversation: ConversationRecord?

    init(from msg: ChatMessage, order: Int) {
        id = UUID().uuidString
        recordID = msg.id
        role = msg.role.rawValue
        content = msg.content
        reasoningContent = msg.reasoningContent
        toolCallsJSON = {
            guard let calls = msg.toolCalls else { return nil }
            let snapshots = calls.map { ToolCallSnapshot(from: $0) }
            guard let data = try? JSONEncoder().encode(snapshots) else { return nil }
            return String(data: data, encoding: .utf8)
        }()
        messageOrder = order
        timestamp = msg.timestamp
    }

    func toChatMessage() -> ChatMessage? {
        guard let role = ChatRole(rawValue: role) else { return nil }
        let calls: [ChatMessage.ToolCallData]? = toolCallsJSON.flatMap { json in
            guard
                let data = json.data(using: .utf8),
                let snapshots = try? JSONDecoder().decode([ToolCallSnapshot].self, from: data) else { return nil }
            return snapshots.map { $0.toToolCallData() }
        }
        return ChatMessage(
            id: recordID,
            role: role,
            content: content,
            reasoningContent: reasoningContent?.isEmpty == false ? reasoningContent : nil,
            toolCalls: calls,
            isStreaming: false,
            timestamp: timestamp
        )
    }
}

private struct ToolCallSnapshot: Codable {
    let id: String
    let name: String
    let arguments: String
    let result: String?
    let status: String

    init(from call: ChatMessage.ToolCallData) {
        id = call.id
        name = call.name
        arguments = call.arguments
        result = call.result
        status = call.status.rawValue
    }

    func toToolCallData() -> ChatMessage.ToolCallData {
        ChatMessage.ToolCallData(
            id: id,
            name: name,
            arguments: arguments,
            result: result,
            status: ToolCallStatus(rawValue: status) ?? .finished
        )
    }
}

import Foundation
import SwiftData
import SwiftUI

@MainActor
@Observable
final class ConversationStore {
    private var context: ModelContext?
    private(set) var conversations: [ConversationRecord] = []
    private(set) var activeConversation: ConversationRecord?

    init(container: ModelContainer? = nil) {
        if let container {
            configure(container: container)
        } else if let container = try? ModelContainer(for: ConversationRecord.self, MessageRecord.self) {
            configure(container: container)
        }
    }

    var hasActiveConversation: Bool {
        activeConversation != nil
    }

    func configure(container: ModelContainer) {
        context = ModelContext(container)
        fetchConversations()
    }

    func startNew(
        title: String = "New Chat",
        modelName: String = "",
        serverURL: String = "",
        sessionId: String? = nil
    ) {
        let record = ConversationRecord(
            title: title,
            modelName: modelName,
            serverURL: serverURL,
            sessionId: sessionId
        )
        context?.insert(record)
        activeConversation = record
        conversations.insert(record, at: 0)
        save()
    }

    @discardableResult
    func startNewRecord(
        title: String = "New Chat",
        modelName: String = "",
        serverURL: String = "",
        sessionId: String? = nil
    ) -> ConversationRecord {
        startNew(title: title, modelName: modelName, serverURL: serverURL, sessionId: sessionId)
        return activeConversation!
    }

    func selectConversation(_ conversation: ConversationRecord) {
        activeConversation = conversation
    }

    func conversation(id: String) -> ConversationRecord? {
        conversations.first { $0.id == id }
    }

    func mostRecentConversation(for serverURL: String) -> ConversationRecord? {
        conversations.first { $0.serverURL == serverURL }
    }

    func clearActiveConversation() {
        activeConversation = nil
    }

    func updateConversationContext(
        _ conversation: ConversationRecord,
        modelName: String,
        serverURL: String,
        sessionId: String?
    ) {
        conversation.updatedAt = Date()
        conversation.modelName = modelName
        conversation.serverURL = serverURL
        conversation.sessionId = sessionId
        save()
        fetchConversations()
    }

    func saveMessages(_ messages: [ChatMessage], to conversation: ConversationRecord) {
        conversation.updatedAt = Date()
        if let firstUser = messages.first(where: { $0.role == .user }) {
            conversation.lastPreview = String(firstUser.content.prefix(100))
        }
        if conversation.title == "New Chat", let first = messages.first(where: { $0.role == .user }) {
            conversation.title = String(first.content.prefix(50))
        }
        conversation.messages?.forEach { context?.delete($0) }
        conversation.messages = messages.enumerated().map { MessageRecord(from: $0.1, order: $0.0) }
        save()
        fetchConversations()
    }

    func restoreMessages(from conversation: ConversationRecord) -> [ChatMessage] {
        (conversation.messages ?? [])
            .sorted { $0.messageOrder < $1.messageOrder }
            .compactMap { $0.toChatMessage() }
    }

    func deleteConversation(_ conversation: ConversationRecord) {
        context?.delete(conversation)
        if activeConversation?.id == conversation.id {
            activeConversation = nil
        }
        conversations.removeAll { $0.id == conversation.id }
        save()
    }

    func deleteAll() {
        for conv in conversations {
            context?.delete(conv)
        }
        conversations.removeAll()
        activeConversation = nil
        save()
    }

    private func fetchConversations() {
        guard let context else { return }
        let descriptor = FetchDescriptor<ConversationRecord>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        conversations = (try? context.fetch(descriptor)) ?? []
    }

    func refresh() {
        fetchConversations()
    }

    private func save() {
        try? context?.save()
    }
}

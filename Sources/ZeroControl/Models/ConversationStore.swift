import Foundation
import SwiftData
import SwiftUI

@MainActor
@Observable
final class ConversationStore {
    private var context: ModelContext?
    private(set) var conversations: [ConversationRecord] = []
    private(set) var activeConversation: ConversationRecord?

    var hasActiveConversation: Bool {
        activeConversation != nil
    }

    func configure(container: ModelContainer) {
        context = ModelContext(container)
        fetchConversations()
    }

    func startNew(title: String = "New Chat", modelName: String = "", serverURL: String = "") {
        let record = ConversationRecord(
            title: title,
            modelName: modelName,
            serverURL: serverURL
        )
        context?.insert(record)
        activeConversation = record
        conversations.insert(record, at: 0)
        save()
    }

    func selectConversation(_ conversation: ConversationRecord) {
        activeConversation = conversation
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

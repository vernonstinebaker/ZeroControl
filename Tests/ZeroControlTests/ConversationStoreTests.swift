import SwiftData
import XCTest
@testable import ZeroControlMac

@MainActor
final class ConversationStoreTests: XCTestCase {
    private var store: ConversationStore!
    private var container: ModelContainer!

    override func setUp() {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try! ModelContainer(for: ConversationRecord.self, MessageRecord.self, configurations: config)
        store = ConversationStore()
        store.configure(container: container)
    }

    func testInitialState() {
        XCTAssertTrue(store.conversations.isEmpty)
        XCTAssertNil(store.activeConversation)
        XCTAssertFalse(store.hasActiveConversation)
    }

    func testStartNewConversation() {
        store.startNew(title: "Test Chat", modelName: "gpt-4", serverURL: "http://localhost:42617")
        XCTAssertEqual(store.conversations.count, 1)
        XCTAssertEqual(store.conversations.first?.title, "Test Chat")
        XCTAssertEqual(store.activeConversation?.title, "Test Chat")
    }

    func testStartNewIsFirstInList() {
        store.startNew(title: "First")
        store.startNew(title: "Second")
        XCTAssertEqual(store.conversations.first?.title, "Second")
        XCTAssertEqual(store.conversations.count, 2)
    }

    func testSelectConversation() throws {
        store.startNew(title: "Chat 1")
        let conv2 = try XCTUnwrap(store.conversations.first)
        store.startNew(title: "Chat 2")
        store.selectConversation(conv2)
        XCTAssertEqual(store.activeConversation?.title, "Chat 1")
    }

    func testSaveMessages() throws {
        store.startNew(title: "Test")
        let msgs = [
            ChatMessage.userMessage("Hello"),
            ChatMessage(role: .assistant, content: "Hi there!")
        ]
        let conv = try XCTUnwrap(store.activeConversation)
        store.saveMessages(msgs, to: conv)
        XCTAssertNotNil(conv.lastPreview)
    }

    func testSaveMessagesUpdatesTitleFromUserMessage() throws {
        store.startNew()
        let msgs = [ChatMessage.userMessage("What is the meaning of life?")]
        let conv = try XCTUnwrap(store.activeConversation)
        store.saveMessages(msgs, to: conv)
        XCTAssertEqual(conv.title, "What is the meaning of life?")
    }

    func testRestoreMessages() throws {
        store.startNew(title: "Test")
        let msgs = [
            ChatMessage.userMessage("Hello"),
            ChatMessage(role: .assistant, content: "Hi!")
        ]
        let conv = try XCTUnwrap(store.activeConversation)
        store.saveMessages(msgs, to: conv)
        let restored = store.restoreMessages(from: conv)
        XCTAssertEqual(restored.count, 2)
        XCTAssertEqual(restored.first?.content, "Hello")
        XCTAssertEqual(restored.last?.content, "Hi!")
    }

    func testDeleteConversation() throws {
        store.startNew(title: "Delete Me")
        let conv = try XCTUnwrap(store.conversations.first)
        store.deleteConversation(conv)
        XCTAssertTrue(store.conversations.isEmpty)
        XCTAssertNil(store.activeConversation)
    }

    func testDeleteNonActiveConversation() throws {
        store.startNew(title: "Delete")
        let toDelete = try XCTUnwrap(store.activeConversation)
        store.startNew(title: "Keep")
        store.deleteConversation(toDelete)
        XCTAssertEqual(store.conversations.count, 1)
        XCTAssertEqual(store.activeConversation?.title, "Keep")
    }

    func testDeleteAll() {
        store.startNew(title: "A")
        store.startNew(title: "B")
        store.startNew(title: "C")
        store.deleteAll()
        XCTAssertTrue(store.conversations.isEmpty)
        XCTAssertNil(store.activeConversation)
    }

    func testRefresh() {
        store.startNew(title: "Visible")
        let countBefore = store.conversations.count
        store.refresh()
        XCTAssertEqual(store.conversations.count, countBefore)
    }
}

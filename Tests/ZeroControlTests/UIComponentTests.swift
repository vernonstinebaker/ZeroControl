import XCTest
import SwiftUI
@testable import ZeroControlMac

@MainActor
final class UIComponentTests: XCTestCase {
    // MARK: - StatBadge

    func testStatBadgeRendersLabelAndValue() {
        let badge = StatBadge(label: "Model", value: "gpt-4")
        let hostingVC = NSHostingController(rootView: badge)
        XCTAssertNotNil(hostingVC.view)
    }

    // MARK: - ServerConnection displayName

    func testServerCardDisplayName() {
        let s1 = ServerConnection(name: "My Server", url: "http://localhost:42617")
        XCTAssertEqual(s1.displayName, "My Server")

        let s2 = ServerConnection(name: "", url: "http://example.com:42617")
        XCTAssertEqual(s2.displayName, "example.com")

        let s3 = ServerConnection(name: "", url: "")
        XCTAssertEqual(s3.displayName, "New Server")
    }

    // MARK: - ChatMessage

    func testChatMessageUserFactory() {
        let msg = ChatMessage.userMessage("Test")
        XCTAssertEqual(msg.role, .user)
        XCTAssertEqual(msg.content, "Test")
        XCTAssertFalse(msg.isStreaming)
        XCTAssertFalse(msg.isThinking)
    }

    func testChatMessageStreamingFactory() {
        let msg = ChatMessage.streamingAssistant(id: "fixed-id")
        XCTAssertEqual(msg.role, .assistant)
        XCTAssertTrue(msg.isStreaming)
        XCTAssertEqual(msg.id, "fixed-id")
    }

    func testChatMessageStreamingWithoutIDGeneratesUUID() {
        let msg = ChatMessage.streamingAssistant()
        XCTAssertFalse(msg.id.isEmpty)
    }

    func testChatMessageEquality() {
        let ts = Date()
        let a = ChatMessage(id: "same", role: .user, content: "Hello", timestamp: ts)
        let b = ChatMessage(id: "same", role: .user, content: "Hello", timestamp: ts)
        let c = ChatMessage(id: "diff", role: .user, content: "Hello", timestamp: ts)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    func testToolCallDataEquality() {
        let a = ChatMessage.ToolCallData(id: "tc-1", name: "calc", arguments: "1+1", status: .pending)
        let b = ChatMessage.ToolCallData(id: "tc-1", name: "calc", arguments: "1+1", status: .pending)
        let c = ChatMessage.ToolCallData(id: "tc-2", name: "calc", arguments: "1+1", status: .pending)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    // MARK: - DiscoveredGateway

    func testDiscoveredGatewayIdentity() {
        let a = DiscoveredGateway(id: "gw-1", name: "Gateway 1", url: "http://gw1:42617")
        let b = DiscoveredGateway(id: "gw-1", name: "Gateway 1", url: "http://gw1:42617")
        let c = DiscoveredGateway(id: "gw-2", name: "Gateway 2", url: "http://gw2:42617")
        XCTAssertEqual(a.id, b.id)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    // MARK: - AppearancePicker

    func testAppAppearanceAllCases() {
        let all = AppAppearance.allCases
        XCTAssertEqual(all.count, 3)
        XCTAssertTrue(all.contains(.system))
        XCTAssertTrue(all.contains(.light))
        XCTAssertTrue(all.contains(.dark))
    }

    func testAppAppearanceDisplayNameUnique() {
        let names = Set(AppAppearance.allCases.map { $0.displayName })
        XCTAssertEqual(names.count, 3)
    }

    // MARK: - ConnectionStatus

    func testConnectionStatusEquality() {
        XCTAssertEqual(ChatViewModel.ConnectionStatus.disconnected, .disconnected)
        XCTAssertEqual(ChatViewModel.ConnectionStatus.connecting, .connecting)
        XCTAssertEqual(ChatViewModel.ConnectionStatus.connected, .connected)
        XCTAssertEqual(ChatViewModel.ConnectionStatus.error("msg"), .error("msg"))
        XCTAssertNotEqual(ChatViewModel.ConnectionStatus.error("a"), .error("b"))
    }
}

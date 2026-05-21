import XCTest
@testable import ZeroControlMac

@MainActor
final class ServerManagerTests: XCTestCase {
    private var manager: ServerManager!

    override func setUp() {
        UserDefaults.standard.removeObject(forKey: "serverConnections_v1")
        UserDefaults.standard.removeObject(forKey: "selectedChatServerID")
        UserDefaults.standard.removeObject(forKey: "activeServerID")
        manager = ServerManager()
    }

    func testInitialState() {
        XCTAssertTrue(manager.servers.isEmpty)
        XCTAssertNil(manager.selectedChatServer)
        XCTAssertNil(manager.selectedChatServerID)
    }

    func testAddFirstServerBecomesSelectedChatServer() {
        let s = ServerConnection(name: "Test", url: "http://localhost:42617")
        manager.add(s)
        XCTAssertEqual(manager.servers.count, 1)
        XCTAssertEqual(manager.selectedChatServerID, s.id)
    }

    func testAddMultipleServers() {
        let s1 = ServerConnection(name: "Server 1", url: "http://s1:1")
        let s2 = ServerConnection(name: "Server 2", url: "http://s2:2")
        manager.add(s1)
        manager.add(s2)
        XCTAssertEqual(manager.servers.count, 2)
        XCTAssertEqual(manager.selectedChatServerID, s1.id)
    }

    func testSelectChatServer() {
        let s1 = ServerConnection(name: "S1", url: "http://s1:1")
        let s2 = ServerConnection(name: "S2", url: "http://s2:2")
        manager.add(s1)
        manager.add(s2)
        manager.selectChatServer(s2.id)
        XCTAssertEqual(manager.selectedChatServerID, s2.id)
    }

    func testRemoveSelectedChatServerSwitchesToNext() {
        let s1 = ServerConnection(name: "S1", url: "http://s1:1")
        let s2 = ServerConnection(name: "S2", url: "http://s2:2")
        manager.add(s1)
        manager.add(s2)
        manager.remove(s1)
        XCTAssertEqual(manager.selectedChatServerID, s2.id)
    }

    func testRemoveOnlyServerClearsSelectedChatServer() {
        let s = ServerConnection(name: "S1", url: "http://s1:1")
        manager.add(s)
        manager.remove(s)
        XCTAssertNil(manager.selectedChatServerID)
        XCTAssertTrue(manager.servers.isEmpty)
    }

    func testUpdateServer() {
        let s = ServerConnection(name: "Old", url: "http://old:1")
        manager.add(s)
        var updated = s
        updated.name = "New"
        manager.update(updated)
        XCTAssertEqual(manager.servers.first?.name, "New")
    }

    func testSelectedChatServerComputedProperty() {
        let s = ServerConnection(name: "Test", url: "http://test:1")
        manager.add(s)
        XCTAssertEqual(manager.selectedChatServer, s)
    }

    func testRemoveNonExistentServerDoesNothing() {
        let s = ServerConnection(name: "S1", url: "http://s1:1")
        manager.add(s)
        manager.remove(ServerConnection(id: "nonexistent"))
        XCTAssertEqual(manager.servers.count, 1)
    }

    func testPersistAndLoad() {
        let s = ServerConnection(name: "Persisted", url: "http://persist:1", authToken: "token123")
        manager.add(s)
        let newManager = ServerManager()
        XCTAssertEqual(newManager.servers.count, 1)
        XCTAssertEqual(newManager.servers.first?.name, "Persisted")
        XCTAssertEqual(newManager.selectedChatServerID, s.id)
    }

    func testLegacyActiveServerIDMigratesToSelectedChatServerID() throws {
        let server = ServerConnection(name: "Legacy", url: "http://legacy:1")
        let data = try JSONEncoder().encode([server])
        UserDefaults.standard.set(data, forKey: "serverConnections_v1")
        UserDefaults.standard.set(server.id, forKey: "activeServerID")

        let migratedManager = ServerManager()

        XCTAssertEqual(migratedManager.selectedChatServerID, server.id)
        XCTAssertEqual(UserDefaults.standard.string(forKey: "selectedChatServerID"), server.id)
        XCTAssertNil(UserDefaults.standard.string(forKey: "activeServerID"))
    }
}

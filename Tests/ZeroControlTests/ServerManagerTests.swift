import XCTest
@testable import ZeroControlMac

@MainActor
final class ServerManagerTests: XCTestCase {
    private var manager: ServerManager!

    override func setUp() {
        UserDefaults.standard.removeObject(forKey: "serverConnections_v1")
        UserDefaults.standard.removeObject(forKey: "activeServerID")
        manager = ServerManager()
    }

    func testInitialState() {
        XCTAssertTrue(manager.servers.isEmpty)
        XCTAssertNil(manager.activeServer)
        XCTAssertNil(manager.activeServerID)
    }

    func testAddFirstServerBecomesActive() {
        let s = ServerConnection(name: "Test", url: "http://localhost:42617")
        manager.add(s)
        XCTAssertEqual(manager.servers.count, 1)
        XCTAssertEqual(manager.activeServerID, s.id)
    }

    func testAddMultipleServers() {
        let s1 = ServerConnection(name: "Server 1", url: "http://s1:1")
        let s2 = ServerConnection(name: "Server 2", url: "http://s2:2")
        manager.add(s1)
        manager.add(s2)
        XCTAssertEqual(manager.servers.count, 2)
        XCTAssertEqual(manager.activeServerID, s1.id)
    }

    func testSelectServer() {
        let s1 = ServerConnection(name: "S1", url: "http://s1:1")
        let s2 = ServerConnection(name: "S2", url: "http://s2:2")
        manager.add(s1)
        manager.add(s2)
        manager.selectServer(s2.id)
        XCTAssertEqual(manager.activeServerID, s2.id)
    }

    func testRemoveActiveServerSwitchesToNext() {
        let s1 = ServerConnection(name: "S1", url: "http://s1:1")
        let s2 = ServerConnection(name: "S2", url: "http://s2:2")
        manager.add(s1)
        manager.add(s2)
        manager.remove(s1)
        XCTAssertEqual(manager.activeServerID, s2.id)
    }

    func testRemoveOnlyServerClearsActive() {
        let s = ServerConnection(name: "S1", url: "http://s1:1")
        manager.add(s)
        manager.remove(s)
        XCTAssertNil(manager.activeServerID)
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

    func testActiveServerComputedProperty() {
        let s = ServerConnection(name: "Test", url: "http://test:1")
        manager.add(s)
        XCTAssertEqual(manager.activeServer, s)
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
    }
}

import Foundation

struct ServerConnection: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var name: String
    var url: String
    var authToken: String?

    init(id: String = UUID().uuidString, name: String = "", url: String = "", authToken: String? = nil) {
        self.id = id
        self.name = name
        self.url = url
        self.authToken = authToken
    }

    var displayName: String {
        if !name.isEmpty { return name }
        if let host = URL(string: url)?.host { return host }
        return url.isEmpty ? "New Server" : url
    }
}

@MainActor
@Observable
final class ServerManager {
    private(set) var servers: [ServerConnection] = []
    var activeServerID: String?

    var activeServer: ServerConnection? {
        servers.first { $0.id == activeServerID }
    }

    init() {
        load()
    }

    func add(_ server: ServerConnection) {
        servers.append(server)
        if servers.count == 1 {
            activeServerID = server.id
        }
        save()
    }

    func update(_ server: ServerConnection) {
        if let idx = servers.firstIndex(where: { $0.id == server.id }) {
            servers[idx] = server
            save()
        }
    }

    func remove(_ server: ServerConnection) {
        if activeServerID == server.id {
            activeServerID = servers.first(where: { $0.id != server.id })?.id
        }
        servers.removeAll { $0.id == server.id }
        save()
    }

    func selectServer(_ id: String) {
        activeServerID = id
        save()
    }

    private let storageKey = "serverConnections_v1"

    private func load() {
        guard
            let data = UserDefaults.standard.data(forKey: storageKey),
            let decoded = try? JSONDecoder().decode([ServerConnection].self, from: data) else { return }
        servers = decoded
        if let savedActive = UserDefaults.standard.string(forKey: "activeServerID") {
            activeServerID = savedActive
        } else {
            activeServerID = servers.first?.id
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
        if let active = activeServerID {
            UserDefaults.standard.set(active, forKey: "activeServerID")
        }
    }
}

import Foundation

struct ServerConnection: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var name: String
    var url: String
    var authToken: String?
    /// True when ZeroControl launched this process; reserved for lifecycle management (stop on remove).
    var createdByApp: Bool

    init(
        id: String = UUID().uuidString,
        name: String = "",
        url: String = "",
        authToken: String? = nil,
        createdByApp: Bool = false
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.authToken = authToken
        self.createdByApp = createdByApp
    }

    /// Custom decoder: `createdByApp` is a new field absent from previously persisted
    /// records. Default to `false` so old stored data migrates cleanly without data loss.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        url = try c.decode(String.self, forKey: .url)
        authToken = try c.decodeIfPresent(String.self, forKey: .authToken)
        createdByApp = (try? c.decode(Bool.self, forKey: .createdByApp)) ?? false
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
    var selectedChatServerID: String?

    var selectedChatServer: ServerConnection? {
        servers.first { $0.id == selectedChatServerID }
    }

    init() {
        if ProcessInfo.processInfo.arguments.contains("-ZeroControlUITestMode") {
            resetForUITesting()
        } else {
            load()
        }
    }

    /// Wipes persisted state and optionally seeds servers from UITest launch environment.
    /// Called only when the process argument `-ZeroControlUITestMode` is present.
    /// Does not call `save()` — test state stays in-memory and doesn't pollute UserDefaults
    /// for subsequent non-test launches.
    private func resetForUITesting() {
        UserDefaults.standard.removeObject(forKey: storageKey)
        UserDefaults.standard.removeObject(forKey: selectedChatServerKey)
        UserDefaults.standard.removeObject(forKey: legacyActiveServerKey)
        servers = []
        selectedChatServerID = nil
        let env = ProcessInfo.processInfo.environment
        if let url = env["ZEROCLAW_RADXA_URL"], !url.isEmpty {
            servers.append(ServerConnection(id: "test-radxa", name: "Test Radxa", url: url))
        }
        if let url = env["ZEROCLAW_DOCKER_URL"], !url.isEmpty {
            servers.append(ServerConnection(id: "test-docker", name: "Test Docker", url: url))
        }
        selectedChatServerID = servers.first?.id
    }

    func add(_ server: ServerConnection) {
        var updatedServers = servers
        updatedServers.append(server)
        servers = updatedServers
        if updatedServers.count == 1 {
            selectedChatServerID = server.id
        }
        save()
    }

    func update(_ server: ServerConnection) {
        var updatedServers = servers
        if let idx = updatedServers.firstIndex(where: { $0.id == server.id }) {
            updatedServers[idx] = server
            servers = updatedServers
            save()
        }
    }

    func remove(_ server: ServerConnection) {
        let updatedServers = servers.filter { $0.id != server.id }
        if selectedChatServerID == server.id {
            selectedChatServerID = updatedServers.first?.id
        }
        servers = updatedServers
        save()
    }

    func selectChatServer(_ id: String) {
        selectedChatServerID = id
        save()
    }

    /// Persists a newly-acquired auth token back into the `ServerConnection` record.
    /// Call this after a successful pairing so that `server.authToken` stays as the
    /// single source of truth and does not diverge from the UserDefaults fallback.
    func updateToken(id: String, token: String) {
        var updatedServers = servers
        if let idx = updatedServers.firstIndex(where: { $0.id == id }) {
            updatedServers[idx].authToken = token
            servers = updatedServers
            save()
        }
    }

    private let storageKey = "serverConnections_v1"
    private let selectedChatServerKey = "selectedChatServerID"
    private let legacyActiveServerKey = "activeServerID"

    private func load() {
        guard
            let data = UserDefaults.standard.data(forKey: storageKey),
            let decoded = try? JSONDecoder().decode([ServerConnection].self, from: data) else { return }
        servers = decoded
        if let savedSelected = UserDefaults.standard.string(forKey: selectedChatServerKey) {
            selectedChatServerID = savedSelected
        } else if let savedActive = UserDefaults.standard.string(forKey: legacyActiveServerKey) {
            selectedChatServerID = savedActive
            UserDefaults.standard.set(savedActive, forKey: selectedChatServerKey)
            UserDefaults.standard.removeObject(forKey: legacyActiveServerKey)
        } else {
            selectedChatServerID = servers.first?.id
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
        if let selected = selectedChatServerID {
            UserDefaults.standard.set(selected, forKey: selectedChatServerKey)
        } else {
            UserDefaults.standard.removeObject(forKey: selectedChatServerKey)
        }
        UserDefaults.standard.removeObject(forKey: legacyActiveServerKey)
    }
}

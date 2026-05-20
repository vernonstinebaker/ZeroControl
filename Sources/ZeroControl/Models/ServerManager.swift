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

    // Custom decoder: `createdByApp` is a new field absent from previously persisted
    // records. Default to `false` so old stored data migrates cleanly without data loss.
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
    var activeServerID: String?

    var activeServer: ServerConnection? {
        servers.first { $0.id == activeServerID }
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
        UserDefaults.standard.removeObject(forKey: "activeServerID")
        servers = []
        activeServerID = nil
        let env = ProcessInfo.processInfo.environment
        if let url = env["ZEROCLAW_RADXA_URL"], !url.isEmpty {
            servers.append(ServerConnection(id: "test-radxa", name: "Test Radxa", url: url))
        }
        if let url = env["ZEROCLAW_DOCKER_URL"], !url.isEmpty {
            servers.append(ServerConnection(id: "test-docker", name: "Test Docker", url: url))
        }
        activeServerID = servers.first?.id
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

    /// Persists a newly-acquired auth token back into the `ServerConnection` record.
    /// Call this after a successful pairing so that `server.authToken` stays as the
    /// single source of truth and does not diverge from the UserDefaults fallback.
    func updateToken(id: String, token: String) {
        if let idx = servers.firstIndex(where: { $0.id == id }) {
            servers[idx].authToken = token
            save()
        }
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

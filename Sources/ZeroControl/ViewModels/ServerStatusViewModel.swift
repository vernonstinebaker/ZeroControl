import Foundation

// MARK: - Status types

enum ServerHealthStatus: Equatable {
    case unknown
    case healthy(version: String?)
    case degraded(component: String, detail: String?)
    case offline(error: String)

    var isHealthy: Bool {
        if case .healthy = self { return true }
        return false
    }

    var label: String {
        switch self {
        case .unknown:                           return "Unknown"
        case .healthy:                           return "Online"
        case .degraded(let c, _):               return "Degraded (\(c))"
        case .offline:                           return "Offline"
        }
    }
}

// MARK: - ViewModel

/// Polls all registered servers concurrently and exposes per-server health status.
///
/// Source of truth: `serverManager.servers` — this view model never caches its own
/// copy of the server list. It reads from `serverManager` at each poll cycle.
@MainActor
final class ServerStatusViewModel: ObservableObject {
    @Published private(set) var statuses: [String: ServerHealthStatus] = [:]

    private let serverManager: ServerManager
    private var pollingTask: Task<Void, Never>?

    init(serverManager: ServerManager) {
        self.serverManager = serverManager
    }

    deinit {
        pollingTask?.cancel()
    }

    // MARK: - Public API

    /// Polls all servers once, updating `statuses`.
    func pollAll() async {
        let servers = serverManager.servers
        guard !servers.isEmpty else { return }

        // Pre-mark unknowns for servers that haven't been seen yet
        for server in servers where statuses[server.id] == nil {
            statuses[server.id] = .unknown
        }

        await withTaskGroup(of: (String, ServerHealthStatus).self) { group in
            for server in servers {
                let token = server.authToken
                    ?? UserDefaults.standard.string(forKey: "authToken_\(server.url)")
                    ?? ""
                let client = ManagementClient(baseURL: server.url, token: token)
                let serverID = server.id

                group.addTask(priority: .background) {
                    let status = await Self.probe(client: client)
                    return (serverID, status)
                }
            }

            for await (id, status) in group {
                statuses[id] = status
            }
        }
    }

    /// Starts a polling loop that calls `pollAll()` every `interval` seconds.
    /// Cancels any existing loop first. The first poll fires immediately.
    func startPolling(interval: TimeInterval = 30) {
        pollingTask?.cancel()
        pollingTask = Task(priority: .background) { [weak self] in
            while !Task.isCancelled {
                await self?.pollAll()
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }

    /// Stops the polling loop.
    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    // MARK: - Probe

    private static func probe(client: ManagementClient) async -> ServerHealthStatus {
        do {
            let health = try await client.fetchHealth()

            // Check for any degraded component
            if let components = health.runtime?.components {
                for (name, component) in components where component.status != "ok" {
                    return .degraded(component: name, detail: component.lastError)
                }
            }

            // Fetch version from status (best-effort; health alone is enough)
            let version = try? await client.getApiStatus().version
            return .healthy(version: version)

        } catch ManagementError.httpError(let code, _) {
            return .offline(error: "HTTP \(code)")
        } catch {
            return .offline(error: error.localizedDescription)
        }
    }
}

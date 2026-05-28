import Foundation
import Observation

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
        case .unknown: "Unknown"
        case .healthy: "Online"
        case let .degraded(c, _): "Degraded (\(c))"
        case .offline: "Offline"
        }
    }
}

struct ServerRuntimeComponentSummary: Equatable, Identifiable {
    let id: String
    let name: String
    let status: String
    let detail: String?

    init(name: String, status: String, detail: String?) {
        id = name
        self.name = name
        self.status = status
        self.detail = detail
    }
}

struct ServerDashboardSummary: Equatable {
    let health: ServerHealthStatus
    let version: String?
    let model: String?
    let provider: String?
    let autonomy: String?
    let paired: Bool?
    let requirePairing: Bool?
    let channelCount: Int?
    let sessionCount: Int?
    let cronJobCount: Int?
    let skillBundleCount: Int?
    let components: [ServerRuntimeComponentSummary]
    let lastChecked: Date?
    let lastError: String?

    static let unknown = ServerDashboardSummary(
        health: .unknown,
        version: nil,
        model: nil,
        provider: nil,
        autonomy: nil,
        paired: nil,
        requirePairing: nil,
        channelCount: nil,
        sessionCount: nil,
        cronJobCount: nil,
        skillBundleCount: nil,
        components: [],
        lastChecked: nil,
        lastError: nil
    )

    var isManagementAvailable: Bool {
        channelCount != nil || sessionCount != nil || cronJobCount != nil || skillBundleCount != nil
    }
}

// MARK: - ViewModel

/// Polls all registered servers concurrently and exposes per-server health status.
///
/// Source of truth: `serverManager.servers` — this view model never caches its own
/// copy of the server list. It reads from `serverManager` at each poll cycle.
@MainActor
@Observable
final class ServerStatusViewModel {
    private(set) var statuses: [String: ServerHealthStatus] = [:]
    private(set) var dashboardSummaries: [String: ServerDashboardSummary] = [:]

    @ObservationIgnored private let serverManager: ServerManager
    @ObservationIgnored private var pollingTask: Task<Void, Never>?

    init(serverManager: ServerManager) {
        self.serverManager = serverManager
    }

    // MARK: - Public API

    /// Polls all servers once, updating `statuses`.
    func pollAll() async {
        let servers = serverManager.servers
        let validIDs = Set(servers.map(\.id))
        statuses = statuses.filter { validIDs.contains($0.key) }
        dashboardSummaries = dashboardSummaries.filter { validIDs.contains($0.key) }

        guard !servers.isEmpty else { return }

        // Pre-mark unknowns for servers that haven't been seen yet
        for server in servers where statuses[server.id] == nil {
            statuses[server.id] = .unknown
            dashboardSummaries[server.id] = .unknown
        }

        await withTaskGroup(of: (String, ServerDashboardSummary).self) { group in
            for server in servers {
                let token = server.authToken
                    ?? UserDefaults.standard.string(forKey: "authToken_\(server.url)")
                    ?? ""
                let client = ManagementClient(baseURL: server.url, token: token)
                let serverID = server.id

                group.addTask(priority: .background) {
                    let summary = await Self.probe(client: client, hasCredentials: !token.isEmpty)
                    return (serverID, summary)
                }
            }

            for await (id, summary) in group {
                statuses[id] = summary.health
                dashboardSummaries[id] = summary
            }
        }
    }

    /// Starts a polling loop that calls `pollAll()` every `interval` seconds.
    /// Cancels any existing loop first. The first poll fires immediately.
    func startPolling(interval: TimeInterval = 30) {
        pollingTask?.cancel()
        pollingTask = Task(priority: .background) { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await pollAll()
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }

    /// Stops the polling loop.
    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    func summary(for server: ServerConnection) -> ServerDashboardSummary {
        dashboardSummaries[server.id] ?? .unknown
    }

    // MARK: - Probe

    private static func probe(client: ManagementClient, hasCredentials: Bool) async -> ServerDashboardSummary {
        let checkedAt = Date()
        do {
            let health = try await client.fetchHealth()
            let components = componentSummaries(from: health)
            let degradedComponent = components.first(where: { $0.status != "ok" })

            async let apiStatusTask: StatusResponse? = try? await client.getApiStatus()

            let canUseProtectedManagement = health.requirePairing == false || hasCredentials
            async let channelsTask: [ChannelInfo]? = await canUseProtectedManagement ? (try? client.listChannels()) :
                nil
            async let sessionsTask: [SessionInfo]? = await canUseProtectedManagement ? (try? client.listSessions()) :
                nil
            async let cronJobsTask: [CronJob]? = await canUseProtectedManagement ? (try? client.listCronJobs()) : nil
            async let skillBundlesTask: [SkillBundle]? = await canUseProtectedManagement ?
                (try? client.listSkillBundles()) : nil

            let apiStatus = await apiStatusTask
            let healthStatus: ServerHealthStatus = if let degradedComponent {
                .degraded(component: degradedComponent.name, detail: degradedComponent.detail)
            } else {
                .healthy(version: apiStatus?.version)
            }

            return await ServerDashboardSummary(
                health: healthStatus,
                version: apiStatus?.version,
                model: apiStatus?.model,
                provider: apiStatus?.provider,
                autonomy: apiStatus?.autonomy,
                paired: health.paired,
                requirePairing: health.requirePairing,
                channelCount: channelsTask?.count,
                sessionCount: sessionsTask?.count,
                cronJobCount: cronJobsTask?.count,
                skillBundleCount: skillBundlesTask?.count,
                components: components,
                lastChecked: checkedAt,
                lastError: degradedComponent?.detail
            )

        } catch let ManagementError.httpError(code, _) {
            return ServerDashboardSummary(
                health: .offline(error: "HTTP \(code)"),
                version: nil,
                model: nil,
                provider: nil,
                autonomy: nil,
                paired: nil,
                requirePairing: nil,
                channelCount: nil,
                sessionCount: nil,
                cronJobCount: nil,
                skillBundleCount: nil,
                components: [],
                lastChecked: checkedAt,
                lastError: "HTTP \(code)"
            )
        } catch {
            return ServerDashboardSummary(
                health: .offline(error: error.localizedDescription),
                version: nil,
                model: nil,
                provider: nil,
                autonomy: nil,
                paired: nil,
                requirePairing: nil,
                channelCount: nil,
                sessionCount: nil,
                cronJobCount: nil,
                skillBundleCount: nil,
                components: [],
                lastChecked: checkedAt,
                lastError: error.localizedDescription
            )
        }
    }

    private static func componentSummaries(from health: HealthResponse) -> [ServerRuntimeComponentSummary] {
        (health.runtime?.components ?? [:])
            .map { name, component in
                ServerRuntimeComponentSummary(
                    name: name,
                    status: component.status ?? "unknown",
                    detail: component.lastError
                )
            }
            .sorted { $0.name < $1.name }
    }
}

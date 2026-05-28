import Foundation

final class ManagementClient: Sendable {
    private let baseURL: String
    private let token: String
    private let session: URLSession

    init(baseURL: String, token: String, session: URLSession = .shared) {
        self.baseURL = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        self.token = token
        self.session = session
    }

    // MARK: - Health

    func fetchHealth() async throws -> HealthResponse {
        try await get("/health")
    }

    // MARK: - Config (list)

    func fetchStatus() async throws -> [String: Any] {
        let data = try await getData("/api/config/list")
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ManagementError.invalidResponse
        }
        return json
    }

    func getApiStatus() async throws -> StatusResponse {
        try await get("/api/status")
    }

    func listConfig(prefix: String? = nil) async throws -> ListResponse {
        var path = "/api/config/list"
        if let prefix {
            guard let encoded = prefix.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
                throw ManagementError.invalidURL
            }
            path += "?prefix=\(encoded)"
        }
        return try await get(path)
    }

    // MARK: - Config (property CRUD)

    func getConfigProperty(_ path: String) async throws -> PropValue? {
        guard let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            throw ManagementError.invalidURL
        }
        let data = try await getData("/api/config/prop?path=\(encoded)")
        let json = try JSONSerialization.jsonObject(with: data)
        guard let dict = json as? [String: Any] else { throw ManagementError.invalidResponse }
        if let value = dict["value"] {
            return PropValue(value)
        }
        return nil
    }

    /// Like `getConfigProperty`, but returns `nil` when the server responds with 404
    /// (path absent from config). All other errors are re-thrown so auth failures etc.
    /// are still surfaced to the caller.
    func getConfigPropertyOptional(_ path: String) async throws -> PropValue? {
        do {
            return try await getConfigProperty(path)
        } catch ManagementError.httpError(404, _) {
            return nil
        }
    }

    func setConfigProperty(path: String, value: PropValue) async throws {
        let body: [String: Any] = ["path": path, "value": value.raw]
        let data = try JSONSerialization.data(withJSONObject: body)
        _ = try await putData("/api/config/prop", body: data)
    }

    func setConfigArrayProperty(path: String, values: [String]) async throws {
        let body: [String: Any] = ["path": path, "value": values]
        let data = try JSONSerialization.data(withJSONObject: body)
        _ = try await putData("/api/config/prop", body: data)
    }

    func resetConfigProperty(_ path: String) async throws {
        guard let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            throw ManagementError.invalidURL
        }
        _ = try await deleteData("/api/config/prop?path=\(encoded)")
    }

    // MARK: - Cron Jobs

    func listCronJobs() async throws -> [CronJob] {
        let resp: CronListResponse = try await get("/api/cron")
        return resp.jobs
    }

    func createCronJob(body: CronJobCreateBody) async throws -> CronJob {
        let data = try JSONEncoder().encode(body)
        let resp: CronJobResponse = try await postDecode("/api/cron", body: data)
        return resp.job ?? CronJob(
            id: "", name: nil, expression: "", command: "", prompt: nil,
            jobType: "", model: nil, agentAlias: "", enabled: false,
            sessionTarget: nil, deleteAfterRun: false, delivery: nil,
            allowedTools: nil, createdAt: nil, nextRun: nil, lastRun: nil,
            lastStatus: nil, lastOutput: nil
        )
    }

    func updateCronJob(id: String, body: CronJobPatchBody) async throws -> CronJob {
        let data = try JSONEncoder().encode(body)
        let resp: CronJobResponse = try await patchDecode("/api/cron/\(id)", body: data)
        return resp.job ?? CronJob(
            id: "", name: nil, expression: "", command: "", prompt: nil,
            jobType: "", model: nil, agentAlias: "", enabled: false,
            sessionTarget: nil, deleteAfterRun: false, delivery: nil,
            allowedTools: nil, createdAt: nil, nextRun: nil, lastRun: nil,
            lastStatus: nil, lastOutput: nil
        )
    }

    func deleteCronJob(id: String) async throws {
        _ = try await deleteData("/api/cron/\(id)")
    }

    func runCronJob(id: String) async throws -> CronRunResponse {
        try await post("/api/cron/\(id)/run")
    }

    func listCronRuns(id: String, limit: Int = 20) async throws -> [CronRun] {
        let resp: CronRunsListResponse = try await get("/api/cron/\(id)/runs?limit=\(limit)")
        return resp.runs
    }

    func getCronSettings() async throws -> CronSettings {
        try await get("/api/cron/settings")
    }

    func patchCronSettings(_ settings: CronSettings) async throws -> CronSettingsResponse {
        let data = try JSONEncoder().encode(settings)
        return try await patchDecode("/api/cron/settings", body: data)
    }

    // MARK: - Model Catalog

    func listModelProviders() async throws -> [CatalogProvider] {
        let resp: CatalogResponse = try await get("/api/onboard/catalog")
        return resp.modelProviders
    }

    // MARK: - Skills

    func listSkillBundles() async throws -> [SkillBundle] {
        let resp: SkillBundlesResponse = try await get("/api/skills/bundles")
        return resp.bundles
    }

    func listSkills(bundle: String) async throws -> [SkillSummary] {
        guard let b = bundle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            throw ManagementError.invalidURL
        }
        let resp: SkillListResponse = try await get("/api/skills/bundles/\(b)/skills")
        return resp.skills
    }

    func readSkill(bundle: String, name: String) async throws -> SkillDetail {
        guard
            let b = bundle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
            let n = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else
        {
            throw ManagementError.invalidURL
        }
        return try await get("/api/skills/bundles/\(b)/skills/\(n)")
    }

    func updateSkill(bundle: String, name: String, body: SkillPutBody) async throws {
        guard
            let b = bundle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
            let n = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else
        {
            throw ManagementError.invalidURL
        }
        let data = try JSONEncoder().encode(body)
        try await putData("/api/skills/bundles/\(b)/skills/\(n)", body: data)
    }

    func deleteSkill(bundle: String, name: String, purge: Bool = false) async throws {
        guard
            let b = bundle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
            let n = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else
        {
            throw ManagementError.invalidURL
        }
        try await deleteData("/api/skills/bundles/\(b)/skills/\(n)?purge=\(purge)")
    }

    // MARK: - Config (full tree)

    func fetchFullConfig() async throws -> [String: Any] {
        do {
            let data = try await getData("/api/config")
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw ManagementError.invalidResponse
            }
            return json
        } catch ManagementError.httpError(405, _) {
            // Some ZeroClaw daemon versions (especially minimal/test images) do not
            // register GET /api/config for the full nested tree and return 405.
            // Fall back to the always-available list endpoint and synthesize a
            // nested dictionary from the dotted paths so the explorer UI still works.
            let listResp = try await listConfig()
            return treeFromListEntries(listResp.entries)
        }
    }

    // MARK: - Tool Catalog

    func fetchToolCatalog() async throws -> [ToolDefinition] {
        let resp: ToolCatalogResponse = try await get("/api/tools")
        return resp.tools
    }

    // MARK: - Cost

    func fetchCost(agent: String? = nil, from: String? = nil, to: String? = nil) async throws -> CostSummary? {
        var path = "/api/cost"
        var q: [String] = []
        if let a = agent { q.append("agent=\(a.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? a)") }
        if let f = from { q.append("from=\(f)") }
        if let t = to { q.append("to=\(t)") }
        if !q.isEmpty { path += "?\(q.joined(separator: "&"))" }
        let resp: CostWrapper = try await get(path)
        return resp.cost
    }

    // MARK: - Doctor

    func runDiagnostics() async throws -> DoctorReport {
        try await get("/api/doctor")
    }

    // MARK: - Devices

    func listDevices() async throws -> [DeviceInfo] {
        let resp: DeviceListResponse = try await get("/api/devices")
        return resp.devices
    }

    func deleteDevice(id: String) async throws -> DeviceDeleteResponse {
        let data = try await deleteData("/api/devices/\(id)")
        return try JSONDecoder().decode(DeviceDeleteResponse.self, from: data)
    }

    func rotateDeviceToken(id: String) async throws -> DeviceTokenRotateResponse {
        try await post("/api/devices/\(id)/token/rotate")
    }

    // MARK: - Agent Aliases

    /// Returns the sorted list of agent aliases configured on the server by parsing
    /// `GET /api/config/list?prefix=agents` and extracting the unique second path segment
    /// from entries like `agents.<alias>.enabled`.
    func listAgentAliases() async throws -> [String] {
        let resp = try await listConfig(prefix: "agents")
        var seen = Set<String>()
        var aliases: [String] = []
        for entry in resp.entries {
            let parts = entry.path.split(separator: ".", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count >= 2 else { continue }
            let alias = String(parts[1])
            if seen.insert(alias).inserted {
                aliases.append(alias)
            }
        }
        return aliases.sorted()
    }

    // MARK: - Personality

    func listPersonalityFiles(agent: String? = nil) async throws -> PersonalityIndex {
        var path = "/api/personality"
        if let a = agent { path += "?agent=\(a.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? a)" }
        return try await get(path)
    }

    func readPersonalityFile(filename: String, agent: String? = nil) async throws -> PersonalityFileResponse {
        var path = "/api/personality/\(filename.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? filename)"
        if let a = agent { path += "?agent=\(a.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? a)" }
        return try await get(path)
    }

    func writePersonalityFile(
        filename: String,
        content: String,
        agent: String? = nil,
        expectedMtimeMs: Int64? = nil
    ) async throws -> PersonalityPutResponse {
        var path = "/api/personality/\(filename.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? filename)"
        if let a = agent { path += "?agent=\(a.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? a)" }
        let body = PersonalityPutBody(content: content, expectedMtimeMs: expectedMtimeMs)
        let data = try JSONEncoder().encode(body)
        let resp = try await putData(path, body: data)
        return try JSONDecoder().decode(PersonalityPutResponse.self, from: resp)
    }

    // MARK: - Logs

    func fetchLogs(
        since: String? = nil,
        limit: Int? = nil,
        action: String? = nil,
        category: String? = nil,
        severityMin: String? = nil,
        q: String? = nil,
        hideInternal: Bool? = nil
    ) async throws -> LogsResponse {
        var path = "/api/logs"
        var qs: [String] = []
        if let s = since { qs.append("since_ts=\(s)") }
        if let l = limit { qs.append("limit=\(l)") }
        if let a = action {
            qs.append("action=\(a.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? a)")
        }
        if let c = category {
            qs.append("category=\(c.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? c)")
        }
        if let s = severityMin { qs.append("severity_min=\(s)") }
        if let qu = q { qs.append("q=\(qu.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? qu)") }
        if let h = hideInternal { qs.append("hide_internal=\(h)") }
        if !qs.isEmpty { path += "?\(qs.joined(separator: "&"))" }
        return try await get(path)
    }

    func listModels(provider: String) async throws -> (models: [String], live: Bool) {
        guard let encoded = provider.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            throw ManagementError.invalidURL
        }
        let resp: ModelsResponse = try await get("/api/onboard/catalog/models?model_provider=\(encoded)")
        return (resp.models, resp.live)
    }

    // MARK: - Sessions

    func listSessions(query: String? = nil) async throws -> [SessionInfo] {
        var path = "/api/sessions"
        if let query, let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            path += "?query=\(encoded)"
        }
        let resp: SessionListResponse = try await get(path)
        return resp.sessions
    }

    func getSessionMessages(id: String) async throws -> [SessionMessage] {
        let resp: SessionMessagesResponse = try await get("/api/sessions/\(id)/messages")
        return resp.messages ?? []
    }

    func deleteSession(id: String) async throws {
        _ = try await deleteData("/api/sessions/\(id)")
    }

    func abortSession(id: String) async throws {
        _ = try await postData("/api/sessions/\(id)/abort", body: Data())
    }

    // MARK: - Memory

    func listMemory(query: String? = nil, category: String? = nil, agent: String? = nil) async throws -> [MemoryEntry] {
        var path = "/api/memory"
        var params: [String] = []
        if let query {
            params.append("query=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query)")
        }
        if let category {
            params
                .append(
                    "category=\(category.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? category)"
                )
        }
        if let agent {
            params.append("agent=\(agent.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? agent)")
        }
        if !params.isEmpty { path += "?\(params.joined(separator: "&"))" }
        let resp: MemoryListResponse = try await get(path)
        return resp.entries
    }

    func storeMemory(key: String, content: String, category: String? = nil, agent: String? = nil) async throws {
        let body = MemoryStoreBody(key: key, content: content, category: category, agent: agent)
        let data = try JSONEncoder().encode(body)
        _ = try await postData("/api/memory", body: data)
    }

    func deleteMemory(key: String, agent: String? = nil) async throws {
        var path = "/api/memory/\(key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? key)"
        if let agent {
            let encoded = agent.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? agent
            path += "?agent=\(encoded)"
        }
        _ = try await deleteData(path)
    }

    // MARK: - Channels

    func listChannels() async throws -> [ChannelInfo] {
        let resp: ChannelListResponse = try await get("/api/channels")
        return resp.channels
    }

    func setChannelEnabled(name: String, enabled: Bool) async throws {
        try await setConfigProperty(path: "channels.\(name).enabled", value: PropValue(enabled))
    }

    // MARK: - Config (reload)

    func checkReloadStatus() async throws -> Bool {
        let resp: ReloadStatusResponse = try await get("/api/config/reload-status")
        return resp.pendingReload
    }

    func triggerReload() async throws -> AdminReloadResponse {
        try await post("/admin/reload")
    }

    func restartDaemon() async throws -> AdminReloadResponse {
        try await post("/admin/restart")
    }

    func shutdownDaemon() async throws -> AdminReloadResponse {
        try await post("/admin/shutdown")
    }

    // MARK: - Private helpers

    private func get<T: Decodable>(_ path: String) async throws -> T {
        let data = try await requestData(method: "GET", path: path, body: nil)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func post<T: Decodable>(_ path: String) async throws -> T {
        let data = try await requestData(method: "POST", path: path, body: nil)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func postDecode<T: Decodable>(_ path: String, body: Data) async throws -> T {
        let data = try await requestData(method: "POST", path: path, body: body)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func patchDecode<T: Decodable>(_ path: String, body: Data) async throws -> T {
        let data = try await requestData(method: "PATCH", path: path, body: body)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func getData(_ path: String) async throws -> Data {
        try await requestData(method: "GET", path: path, body: nil)
    }

    private func postData(_ path: String, body: Data) async throws -> Data {
        try await requestData(method: "POST", path: path, body: body)
    }

    private func putData(_ path: String, body: Data) async throws -> Data {
        try await requestData(method: "PUT", path: path, body: body)
    }

    private func deleteData(_ path: String) async throws -> Data {
        try await requestData(method: "DELETE", path: path, body: nil)
    }

    private func requestData(method: String, path: String, body: Data?) async throws -> Data {
        guard let url = URL(string: "\(baseURL)\(path)") else {
            throw ManagementError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
            let bodyStr = String(data: data, encoding: .utf8) ?? ""
            throw ManagementError.httpError((response as? HTTPURLResponse)?.statusCode ?? 0, bodyStr)
        }
        return data
    }
}

enum ManagementError: Error, LocalizedError, Equatable {
    case invalidURL
    case invalidResponse
    case httpError(Int, String)
    case notConnected

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid management URL"
        case .invalidResponse: "Invalid response from server"
        case let .httpError(code, body): "HTTP \(code): \(body)"
        case .notConnected: "Not connected to a server"
        }
    }
}

// MARK: - Config tree fallback helper (outside class to keep type body length under lint limit)

/// Builds a nested [String: Any] tree from flat ListEntry dotted paths (e.g. "agents.foo.bar").
/// Used as a graceful fallback when GET /api/config returns 405 on some daemons.
/// Leaves are represented with their kind (and secret flag) so the existing ConfigNode + row
/// rendering continues to work and show hierarchy + counts.
private func treeFromListEntries(_ entries: [ListEntry]) -> [String: Any] {
    func insert(into dict: inout [String: Any], path: [String], entry: ListEntry) {
        guard !path.isEmpty else { return }
        if path.count == 1 {
            let key = path[0]
            let kind = entry.kind ?? "value"
            let secret = (entry.isSecret ?? false) ? " (secret)" : ""
            let overridden = (entry.isEnvOverridden ?? false) ? " (env)" : ""
            dict[key] = "<\(kind)\(secret)\(overridden)>"
            return
        }
        let head = path[0]
        let tail = Array(path.dropFirst())
        var child: [String: Any] = (dict[head] as? [String: Any]) ?? [:]
        insert(into: &child, path: tail, entry: entry)
        dict[head] = child
    }

    var root: [String: Any] = [:]
    for e in entries {
        let parts = e.path.split(separator: ".").map(String.init)
        guard !parts.isEmpty else { continue }
        insert(into: &root, path: parts, entry: e)
    }
    return root
}

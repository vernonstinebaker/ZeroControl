import Foundation

@MainActor
final class ManagementClient {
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

    func listModels(provider: String) async throws -> (models: [String], live: Bool) {
        guard let encoded = provider.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            throw ManagementError.invalidURL
        }
        let resp: ModelsResponse = try await get("/api/onboard/catalog/models?model_provider=\(encoded)")
        return (resp.models, resp.live)
    }

    // MARK: - Sessions

    func listSessions() async throws -> [SessionInfo] {
        let resp: SessionListResponse = try await get("/api/sessions")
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
        if let query { params.append("query=\(query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query)") }
        if let category { params.append("category=\(category.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? category)") }
        if let agent { params.append("agent=\(agent.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? agent)") }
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

    // MARK: - Config (reload)

    func checkReloadStatus() async throws -> Bool {
        let resp: ReloadStatusResponse = try await get("/api/config/reload-status")
        return resp.pendingReload
    }

    func triggerReload() async throws -> AdminReloadResponse {
        try await post("/admin/reload")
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

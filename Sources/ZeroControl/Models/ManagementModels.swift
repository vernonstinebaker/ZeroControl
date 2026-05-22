import Foundation

// MARK: - Response Models

struct HealthResponse: Codable {
    let paired: Bool?
    let requirePairing: Bool?
    let runtime: RuntimeInfo?

    enum CodingKeys: String, CodingKey {
        case paired
        case requirePairing = "require_pairing"
        case runtime
    }
}

struct RuntimeInfo: Codable {
    let components: [String: ComponentStatus]?
}

struct ComponentStatus: Codable {
    let status: String?
    let lastOk: String?
    let lastError: String?
    let restartCount: Int?

    enum CodingKeys: String, CodingKey {
        case status, restartCount = "restart_count"
        case lastOk = "last_ok", lastError = "last_error"
    }
}

struct StatusResponse: Codable {
    let version: String?
    let workspace: String?
    let config: String?
    let provider: String?
    let model: String?
    let temperature: Double?
    let autonomy: String?
    let runtimeKind: String?

    enum CodingKeys: String, CodingKey {
        case version, workspace, config, model, temperature, autonomy
        case provider = "model_provider"
        case runtimeKind = "runtime"
    }
}

// MARK: - Autonomy Config

struct AutonomyConfig: Equatable {
    var level: String = "supervised"
    var maxActionsPerHour: Int = 20
    var blockHighRiskCommands: Bool = true
    var requireApprovalForMediumRisk: Bool = true
    var allowedCommands: [String] = []
}

// MARK: - Agent Config

struct PropValue: @unchecked Sendable, Equatable {
    let raw: Any
    let intValue: Int?
    let doubleValue: Double?
    let stringValue: String?
    let boolValue: Bool?

    init(_ value: Any) {
        raw = value
        intValue = value as? Int
        doubleValue = value as? Double
        stringValue = value as? String
        boolValue = value as? Bool
    }

    static func == (lhs: PropValue, rhs: PropValue) -> Bool {
        if let l = lhs.intValue, let r = rhs.intValue { return l == r }
        if let l = lhs.doubleValue, let r = rhs.doubleValue { return l == r }
        if let l = lhs.stringValue, let r = rhs.stringValue { return l == r }
        if let l = lhs.boolValue, let r = rhs.boolValue { return l == r }
        return false
    }
}

struct AgentConfig: Equatable {
    var primaryModel: String = ""
    var provider: String = ""
    var temperature: Double = 1.0
    var maxToolIterations: Int = 25
    var messageTimeoutSecs: Int = 300
    var compactContext: Bool = false
    var compactionThreshold: Int = 8000
}

struct ReloadStatusResponse: Decodable {
    let pendingReload: Bool

    enum CodingKeys: String, CodingKey {
        case pendingReload = "pending_reload"
    }
}

struct AdminReloadResponse: Decodable {
    let success: Bool
    let message: String
}

// MARK: - Cron Job Models

struct CronJob: Codable, Identifiable {
    let id: String
    let name: String?
    let expression: String
    let command: String
    let prompt: String?
    let jobType: String
    let model: String?
    let agentAlias: String
    let enabled: Bool
    let sessionTarget: String?
    let deleteAfterRun: Bool
    let delivery: DeliveryConfig?
    let allowedTools: [String]?
    let createdAt: String?
    let nextRun: String?
    let lastRun: String?
    let lastStatus: String?
    let lastOutput: String?

    enum CodingKeys: String, CodingKey {
        case id, name, expression, command, prompt, model, enabled, delivery
        case jobType = "job_type"
        case agentAlias = "agent_alias"
        case sessionTarget = "session_target"
        case deleteAfterRun = "delete_after_run"
        case allowedTools = "allowed_tools"
        case createdAt = "created_at"
        case nextRun = "next_run"
        case lastRun = "last_run"
        case lastStatus = "last_status"
        case lastOutput = "last_output"
    }
}

struct DeliveryConfig: Codable {
    let mode: String?
    let channel: String?
    let to: String?
    let threadId: String?
    let bestEffort: Bool?

    enum CodingKeys: String, CodingKey {
        case mode, channel, to
        case threadId = "thread_id"
        case bestEffort = "best_effort"
    }
}

struct CronRun: Codable, Identifiable {
    let id: Int64
    let jobId: String
    let startedAt: String
    let finishedAt: String
    let status: String
    let output: String?
    let durationMs: Int64?

    enum CodingKeys: String, CodingKey {
        case id, status, output
        case jobId = "job_id"
        case startedAt = "started_at"
        case finishedAt = "finished_at"
        case durationMs = "duration_ms"
    }
}

struct CronSettings: Codable {
    let enabled: Bool?
    let catchUpOnStartup: Bool?
    let maxRunHistory: Int?

    enum CodingKeys: String, CodingKey {
        case enabled
        case catchUpOnStartup = "catch_up_on_startup"
        case maxRunHistory = "max_run_history"
    }
}

struct CronListResponse: Codable {
    let jobs: [CronJob]
}

struct CronJobResponse: Codable {
    let status: String?
    let job: CronJob?
}

struct CronRunResponse: Codable {
    let status: String?
    let jobId: String?
    let success: Bool?
    let output: String?
    let durationMs: Int64?
    let startedAt: String?
    let finishedAt: String?

    enum CodingKeys: String, CodingKey {
        case status, success, output
        case jobId = "job_id"
        case durationMs = "duration_ms"
        case startedAt = "started_at"
        case finishedAt = "finished_at"
    }
}

struct CronRunsListResponse: Codable {
    let runs: [CronRun]
}

struct CronSettingsResponse: Codable {
    let status: String?
    let enabled: Bool?
    let catchUpOnStartup: Bool?
    let maxRunHistory: Int?

    enum CodingKeys: String, CodingKey {
        case status, enabled
        case catchUpOnStartup = "catch_up_on_startup"
        case maxRunHistory = "max_run_history"
    }
}

// MARK: - Skill Models

struct SkillBundle: Codable, Identifiable {
    let alias: String
    let directory: String
    let include: [String]?
    let exclude: [String]?
    var id: String {
        alias
    }
}

struct SkillBundlesResponse: Codable { let bundles: [SkillBundle] }

struct SkillSummary: Codable, Identifiable {
    let bundle: String
    let name: String
    let directory: String
    let frontmatter: SkillFrontmatter?
    var id: String {
        "\(bundle)/\(name)"
    }
}

struct SkillListResponse: Codable { let skills: [SkillSummary] }

struct SkillFrontmatter: Codable {
    let name: String
    let description: String
    let license: String?
    let author: String?
    let version: String?
    let category: String?
}

struct SkillDetail: Codable {
    let bundle: String
    let name: String
    let frontmatter: SkillFrontmatter?
    let body: String?
}

struct SkillPutBody: Codable {
    let frontmatter: SkillFrontmatter
    let body: String?
}

// MARK: - Cost Models

struct CostSummary: Codable {
    let sessionCostUsd: Double?
    let dailyCostUsd: Double?
    let monthlyCostUsd: Double?
    let totalTokens: UInt64?
    let requestCount: Int?
    let byModel: [String: ModelCostStats]?
    let byAgent: [String: AgentCostStats]?

    enum CodingKeys: String, CodingKey {
        case requestCount = "request_count"
        case totalTokens = "total_tokens"
        case sessionCostUsd = "session_cost_usd"
        case dailyCostUsd = "daily_cost_usd"
        case monthlyCostUsd = "monthly_cost_usd"
        case byModel = "by_model"
        case byAgent = "by_agent"
    }
}

struct ModelCostStats: Codable {
    let model: String?
    let costUsd: Double?
    let totalTokens: UInt64?
    let inputTokens: UInt64?
    let outputTokens: UInt64?
    let cachedInputTokens: UInt64?
    let requestCount: Int?

    enum CodingKeys: String, CodingKey {
        case model, costUsd = "cost_usd", totalTokens = "total_tokens"
        case inputTokens = "input_tokens", outputTokens = "output_tokens"
        case cachedInputTokens = "cached_input_tokens", requestCount = "request_count"
    }
}

struct AgentCostStats: Codable {
    let agentAlias: String?
    let costUsd: Double?
    let totalTokens: UInt64?
    let inputTokens: UInt64?
    let outputTokens: UInt64?
    let cachedInputTokens: UInt64?
    let requestCount: Int?

    enum CodingKeys: String, CodingKey {
        case agentAlias = "agent_alias", costUsd = "cost_usd"
        case totalTokens = "total_tokens", inputTokens = "input_tokens"
        case outputTokens = "output_tokens", cachedInputTokens = "cached_input_tokens"
        case requestCount = "request_count"
    }
}

struct CostWrapper: Codable { let cost: CostSummary? }

// MARK: - Doctor Models

struct DiagResult: Codable, Identifiable {
    let severity: String
    let category: String
    let message: String
    var id: String {
        "\(severity)/\(category)/\(message)"
    }
}

struct DiagSummary: Codable { let ok: Int
    let warnings: Int
    let errors: Int
}

struct DoctorReport: Codable {
    let results: [DiagResult]?
    let summary: DiagSummary?
}

// MARK: - Device Models

struct DeviceInfo: Codable, Identifiable {
    let id: String
    let name: String?
    let deviceType: String?
    let pairedAt: String?
    let lastSeen: String?
    let ipAddress: String?
    let capabilities: [String]?

    enum CodingKeys: String, CodingKey {
        case id, name, capabilities
        case deviceType = "device_type"
        case pairedAt = "paired_at"
        case lastSeen = "last_seen"
        case ipAddress = "ip_address"
    }
}

struct DeviceListResponse: Codable {
    let devices: [DeviceInfo]
    let count: Int?
}

struct DeviceDeleteResponse: Codable {
    let message: String?
    let deviceId: String?
    enum CodingKeys: String, CodingKey {
        case message
        case deviceId = "device_id"
    }
}

struct DeviceTokenRotateResponse: Codable {
    let deviceId: String?
    let pairingCode: String?
    let message: String?
    enum CodingKeys: String, CodingKey {
        case message
        case deviceId = "device_id"
        case pairingCode = "pairing_code"
    }
}

// MARK: - Personality Models

struct PersonalityIndex: Codable {
    let files: [PersonalityIndexEntry]
    let maxChars: Int?
    enum CodingKeys: String, CodingKey {
        case files
        case maxChars = "max_chars"
    }
}

struct PersonalityIndexEntry: Codable {
    let filename: String
    let exists: Bool
    let size: UInt64?
    let mtimeMs: Int64?
    enum CodingKeys: String, CodingKey {
        case filename, exists, size
        case mtimeMs = "mtime_ms"
    }
}

struct PersonalityFileResponse: Codable {
    let filename: String
    var content: String
    let exists: Bool
    let truncated: Bool?
    var mtimeMs: Int64?
    enum CodingKeys: String, CodingKey {
        case filename, content, exists, truncated
        case mtimeMs = "mtime_ms"
    }
}

struct PersonalityPutBody: Codable {
    let content: String
    let expectedMtimeMs: Int64?
    enum CodingKeys: String, CodingKey {
        case content
        case expectedMtimeMs = "expected_mtime_ms"
    }
}

struct PersonalityPutResponse: Codable {
    let bytesWritten: UInt64?
    let mtimeMs: Int64?
    enum CodingKeys: String, CodingKey {
        case bytesWritten = "bytes_written"
        case mtimeMs = "mtime_ms"
    }
}

// MARK: - Tool Catalog Models

struct ToolCatalogResponse: Codable {
    let tools: [ToolDefinition]
}

struct ToolDefinition: Codable, Identifiable {
    let name: String
    let description: String
    let parameters: ToolParameterSchema

    var id: String {
        name
    }
}

struct ToolParameterSchema: Codable {
    let type: String
    let properties: [String: ToolParameterProperty]?
    let required: [String]?
}

struct ToolParameterProperty: Codable {
    let type: String?
    let description: String?
    let defaultValue: LossyValue?
    let enumValues: [String]?

    enum CodingKeys: String, CodingKey {
        case type, description
        case defaultValue = "default"
        case enumValues = "enum"
    }
}

/// Wrapper that decodes any JSON value into a printable string representation.
struct LossyValue: Codable {
    let description: String

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(Bool.self) { description = v ? "true" : "false"
            return
        }
        if let v = try? c.decode(Int.self) { description = String(v)
            return
        }
        if let v = try? c.decode(Double.self) { description = String(v)
            return
        }
        if let v = try? c.decode(String.self) { description = "\"\(v)\""
            return
        }
        description = "nil"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }
}

// MARK: - Generic Empty Response

struct EmptySuccess: Codable {}

// MARK: - Log Models

struct LogsResponse: Decodable {
    let events: [[String: Any]]?
    let nextCursor: [String]?
    let atEnd: Bool?
    let daemonStartedAt: String?
    let attributionKeys: [String]?

    enum CodingKeys: String, CodingKey {
        case events, atEnd = "at_end", attributionKeys = "attribution_keys"
        case nextCursor = "next_cursor", daemonStartedAt = "daemon_started_at"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        atEnd = try c.decodeIfPresent(Bool.self, forKey: .atEnd)
        daemonStartedAt = try c.decodeIfPresent(String.self, forKey: .daemonStartedAt)
        attributionKeys = try c.decodeIfPresent([String].self, forKey: .attributionKeys)
        nextCursor = try c.decodeIfPresent([String].self, forKey: .nextCursor)
        if let raw = try c.decodeIfPresent([[String: AnyJSON]].self, forKey: .events) {
            events = raw.map { $0.mapValues { $0.value } }
        } else {
            events = nil
        }
    }
}

/// Flexible JSON value using JSONSerialization
private struct AnyJSON: Decodable {
    let value: Any
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let v = try? container.decode(String.self) { value = v }
        else if let v = try? container.decode(Int.self) { value = v }
        else if let v = try? container.decode(Double.self) { value = v }
        else if let v = try? container.decode(Bool.self) { value = v }
        else if let v = try? container.decode([String: AnyJSON].self) { value = v.mapValues { $0.value } }
        else if let v = try? container.decode([AnyJSON].self) { value = v.map(\.value) }
        else { value = NSNull() }
    }
}

// MARK: - Provider/Model Catalog Models

struct CatalogProvider: Codable, Identifiable {
    let name: String
    let displayName: String
    let local: Bool

    var id: String {
        name
    }

    enum CodingKeys: String, CodingKey {
        case name, local
        case displayName = "display_name"
    }
}

struct CatalogResponse: Codable {
    let modelProviders: [CatalogProvider]

    enum CodingKeys: String, CodingKey {
        case modelProviders = "model_providers"
    }
}

struct ModelsResponse: Codable {
    let modelProvider: String
    let models: [String]
    let live: Bool

    enum CodingKeys: String, CodingKey {
        case models, live
        case modelProvider = "model_provider"
    }
}

// MARK: - Session Models

struct SessionInfo: Codable, Identifiable {
    let sessionId: String
    let sessionKey: String?
    let createdAt: String?
    let lastActivity: String?
    let messageCount: Int?
    let agentAlias: String?
    let channelId: String?
    let name: String?

    var id: String {
        sessionId
    }

    enum CodingKeys: String, CodingKey {
        case name
        case sessionId = "session_id"
        case sessionKey = "session_key"
        case createdAt = "created_at"
        case lastActivity = "last_activity"
        case messageCount = "message_count"
        case agentAlias = "agent_alias"
        case channelId = "channel_id"
    }
}

struct SessionListResponse: Codable {
    let sessions: [SessionInfo]
}

struct SessionMessagesResponse: Codable {
    let sessionId: String?
    let messages: [SessionMessage]?
    let sessionPersistence: Bool?

    enum CodingKeys: String, CodingKey {
        case messages
        case sessionId = "session_id"
        case sessionPersistence = "session_persistence"
    }
}

struct SessionMessage: Codable, Identifiable {
    let id: String?
    let role: String?
    let content: String?
    let timestamp: String?

    var safeId: String {
        id ?? UUID().uuidString
    }
}

struct SessionDeleteResponse: Codable {
    let status: String?
    let deleted: Bool?
}

struct SessionAbortResponse: Codable {
    let status: String?
}

// MARK: - Memory Models

struct MemoryEntry: Codable, Identifiable {
    let id: String
    let key: String
    let content: String
    let category: String?
    let timestamp: String?
    let sessionId: String?
    let score: Double?
    let namespace: String?
    let importance: Double?

    enum CodingKeys: String, CodingKey {
        case id, key, content, category, timestamp, score, namespace, importance
        case sessionId = "session_id"
    }
}

struct MemoryListResponse: Codable {
    let entries: [MemoryEntry]
}

struct MemoryStoreBody: Codable {
    let key: String
    let content: String
    let category: String?
    let agent: String?
}

struct MemoryDeleteResponse: Codable {
    let status: String?
    let deleted: Int?
}

// MARK: - Channel Models

struct ChannelInfo: Codable, Identifiable {
    let name: String
    let type: String
    let alias: String?
    let owningAgent: String?
    let enabled: Bool?
    let status: String?
    let health: String?
    let messageCount: Int?

    var id: String {
        name
    }

    enum CodingKeys: String, CodingKey {
        case name, type, alias, enabled, status, health
        case owningAgent = "owning_agent"
        case messageCount = "message_count"
    }
}

struct ChannelListResponse: Codable {
    let channels: [ChannelInfo]
}

// MARK: - Cron Job Request Bodies

struct CronJobCreateBody: Codable {
    let agent: String
    let name: String?
    let schedule: String
    let command: String?
    let jobType: String?
    let prompt: String?
    let delivery: DeliveryConfig?
    let sessionTarget: String?
    let model: String?
    let allowedTools: [String]?
    let deleteAfterRun: Bool?

    enum CodingKeys: String, CodingKey {
        case agent, name, schedule, command, prompt, model, delivery
        case jobType = "job_type"
        case sessionTarget = "session_target"
        case allowedTools = "allowed_tools"
        case deleteAfterRun = "delete_after_run"
    }
}

struct CronJobPatchBody: Codable {
    let agent: String
    let name: String?
    let schedule: String?
    let command: String?
    let prompt: String?
}

struct DriftEntry: Decodable {
    let path: String
    let drifted: Bool
}

struct ListResponse: Decodable {
    let entries: [ListEntry]
    let drifted: [DriftEntry]?
}

struct ListEntry: Decodable {
    let path: String
    let category: String?
    let kind: String?
    let populated: Bool?
    let isSecret: Bool?
    let isEnvOverridden: Bool?
    let enumVariants: [String]?

    enum CodingKeys: String, CodingKey {
        case path, category, kind, populated
        case isSecret = "is_secret"
        case isEnvOverridden = "is_env_overridden"
        case enumVariants = "enum_variants"
    }
}

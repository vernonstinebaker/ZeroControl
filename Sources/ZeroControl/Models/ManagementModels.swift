import Foundation

// MARK: - Response Models

struct HealthResponse: Codable {
    let paired: Bool?
    let requirePairing: Bool?
    let runtime: RuntimeInfo?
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
    let autonomy: String?
    let runtimeKind: String?

    enum CodingKeys: String, CodingKey {
        case version, workspace, config, provider, model, autonomy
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
        self.raw = value
        self.intValue = value as? Int
        self.doubleValue = value as? Double
        self.stringValue = value as? String
        self.boolValue = value as? Bool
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

// MARK: - Provider/Model Catalog Models

struct CatalogProvider: Codable, Identifiable {
    let name: String
    let displayName: String
    let local: Bool

    var id: String { name }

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

    var id: String { sessionId }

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

    var safeId: String { id ?? UUID().uuidString }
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

    var id: String { name }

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

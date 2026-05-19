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

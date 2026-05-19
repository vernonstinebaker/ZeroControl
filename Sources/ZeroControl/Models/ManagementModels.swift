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

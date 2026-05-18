import Foundation

// MARK: - JSON-RPC 2.0 Envelope

struct JSONRPCRequest<P: Codable & Sendable>: Codable, Sendable {
    let jsonrpc = "2.0"
    let id: RequestID
    let method: String
    let params: P?

    enum CodingKeys: String, CodingKey {
        case jsonrpc, id, method, params
    }
}

struct JSONRPCNotification<P: Codable & Sendable>: Codable, Sendable {
    let jsonrpc = "2.0"
    let method: String
    let params: P?

    enum CodingKeys: String, CodingKey {
        case jsonrpc, method, params
    }
}

struct JSONRPCResponse<R: Codable & Sendable>: Codable, Sendable {
    let jsonrpc = "2.0"
    let id: RequestID
    let result: R?

    enum CodingKeys: String, CodingKey {
        case jsonrpc, id, result
    }
}

struct JSONRPCError: Codable, Sendable, Error, LocalizedError {
    let jsonrpc = "2.0"
    let id: RequestID?
    let error: ErrorDetail

    struct ErrorDetail: Codable, Sendable {
        let code: Int
        let message: String
        let data: String?
    }

    var errorDescription: String? { error.message }
    var failureReason: String? { error.data }

    enum CodingKeys: String, CodingKey {
        case jsonrpc, id, error
    }
}

enum RequestID: Codable, Sendable, Equatable, Hashable {
    case int(Int)
    case string(String)

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .int(let v): try container.encode(v)
        case .string(let v): try container.encode(v)
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intVal = try? container.decode(Int.self) {
            self = .int(intVal)
        } else {
            self = .string(try container.decode(String.self))
        }
    }
}

// MARK: - ACP Protocol Messages

struct InitializeResult: Codable, Sendable {
    let protocolVersion: Int
    let agentCapabilities: AgentCapabilities
    let agentInfo: AgentInfo
    let authMethods: [String]
    let meta: ZeroClawMeta?

    enum CodingKeys: String, CodingKey {
        case protocolVersion, agentCapabilities, agentInfo, authMethods
        case meta = "_meta"
    }
}

struct AgentCapabilities: Codable, Sendable {
    let loadSession: Bool?
    let promptCapabilities: PromptCapabilities?
    let mcpCapabilities: MCPCapabilities?
    let sessionCapabilities: SessionCapabilities?
}

struct PromptCapabilities: Codable, Sendable {
    let image: Bool?
    let audio: Bool?
    let embeddedContext: Bool?
}

struct MCPCapabilities: Codable, Sendable {
    let http: Bool?
    let sse: Bool?
}

struct SessionCapabilities: Codable, Sendable {}

struct AgentInfo: Codable, Sendable {
    let name: String
    let title: String
    let version: String
}

struct ZeroClawMeta: Codable, Sendable {
    let zeroclaw: ZeroClawMetaInfo
}

struct ZeroClawMetaInfo: Codable, Sendable {
    let defaultModel: String?
    let maxSessions: Int?
    let sessionTimeoutSecs: Int?
}

struct SessionNewParams: Codable, Sendable {
    let cwd: String?
}

struct SessionNewResult: Codable, Sendable {
    let sessionId: String
    let workspaceDir: String?
}

struct SessionPromptParams: Codable, Sendable {
    let sessionId: String
    let prompt: String
}

struct SessionPromptResult: Codable, Sendable {
    let sessionId: String
    let stopReason: String
    let content: String?
}

struct SessionStopParams: Codable, Sendable {
    let sessionId: String
}

struct SessionStopResult: Codable, Sendable {
    let stopped: Bool
}

struct SessionCancelParams: Codable, Sendable {
    let sessionId: String
}

// MARK: - Session Update Notification

struct SessionUpdateNotification: Codable, Sendable {
    let method = "session/update"
    let params: SessionUpdateParams

    enum CodingKeys: String, CodingKey {
        case method, params
    }
}

struct SessionUpdateParams: Codable, Sendable {
    let sessionId: String
    let update: SessionUpdate

    enum CodingKeys: String, CodingKey {
        case sessionId, update
    }
}

struct SessionUpdate: Codable, Sendable {
    let sessionUpdate: String
    let toolCallId: String?
    let title: String?
    let kind: String?
    let status: String?
    let rawInput: AnyCodable?
    let rawOutput: String?
    let content: [ContentPart]?
}

struct ContentPart: Codable, Sendable {
    let type: String
    let text: String?
    let content: ContentPart?
}

// MARK: - Permission Request

struct PermissionRequest: Codable, Sendable {
    let method = "session/request_permission"
    let id: String
    let params: PermissionParams

    enum CodingKeys: String, CodingKey {
        case method, id, params
    }
}

struct PermissionParams: Codable, Sendable {
    let sessionId: String
    let options: [PermissionOption]
    let toolCall: SessionUpdate
}

struct PermissionOption: Codable, Sendable {
    let optionId: String
    let name: String
    let kind: String
}

struct PermissionResponse: Codable, Sendable {
    let outcome: PermissionOutcome
}

struct PermissionOutcome: Codable, Sendable {
    let outcome: String
    let optionId: String?
}

// MARK: - Helpers

struct AnyCodable: Codable, Sendable {
    let value: Any

    init(_ value: Any) { self.value = value }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let v = try? container.decode(Bool.self) { value = v }
        else if let v = try? container.decode(Int.self) { value = v }
        else if let v = try? container.decode(Double.self) { value = v }
        else if let v = try? container.decode(String.self) { value = v }
        else if let v = try? container.decode([String: AnyCodable].self) { value = v.mapValues { $0.value } }
        else if let v = try? container.decode([AnyCodable].self) { value = v.map { $0.value } }
        else { value = "" }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let v = value as? Bool { try container.encode(v) }
        else if let v = value as? Int { try container.encode(v) }
        else if let v = value as? Double { try container.encode(v) }
        else if let v = value as? String { try container.encode(v) }
        else { try container.encode(String(describing: value)) }
    }
}

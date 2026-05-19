import Foundation

// MARK: - JSON-RPC 2.0 Envelope

struct JSONRPCRequest<P: Codable & Sendable>: Codable {
    let jsonrpc = "2.0"
    let id: RequestID
    let method: String
    let params: P?

    enum CodingKeys: String, CodingKey {
        case jsonrpc, id, method, params
    }
}

struct JSONRPCNotification<P: Codable & Sendable>: Codable {
    let jsonrpc = "2.0"
    let method: String
    let params: P?

    enum CodingKeys: String, CodingKey {
        case jsonrpc, method, params
    }
}

struct JSONRPCResponse<R: Codable & Sendable>: Codable {
    let jsonrpc = "2.0"
    let id: RequestID
    let result: R?

    enum CodingKeys: String, CodingKey {
        case jsonrpc, id, result
    }
}

struct JSONRPCError: Codable, Error, LocalizedError {
    let jsonrpc = "2.0"
    let id: RequestID?
    let error: ErrorDetail

    struct ErrorDetail: Codable {
        let code: Int
        let message: String
        let data: String?
    }

    var errorDescription: String? {
        error.message
    }

    var failureReason: String? {
        error.data
    }

    enum CodingKeys: String, CodingKey {
        case jsonrpc, id, error
    }
}

enum RequestID: Codable, Equatable, Hashable {
    case int(Int)
    case string(String)

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .int(v): try container.encode(v)
        case let .string(v): try container.encode(v)
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intVal = try? container.decode(Int.self) {
            self = .int(intVal)
        } else {
            self = try .string(container.decode(String.self))
        }
    }
}

// MARK: - ACP Protocol Messages

struct InitializeResult: Codable {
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

struct AgentCapabilities: Codable {
    let loadSession: Bool?
    let promptCapabilities: PromptCapabilities?
    let mcpCapabilities: MCPCapabilities?
    let sessionCapabilities: SessionCapabilities?
}

struct PromptCapabilities: Codable {
    let image: Bool?
    let audio: Bool?
    let embeddedContext: Bool?
}

struct MCPCapabilities: Codable {
    let http: Bool?
    let sse: Bool?
}

struct SessionCapabilities: Codable {}

struct AgentInfo: Codable {
    let name: String
    let title: String
    let version: String
}

struct ZeroClawMeta: Codable {
    let zeroclaw: ZeroClawMetaInfo
}

struct ZeroClawMetaInfo: Codable {
    let defaultModel: String?
    let maxSessions: Int?
    let sessionTimeoutSecs: Int?
}

struct SessionNewParams: Codable {
    let cwd: String?
    let agentAlias: String?

    init(cwd: String?, agentAlias: String? = "default") {
        self.cwd = cwd
        self.agentAlias = agentAlias
    }
}

struct SessionNewResult: Codable {
    let sessionId: String
    let workspaceDir: String?

    enum CodingKeys: String, CodingKey {
        case sessionId
        case workspaceDir = "workspace_dir"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let sid = try? container.decodeIfPresent(String.self, forKey: .sessionId), !sid.isEmpty {
            sessionId = sid
        } else {
            let altContainer = try decoder.container(keyedBy: AltKeys.self)
            sessionId = (try? altContainer.decode(String.self, forKey: .sessionId)) ?? ""
        }
        workspaceDir = try container.decodeIfPresent(String.self, forKey: .workspaceDir)
    }

    private enum AltKeys: String, CodingKey {
        case sessionId = "session_id"
    }
}

struct SessionPromptParams: Codable {
    let sessionId: String
    let prompt: String
}

struct SessionPromptResult: Codable {
    let sessionId: String
    let stopReason: String
    let content: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = try container.decode(String.self, forKey: .sessionId)
        stopReason = try container.decode(String.self, forKey: .stopReason)
        if let str = try? container.decode(String.self, forKey: .content) {
            content = str
        } else if let arr = try? container.decode([ContentBlock].self, forKey: .content) {
            content = arr.map { b in
                if b.type == "text", let t = b.text { return t }
                if b.type == "content", let c = b.content { return c }
                return ""
            }.joined()
        } else {
            content = nil
        }
    }

    private struct ContentBlock: Codable {
        let type: String?
        let text: String?
        let content: String?
    }

    private enum CodingKeys: String, CodingKey {
        case sessionId, stopReason, content
    }
}

struct SessionStopParams: Codable {
    let sessionId: String
}

struct SessionStopResult: Codable {
    let stopped: Bool
}

struct SessionCancelParams: Codable {
    let sessionId: String
}

// MARK: - Session Update Notification

struct SessionUpdateNotification: Codable {
    let method = "session/update"
    let params: SessionUpdateParams

    enum CodingKeys: String, CodingKey {
        case method, params
    }
}

struct SessionUpdateParams: Codable {
    let sessionId: String
    let update: SessionUpdate

    enum CodingKeys: String, CodingKey {
        case sessionId, update
    }
}

struct SessionUpdate: Codable {
    let sessionUpdate: String
    let toolCallId: String?
    let title: String?
    let kind: String?
    let status: String?
    let rawInput: AnyCodable?
    let rawOutput: String?
    let content: [ContentPart]?
}

final class ContentPart: Codable, @unchecked Sendable {
    let type: String
    let text: String?
    let content: ContentPart?

    init(type: String, text: String?, content: ContentPart? = nil) {
        self.type = type
        self.text = text
        self.content = content
    }

    private enum CodingKeys: String, CodingKey {
        case type, text, content
    }
}

// MARK: - Permission Request

struct PermissionRequest: Codable {
    let method = "session/request_permission"
    let id: String
    let params: PermissionParams

    enum CodingKeys: String, CodingKey {
        case method, id, params
    }
}

struct PermissionParams: Codable {
    let sessionId: String
    let options: [PermissionOption]
    let toolCall: SessionUpdate
}

struct PermissionOption: Codable {
    let optionId: String
    let name: String
    let kind: String
}

struct PermissionResponse: Codable {
    let outcome: PermissionOutcome
}

struct PermissionOutcome: Codable {
    let outcome: String
    let optionId: String?
}

// MARK: - Helpers

struct AnyCodable: Codable, @unchecked Sendable {
    let value: Any

    init(_ value: Any) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let v = try? container.decode(Bool.self) {
            value = v
        } else if let v = try? container.decode(Int.self) {
            value = v
        } else if let v = try? container.decode(Double.self) {
            value = v
        } else if let v = try? container.decode(String.self) {
            value = v
        } else if let v = try? container.decode([String: AnyCodable].self) {
            value = v.mapValues { $0.value }
        } else if let v = try? container.decode([AnyCodable].self) {
            value = v.map(\.value)
        } else {
            value = ""
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let v = value as? Bool {
            try container.encode(v)
        } else if let v = value as? Int {
            try container.encode(v)
        } else if let v = value as? Double {
            try container.encode(v)
        } else if let v = value as? String {
            try container.encode(v)
        } else {
            try container.encode(String(describing: value))
        }
    }
}

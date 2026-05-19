import Foundation

actor MCPClient {
    private let config: MCPServerConfig
    private var tools: [MCPToolDefinition] = []
    private var initialized = false
    private var nextId = 1

    var toolList: [MCPToolDefinition] {
        tools
    }

    var isInitialized: Bool {
        initialized
    }

    init(config: MCPServerConfig) {
        self.config = config
    }

    func ensureInitialized() async throws {
        guard !initialized else { return }
        _ = try await sendRequest(
            method: "initialize",
            params: ["protocolVersion": "2024-11-05"] as [String: String]
        )
        initialized = true

        let toolsResponse = try await sendRequest(
            method: "tools/list",
            params: String?.none
        )
        if
            let data = try? JSONSerialization.data(withJSONObject: toolsResponse),
            let list = try? JSONDecoder().decode(MCPToolListResult.self, from: data)
        {
            tools = list.tools
        }
    }

    func callTool(name: String, arguments: [String: String]) async throws -> MCPToolCallResult {
        let params: [String: Any] = ["name": name, "arguments": arguments]
        let response = try await sendRawRequest(method: "tools/call", bodyParams: params)
        if
            let data = try? JSONSerialization.data(withJSONObject: response),
            let result = try? JSONDecoder().decode(MCPToolCallResult.self, from: data)
        {
            return result
        }
        throw MCPClientError.toolCallFailed("Invalid response")
    }

    // MARK: - Private

    private func sendRequest(method: String, params: (some Encodable)?) async throws -> [String: Any] {
        try await sendRawRequest(method: method, bodyParams: params.map {
            try JSONSerialization.jsonObject(with: JSONEncoder().encode($0))
        })
    }

    private func sendRawRequest(method: String, bodyParams: Any?) async throws -> [String: Any] {
        let id = nextId
        nextId += 1

        var body: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "method": method
        ]
        if let bodyParams {
            body["params"] = bodyParams
        }

        let data = try JSONSerialization.data(withJSONObject: body)

        switch config.transport {
        case .http:
            guard let url = URL(string: config.url) else {
                throw MCPClientError.invalidURL
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = data
            let (responseData, _) = try await URLSession.shared.data(for: request)
            guard
                let json = try JSONSerialization.jsonObject(with: responseData) as? [String: Any] else { throw MCPClientError.invalidResponse }
            if
                let error = json["error"] as? [String: Any],
                let msg = error["message"] as? String
            {
                throw MCPClientError.serverError(msg)
            }
            if let result = json["result"] as? [String: Any] {
                return result
            }
            return json

        case .stdio:
            #if os(macOS)
                let process = Process()
                process.executableURL = URL(fileURLWithPath: config.command)
                process.arguments = config.args
                for (key, value) in config.environment {
                    process.environment?[key] = value
                }
                let inputPipe = Pipe()
                let outputPipe = Pipe()
                process.standardInput = inputPipe
                process.standardOutput = outputPipe
                try process.run()
                let requestData = data
                if let requestStr = String(data: requestData, encoding: .utf8) {
                    inputPipe.fileHandleForWriting.write((requestStr + "\n").data(using: .utf8)!)
                    inputPipe.fileHandleForWriting.closeFile()
                }
                let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                guard
                    let json = try JSONSerialization.jsonObject(with: outputData) as? [String: Any] else { throw MCPClientError.invalidResponse }
                if let result = json["result"] as? [String: Any] {
                    return result
                }
                return json
            #else
                throw MCPClientError.stdioUnavailable
            #endif
        }
    }
}

enum MCPClientError: Error, LocalizedError {
    case invalidURL
    case invalidResponse
    case serverError(String)
    case toolCallFailed(String)
    case stdioUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid MCP server URL"
        case .invalidResponse: "Invalid MCP response"
        case let .serverError(msg): "MCP error: \(msg)"
        case let .toolCallFailed(msg): "Tool call failed: \(msg)"
        case .stdioUnavailable: "Stdio transport is macOS-only"
        }
    }
}

private struct MCPToolListResult: Codable {
    let tools: [MCPToolDefinition]
}

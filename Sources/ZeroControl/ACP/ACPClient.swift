import Foundation

@MainActor
final class ACPClient: ACPClientProtocol {
    private var task: URLSessionWebSocketTask?
    private var urlSession: URLSession?
    private var config: ACPConnectionConfig?
    private var nextId = 1
    private var connected = false
    private var activeOnUpdate: ((SessionUpdate) -> Void)?
    private var responseContinuations: [String: CheckedContinuation<Data, Error>] = [:]
    private var reconnectAttempt = 0
    private(set) var isReconnecting = false

    var onDisconnect: (@MainActor () async -> Void)?

    func pair(baseURL: String, code: String) async throws -> String {
        let cleanedURL = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        let pairURLString = "\(cleanedURL)/pair"
        print("[ZeroControl] Pairing to: \(pairURLString) with code: \(code)")
        guard let pairURL = URL(string: pairURLString) else {
            throw ACPClientError.serverError("Invalid server URL: \(pairURLString)")
        }
        var request = URLRequest(url: pairURL)
        request.httpMethod = "POST"
        request.setValue(code, forHTTPHeaderField: "X-Pairing-Code")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            print("[ZeroControl] Pairing network error: \(error)")
            throw ACPClientError.serverError("Pairing network error: \(error.localizedDescription)")
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            print("[ZeroControl] Pairing: no HTTP response")
            throw ACPClientError.serverError("Pairing: no HTTP response")
        }

        let body = String(data: data, encoding: .utf8) ?? "<empty>"
        print("[ZeroControl] Pairing response: HTTP \(httpResponse.statusCode), body: \(body)")

        if httpResponse.statusCode == 200 {
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw ACPClientError.serverError("Pairing: bad JSON: \(body)")
            }
            guard let token = json["token"] as? String else {
                throw ACPClientError.serverError("Pairing: no token in: \(body)")
            }
            print("[ZeroControl] Pairing success, token: \(token.prefix(16))...")
            return token
        }

        let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String ?? body
        throw ACPClientError.serverError("\(msg)")
    }

    func connect(to config: ACPConnectionConfig) async throws {
        self.config = config
        guard let wsURL = config.websocketURL else {
            throw ACPClientError.invalidURL
        }
        let session = URLSession(configuration: .default)
        urlSession = session
        let wsTask = session.webSocketTask(with: wsURL)
        task = wsTask
        wsTask.resume()
        connected = true
        reconnectAttempt = 0
        isReconnecting = false
        Task { await listenForMessages(wsTask) }
    }

    func initialize() async throws -> InitializeResult {
        try await sendRequest(method: "initialize", params: String?.none)
    }

    func createSession(cwd: String?, agentAlias: String? = "default") async throws -> SessionNewResult {
        try await sendRequest(method: "session/new", params: SessionNewParams(cwd: cwd))
    }

    func sendPrompt(
        sessionId: String,
        prompt: String,
        onUpdate: @escaping (SessionUpdate) -> Void
    ) async throws -> SessionPromptResult {
        activeOnUpdate = onUpdate
        nextId += 1
        let requestId = nextId
        let request = JSONRPCRequest(
            id: .int(requestId),
            method: "session/prompt",
            params: SessionPromptParams(sessionId: sessionId, prompt: prompt)
        )
        let data = try JSONEncoder().encode(request)
        try await task?.send(.data(data))

        let responseData = try await receiveResponse()
        activeOnUpdate = nil
        guard
            let dict = try JSONSerialization.jsonObject(with: responseData) as? [String: Any],
            let result = dict["result"] else
        {
            throw ACPClientError.serverError("Invalid session/prompt response")
        }
        let resultData = try JSONSerialization.data(withJSONObject: result)
        return try JSONDecoder().decode(SessionPromptResult.self, from: resultData)
    }

    func cancelPrompt(sessionId: String) async {
        let notification = JSONRPCNotification(
            method: "session/cancel",
            params: SessionCancelParams(sessionId: sessionId)
        )
        if let data = try? JSONEncoder().encode(notification) {
            try? await task?.send(.data(data))
        }
    }

    func stopSession(sessionId: String) async {
        _ = try? await sendRequest(
            method: "session/stop",
            params: SessionStopParams(sessionId: sessionId)
        ) as SessionStopResult?
    }

    func respondToPermission(id: String, outcome: PermissionOutcome) async {
        let response: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "result": ["outcome": [
                "outcome": outcome.outcome,
                "optionId": outcome.optionId as Any
            ] as [String: Any]]
        ]
        if let data = try? JSONSerialization.data(withJSONObject: response) {
            try? await task?.send(.data(data))
        }
    }

    func disconnect() async {
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        connected = false
        activeOnUpdate = nil
    }

    // MARK: - Private

    private func sendRequest<R: Codable & Sendable>(
        method: String,
        params: (some Codable & Sendable)?
    ) async throws -> R {
        let id = nextId
        nextId += 1
        let request = JSONRPCRequest(id: .int(id), method: method, params: params)
        let data = try JSONEncoder().encode(request)
        try await task?.send(.data(data))

        let responseData = try await receiveResponse()
        guard
            let dict = try JSONSerialization.jsonObject(with: responseData) as? [String: Any],
            let result = dict["result"] else
        {
            throw ACPClientError.serverError("Invalid JSON-RPC response")
        }
        let resultData = try JSONSerialization.data(withJSONObject: result)
        return try JSONDecoder().decode(R.self, from: resultData)
    }

    private func receiveResponse() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let key = "resp-\(nextId)"
            responseContinuations[key] = continuation
        }
    }

    private func listenForMessages(_ task: URLSessionWebSocketTask) {
        Task {
            do {
                while connected {
                    let message = try await task.receive()
                    switch message {
                    case let .data(data):
                        handleMessage(data)
                    case let .string(text):
                        if let data = text.data(using: .utf8) {
                            handleMessage(data)
                        }
                    @unknown default:
                        break
                    }
                }
            } catch {
                connected = false
                isReconnecting = true
                await onDisconnect?()
                try? await Task.sleep(nanoseconds: backoffDelay())
                reconnectAttempt += 1
                if let config {
                    try? await connect(to: config)
                }
            }
        }
    }

    private func backoffDelay() -> UInt64 {
        let base: UInt64 = 1_000_000_000
        let max: UInt64 = 30_000_000_000
        let delay = min(base << min(reconnectAttempt, 5), max)
        return delay
    }

    private func handleMessage(_ data: Data) {
        guard let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }

        if let method = dict["method"] as? String, method == "session/update" {
            if
                let params = dict["params"] as? [String: Any],
                let update = params["update"] as? [String: Any],
                let updateData = try? JSONSerialization.data(withJSONObject: update),
                let updateObj = try? JSONDecoder().decode(SessionUpdate.self, from: updateData)
            {
                activeOnUpdate?(updateObj)
            }
        } else if let result = dict["result"] {
            for (key, cont) in responseContinuations where key.hasPrefix("resp-") {
                cont.resume(returning: data)
                responseContinuations.removeValue(forKey: key)
                break
            }
        } else if
            let error = dict["error"] as? [String: Any],
            let msg = error["message"] as? String
        {
            for (key, cont) in responseContinuations where key.hasPrefix("resp-") {
                cont.resume(throwing: ACPClientError.serverError(msg))
                responseContinuations.removeValue(forKey: key)
                break
            }
        }
    }
}

enum ACPClientError: Error, LocalizedError {
    case invalidURL
    case notConnected
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid ACP server URL"
        case .notConnected: "Not connected to ACP server"
        case let .serverError(msg): "Server error: \(msg)"
        }
    }
}

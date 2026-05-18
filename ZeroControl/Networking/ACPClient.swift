import Foundation

actor ACPClient: ACPClientProtocol {
    private var task: URLSessionWebSocketTask?
    private var urlSession: URLSession?
    private var config: ACPConnectionConfig?
    private var nextId = 1
    private var connected = false
    private var responseContinuations: [String: CheckedContinuation<Data, Error>] = [:]
    private var messageStream: AsyncThrowingStream<Data, Error>?
    private var messageContinuation: AsyncThrowingStream<Data, Error>.Continuation?

    nonisolated var isConnected: Bool {
        get async { await connected }
    }

    func connect(to config: ACPConnectionConfig) async throws {
        self.config = config
        guard let wsURL = config.websocketURL else {
            throw ACPClientError.invalidURL
        }
        let session = URLSession(configuration: .default)
        self.urlSession = session
        let wsTask = session.webSocketTask(with: wsURL)
        self.task = wsTask
        wsTask.resume()
        connected = true
        Task { await listenForMessages(wsTask) }
    }

    func initialize() async throws -> InitializeResult {
        return try await sendRequest(method: "initialize", params: Optional<String>.none)
    }

    func createSession(cwd: String?) async throws -> SessionNewResult {
        return try await sendRequest(method: "session/new", params: SessionNewParams(cwd: cwd))
    }

    func sendPrompt(sessionId: String, prompt: String) -> AsyncThrowingStream<SessionUpdate, Error> {
        AsyncThrowingStream { continuation in
            Task {
                let streamId = "prompt-\(nextId)"
                nextId += 1

                let (stream, msgCont) = makeMessageStream()
                messageContinuation = msgCont

                do {
                    let request = JSONRPCRequest(
                        id: .int(nextId),
                        method: "session/prompt",
                        params: SessionPromptParams(sessionId: sessionId, prompt: prompt)
                    )
                    let data = try JSONEncoder().encode(request)
                    try await task?.send(.data(data))

                    nextId += 1
                    responseContinuations[streamId] = continuation as? CheckedContinuation<Data, Error>
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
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

    nonisolated func disconnect() {
        Task { await _disconnect() }
    }

    private func _disconnect() {
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        connected = false
        messageContinuation?.finish()
        messageContinuation = nil
    }

    // MARK: - Private

    private func sendRequest<P: Codable & Sendable, R: Codable & Sendable>(
        method: String,
        params: P?
    ) async throws -> R {
        let id = nextId
        nextId += 1
        let request = JSONRPCRequest(id: .int(id), method: method, params: params)
        let data = try JSONEncoder().encode(request)
        try await task?.send(.data(data))

        let responseData = try await receiveResponse()
        return try JSONDecoder().decode(R.self, from: responseData)
    }

    private func receiveResponse() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let key = "resp-\(nextId)"
            responseContinuations[key] = continuation
        }
    }

    private func makeMessageStream() -> (
        AsyncThrowingStream<Data, Error>,
        AsyncThrowingStream<Data, Error>.Continuation
    ) {
        AsyncThrowingStream.makeStream()
    }

    private func listenForMessages(_ task: URLSessionWebSocketTask) {
        Task {
            do {
                while connected {
                    let message = try await task.receive()
                    switch message {
                    case .data(let data):
                        handleMessage(data)
                    case .string(let text):
                        if let data = text.data(using: .utf8) {
                            handleMessage(data)
                        }
                    @unknown default:
                        break
                    }
                }
            } catch {
                connected = false
            }
        }
    }

    private func handleMessage(_ data: Data) {
        guard let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }

        if let method = dict["method"] as? String, method == "session/update" {
            if let params = dict["params"] as? [String: Any],
               let update = params["update"] as? [String: Any],
               let updateData = try? JSONSerialization.data(withJSONObject: update) {
                if let cont = messageContinuation {
                    cont.yield(updateData)
                }
            }
        } else if let result = dict["result"] {
            for (key, cont) in responseContinuations {
                if key.hasPrefix("resp-") {
                    cont.resume(returning: data)
                    responseContinuations.removeValue(forKey: key)
                    break
                }
            }
        } else if let error = dict["error"] as? [String: Any],
                  let msg = error["message"] as? String {
            for (key, cont) in responseContinuations {
                if key.hasPrefix("resp-") {
                    cont.resume(throwing: ACPClientError.serverError(msg))
                    responseContinuations.removeValue(forKey: key)
                    break
                }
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
        case .serverError(let msg): "Server error: \(msg)"
        }
    }
}

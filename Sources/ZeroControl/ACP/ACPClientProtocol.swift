import Foundation

@MainActor
protocol ACPClientProtocol: AnyObject {
    func pair(baseURL: String, code: String) async throws -> String
    func connect(to config: ACPConnectionConfig) async throws
    func initialize() async throws -> InitializeResult
    func createSession(cwd: String?, agentAlias: String?) async throws -> SessionNewResult
    func sendPrompt(
        sessionId: String,
        prompt: String,
        onUpdate: @escaping (SessionUpdate) -> Void
    ) async throws -> SessionPromptResult
    func cancelPrompt(sessionId: String) async
    func stopSession(sessionId: String) async
    func respondToPermission(id: String, outcome: PermissionOutcome) async
    func disconnect() async
    var isReconnecting: Bool { get }
}

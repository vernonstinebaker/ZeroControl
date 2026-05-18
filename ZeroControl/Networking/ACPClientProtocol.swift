import Foundation

protocol ACPClientProtocol: Sendable {
    var isConnected: Bool { get async }
    func connect(to config: ACPConnectionConfig) async throws
    func initialize() async throws -> InitializeResult
    func createSession(cwd: String?) async throws -> SessionNewResult
    func sendPrompt(sessionId: String, prompt: String) -> AsyncThrowingStream<SessionUpdate, Error>
    func cancelPrompt(sessionId: String) async
    func stopSession(sessionId: String) async
    func respondToPermission(id: String, outcome: PermissionOutcome) async
    func disconnect()
}

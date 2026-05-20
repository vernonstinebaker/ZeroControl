import Foundation
@testable import ZeroControlMac

@MainActor
final class MockACPClient: ACPClientProtocol {
    var pairResult: Result<String, Error> = .success("mock-token")
    var connectResult: Result<Void, Error> = .success(())
    var initializeResult: Result<InitializeResult, Error> = .success(
        try! JSONDecoder().decode(InitializeResult.self, from: """
        {"protocolVersion":1,"agentCapabilities":{},"agentInfo":{"name":"mock","title":"Mock Agent","version":"0.1"},"authMethods":["token"]}
        """.data(using: .utf8)!)
    )
    var createSessionResult: Result<SessionNewResult, Error> = .success(
        try! JSONDecoder().decode(SessionNewResult.self, from: """
        {"sessionId":"mock-session-1"}
        """.data(using: .utf8)!)
    )
    var sendPromptResult: Result<SessionPromptResult, Error> = .success(
        try! JSONDecoder().decode(SessionPromptResult.self, from: """
        {"sessionId":"mock-session-1","stopReason":"endTurn","content":"Hello!"}
        """.data(using: .utf8)!)
    )
    var cancelCalled = false
    var stopCalled = false
    var disconnectCalled = false
    var isReconnecting: Bool = false
    var onUpdate: ((SessionUpdate) -> Void)?

    func pair(baseURL: String, code: String) async throws -> String {
        try pairResult.get()
    }

    func connect(to config: ACPConnectionConfig) async throws {
        try connectResult.get()
    }

    func initialize() async throws -> InitializeResult {
        try initializeResult.get()
    }

    func createSession(cwd: String?, agentAlias: String?) async throws -> SessionNewResult {
        try createSessionResult.get()
    }

    func sendPrompt(
        sessionId: String, prompt: String,
        onUpdate: @escaping (SessionUpdate) -> Void
    ) async throws -> SessionPromptResult {
        self.onUpdate = onUpdate
        return try sendPromptResult.get()
    }

    func cancelPrompt(sessionId: String) async {
        cancelCalled = true
    }

    func stopSession(sessionId: String) async {
        stopCalled = true
    }

    func disconnect() async {
        disconnectCalled = true
    }

    func respondToPermission(id: String, outcome: PermissionOutcome) async {}
}

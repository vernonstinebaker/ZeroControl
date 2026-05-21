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
        {"sessionId":"mock-session-1","stopReason":"endTurn"}
        """.data(using: .utf8)!)
    )
    var cancelCalled = false
    var stopCalled = false
    var disconnectCalled = false
    var connectCallCount = 0
    var createSessionCallCount = 0
    var disconnectCallCount = 0
    var lastConnectionConfig: ACPConnectionConfig?
    var isReconnecting: Bool = false
    var onUpdate: ((SessionUpdate) -> Void)?
    var connectDelayNanoseconds: UInt64 = 0
    var initializeDelayNanoseconds: UInt64 = 0
    var createSessionDelayNanoseconds: UInt64 = 0

    func pair(baseURL: String, code: String) async throws -> String {
        try pairResult.get()
    }

    func connect(to config: ACPConnectionConfig) async throws {
        if connectDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: connectDelayNanoseconds)
        }
        connectCallCount += 1
        lastConnectionConfig = config
        try connectResult.get()
    }

    func initialize() async throws -> InitializeResult {
        if initializeDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: initializeDelayNanoseconds)
        }
        return try initializeResult.get()
    }

    func createSession(cwd: String?, agentAlias: String?) async throws -> SessionNewResult {
        if createSessionDelayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: createSessionDelayNanoseconds)
        }
        createSessionCallCount += 1
        return try createSessionResult.get()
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
        disconnectCallCount += 1
    }

    func respondToPermission(id: String, outcome: PermissionOutcome) async {}
}

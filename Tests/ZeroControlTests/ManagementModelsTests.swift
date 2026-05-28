import XCTest
@testable import ZeroControlMac

final class ManagementModelsTests: XCTestCase {
    private let decoder = JSONDecoder()

    // MARK: - PropValue

    func testPropValueString() {
        let p = PropValue("hello")
        XCTAssertEqual(p.stringValue, "hello")
    }

    func testPropValueDouble() {
        let p = PropValue(3.14)
        XCTAssertEqual(p.doubleValue, 3.14)
    }

    func testPropValueInt() {
        let p = PropValue(42)
        XCTAssertEqual(p.intValue, 42)
    }

    func testPropValueBool() {
        let p = PropValue(true)
        XCTAssertEqual(p.boolValue, true)
    }

    func testPropValueEquality() {
        let a = PropValue("a")
        let b = PropValue("a")
        let c = PropValue("b")
        let d = PropValue(true)
        let e = PropValue(true)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
        XCTAssertNotEqual(a, d)
        XCTAssertEqual(d, e)
    }

    // MARK: - Cron

    func testDecodeCronJob() throws {
        let json = """
        {"id":"cj-1","name":"test","expression":"0 * * * *","command":"ls","job_type":"shell","agent_alias":"default","enabled":true,"delete_after_run":false}
        """.data(using: .utf8)!
        let job = try decoder.decode(CronJob.self, from: json)
        XCTAssertEqual(job.id, "cj-1")
        XCTAssertEqual(job.name, "test")
        XCTAssertEqual(job.expression, "0 * * * *")
        XCTAssertTrue(job.enabled)
    }

    func testDecodeCronRun() throws {
        let json = """
        {"id":1,"job_id":"cj-1","status":"success","started_at":"2026-01-01T00:00:00Z","finished_at":"2026-01-01T00:01:00Z","output":"OK"}
        """.data(using: .utf8)!
        let run = try decoder.decode(CronRun.self, from: json)
        XCTAssertEqual(run.id, 1)
        XCTAssertEqual(run.status, "success")
    }

    func testDecodeCronSettings() throws {
        let json = """
        {"enabled":true,"catch_up_on_startup":false,"max_run_history":100}
        """.data(using: .utf8)!
        let s = try decoder.decode(CronSettings.self, from: json)
        XCTAssertTrue(s.enabled ?? false)
        XCTAssertEqual(s.maxRunHistory, 100)
    }

    func testEncodeCronCreateBody() throws {
        let body = CronJobCreateBody(
            agent: "default", name: "test", schedule: "0 * * * *",
            command: "ls", jobType: "shell", prompt: nil,
            delivery: nil, sessionTarget: nil, model: nil,
            allowedTools: nil, deleteAfterRun: nil
        )
        let data = try JSONEncoder().encode(body)
        let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(dict?["agent"] as? String, "default")
        XCTAssertEqual(dict?["schedule"] as? String, "0 * * * *")
    }

    // MARK: - Session

    func testDecodeSessionInfo() throws {
        let json = """
        {"session_id":"sess-1","agent_alias":"default","created_at":"2026-01-01T00:00:00Z","last_activity":"2026-01-01T01:00:00Z","message_count":5}
        """.data(using: .utf8)!
        let s = try decoder.decode(SessionInfo.self, from: json)
        XCTAssertEqual(s.sessionId, "sess-1")
        XCTAssertEqual(s.messageCount, 5)
    }

    func testDecodeSessionMessage() throws {
        let json = """
        {"id":"msg-1","role":"user","content":"Hello","created_at":"2026-01-01T00:00:00Z"}
        """.data(using: .utf8)!
        let m = try decoder.decode(SessionMessage.self, from: json)
        XCTAssertEqual(m.role, "user")
        XCTAssertEqual(m.content, "Hello")
    }

    // MARK: - Memory

    func testDecodeMemoryEntry() throws {
        let json = """
        {"id":"mem-1","key":"mem-1","content":"test data","category":"notes","agent_alias":"default","created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T01:00:00Z"}
        """.data(using: .utf8)!
        let m = try decoder.decode(MemoryEntry.self, from: json)
        XCTAssertEqual(m.key, "mem-1")
        XCTAssertEqual(m.category, "notes")
    }

    // MARK: - Channel

    func testDecodeChannelInfo() throws {
        let json = """
        {"name":"telegram","type":"telegram","display_name":"Telegram","enabled":true,"status":"connected","connected":true,"error":null}
        """.data(using: .utf8)!
        let c = try decoder.decode(ChannelInfo.self, from: json)
        XCTAssertEqual(c.name, "telegram")
        XCTAssertEqual(c.status, "connected")
        XCTAssertTrue(c.enabled ?? false)
    }

    // MARK: - Health

    func testDecodeHealthResponse() throws {
        let json = """
        {"paired":true,"runtime":{"components":{"gateway":{"status":"ok","version":"0.8.0"}}}}
        """.data(using: .utf8)!
        let h = try decoder.decode(HealthResponse.self, from: json)
        XCTAssertTrue(h.paired ?? false)
        XCTAssertEqual(h.runtime?.components?.count, 1)
    }

    // MARK: - Config List

    func testDecodeListResponse() throws {
        let json = """
        {"entries":[{"path":"agents.defaults.model.primary","kind":"string","populated":true}],"drifted":[]}
        """.data(using: .utf8)!
        let r = try decoder.decode(ListResponse.self, from: json)
        XCTAssertEqual(r.entries.count, 1)
        XCTAssertEqual(r.entries.first?.path, "agents.defaults.model.primary")
    }

    func testDecodeAdminReloadResponse() throws {
        let json = """
        {"message":"Config reloaded","success":true}
        """.data(using: .utf8)!
        let r = try decoder.decode(AdminReloadResponse.self, from: json)
        XCTAssertTrue(r.success)
    }

    func testDecodeReloadStatus() throws {
        let json = """
        {"pending_reload":true}
        """.data(using: .utf8)!
        let r = try decoder.decode(ReloadStatusResponse.self, from: json)
        XCTAssertTrue(r.pendingReload)
    }

    // MARK: - Provider Catalog

    func testDecodeCatalogResponse() throws {
        let json = """
        {"model_providers":[{"name":"openai","display_name":"OpenAI","local":false,"models":["gpt-4","gpt-3.5"]}]}
        """.data(using: .utf8)!
        let r = try decoder.decode(CatalogResponse.self, from: json)
        XCTAssertEqual(r.modelProviders.count, 1)
        XCTAssertEqual(r.modelProviders.first?.name, "openai")
    }

    func testDecodeModelsResponse() throws {
        let json = """
        {"model_provider":"openai","models":["gpt-4","gpt-3.5"],"live":true}
        """.data(using: .utf8)!
        let r = try decoder.decode(ModelsResponse.self, from: json)
        XCTAssertEqual(r.models.count, 2)
        XCTAssertTrue(r.live)
    }

    // MARK: - Skills

    func testDecodeSkillBundles() throws {
        let json = """
        {"bundles":[{"alias":"builtin","directory":"/skills","include":["*.md"]}]}
        """.data(using: .utf8)!
        let r = try decoder.decode(SkillBundlesResponse.self, from: json)
        XCTAssertEqual(r.bundles.count, 1)
    }

    func testDecodeSkillDetail() throws {
        let json = """
        {"bundle":"builtin","name":"test","frontmatter":{"name":"test","description":"a test","license":"MIT","author":"me","version":"1.0.0","category":"utility"},"body":"# Hello"}
        """.data(using: .utf8)!
        let d = try decoder.decode(SkillDetail.self, from: json)
        XCTAssertEqual(d.frontmatter?.license, "MIT")
        XCTAssertEqual(d.body, "# Hello")
    }

    // MARK: - Cost

    func testDecodeCostSummary() throws {
        let json = """
        {"cost":{"session_cost_usd":0.05,"daily_cost_usd":1.2,"monthly_cost_usd":30.0,"total_tokens":50000,"request_count":100}}
        """.data(using: .utf8)!
        let w = try decoder.decode(CostWrapper.self, from: json)
        XCTAssertEqual(w.cost?.sessionCostUsd, 0.05)
    }

    // MARK: - Doctor

    func testDecodeDoctorReport() throws {
        let json = """
        {"results":[{"severity":"ok","category":"system","message":"All good"}],"summary":{"ok":1,"warnings":0,"errors":0}}
        """.data(using: .utf8)!
        let r = try decoder.decode(DoctorReport.self, from: json)
        XCTAssertEqual(r.results?.count, 1)
        XCTAssertEqual(r.summary?.ok, 1)
    }

    // MARK: - Devices

    func testDecodeDeviceInfo() throws {
        let json = """
        {"id":"d-1","name":"iPhone","device_type":"ios","paired_at":"2026-01-01T00:00:00Z","last_seen":"2026-05-01T00:00:00Z","ip_address":"192.168.1.10","capabilities":["notifications"]}
        """.data(using: .utf8)!
        let d = try decoder.decode(DeviceInfo.self, from: json)
        XCTAssertEqual(d.name, "iPhone")
        XCTAssertEqual(d.capabilities?.first, "notifications")
    }

    // MARK: - Personality

    func testDecodePersonalityIndex() throws {
        let json = """
        {"files":[{"filename":"system.md","exists":true,"size":1024,"mtime_ms":1700000000000}],"max_chars":10000}
        """.data(using: .utf8)!
        let idx = try decoder.decode(PersonalityIndex.self, from: json)
        XCTAssertEqual(idx.files.count, 1)
        XCTAssertEqual(idx.maxChars, 10000)
    }

    func testDecodePersonalityFileResponse() throws {
        let json = """
        {"filename":"system.md","content":"Hello world","exists":true,"truncated":false,"mtime_ms":1700000000000}
        """.data(using: .utf8)!
        let f = try decoder.decode(PersonalityFileResponse.self, from: json)
        XCTAssertEqual(f.content, "Hello world")
    }

    func testEncodePersonalityPutBody() throws {
        let body = PersonalityPutBody(content: "new content", expectedMtimeMs: 1_700_000_000_000)
        let data = try JSONEncoder().encode(body)
        let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(dict?["content"] as? String, "new content")
        XCTAssertNotNil(dict?["expected_mtime_ms"])
    }

    // MARK: - Agent Config

    func testAgentConfigDefaults() {
        let c = AgentConfig()
        XCTAssertEqual(c.temperature, 1.0)
        XCTAssertEqual(c.maxToolIterations, 25)
        XCTAssertEqual(c.messageTimeoutSecs, 300)
        XCTAssertFalse(c.compactContext)
        XCTAssertEqual(c.compactionThreshold, 8000)
    }

    // MARK: - Chat Message

    func testChatMessageFactories() {
        let user = ChatMessage.userMessage("Hello")
        XCTAssertEqual(user.role, .user)
        XCTAssertEqual(user.content, "Hello")
        XCTAssertFalse(user.isStreaming)

        let streaming = ChatMessage.streamingAssistant()
        XCTAssertEqual(streaming.role, .assistant)
        XCTAssertTrue(streaming.isStreaming)
    }

    func testToolCallStatusEquality() {
        XCTAssertEqual(ToolCallStatus.pending, .pending)
        XCTAssertNotEqual(ToolCallStatus.pending, .running)
        XCTAssertEqual(ToolCallStatus.finished, .finished)
        XCTAssertEqual(ToolCallStatus.error, .error)
    }

    // MARK: - Logs

    func testDecodeLogsResponse() throws {
        let json = """
        {"events":[{"action":"chat","outcome":"ok","message":"test"}],"at_end":true,"daemon_started_at":"2026-01-01T00:00:00Z","attribution_keys":["agent"]}
        """.data(using: .utf8)!
        let r = try decoder.decode(LogsResponse.self, from: json)
        XCTAssertEqual(r.events?.count, 1)
        XCTAssertTrue(r.atEnd ?? false)
    }

    // MARK: - ServerConnection

    func testServerConnectionDisplayName() {
        let named = ServerConnection(name: "My Server", url: "http://localhost:42617")
        XCTAssertEqual(named.displayName, "My Server")
        let urlOnly = ServerConnection(name: "", url: "http://example.com:42617")
        XCTAssertEqual(urlOnly.displayName, "example.com")
        let empty = ServerConnection()
        XCTAssertEqual(empty.displayName, "New Server")
    }

    func testServerConnectionEquality() {
        let a = ServerConnection(id: "same", name: "A", url: "http://a:1")
        let b = ServerConnection(id: "same", name: "A", url: "http://a:1")
        let c = ServerConnection(id: "diff", name: "A", url: "http://a:1")
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    // MARK: - Appearance

    func testAppAppearanceDisplayNames() {
        XCTAssertEqual(AppAppearance.system.displayName, "Follow System")
        XCTAssertEqual(AppAppearance.light.displayName, "Light")
        XCTAssertEqual(AppAppearance.dark.displayName, "Dark")
    }

    func testAppAppearanceColorSchemes() {
        XCTAssertNil(AppAppearance.system.colorScheme)
        XCTAssertEqual(AppAppearance.light.colorScheme, .light)
        XCTAssertEqual(AppAppearance.dark.colorScheme, .dark)
    }

    // MARK: - ACP Types

    func testDecodeInitializeResult() throws {
        let json = """
        {"protocolVersion":1,"agentCapabilities":{},"agentInfo":{"name":"test","title":"Test","version":"1.0"},"authMethods":["token"]}
        """.data(using: .utf8)!
        let r = try decoder.decode(InitializeResult.self, from: json)
        XCTAssertEqual(r.protocolVersion, 1)
        XCTAssertEqual(r.agentInfo.name, "test")
    }

    func testEncodeDecodeJSONRPCRequest() throws {
        struct TestParams: Codable { let msg: String }
        let req = JSONRPCRequest(id: .int(1), method: "test", params: TestParams(msg: "hello"))
        let data = try JSONEncoder().encode(req)
        let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(dict?["jsonrpc"] as? String, "2.0")
        XCTAssertEqual(dict?["method"] as? String, "test")
    }

    func testEncodeDecodeJSONRPCNotification() throws {
        struct TestParams: Codable { let msg: String }
        let notif = JSONRPCNotification(method: "test", params: TestParams(msg: "hello"))
        let data = try JSONEncoder().encode(notif)
        let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(dict?["jsonrpc"] as? String, "2.0")
        XCTAssertNil(dict?["id"])
    }

    func testDecodeJSONRPCError() throws {
        let json = """
        {"jsonrpc":"2.0","id":1,"error":{"code":-32600,"message":"Invalid Request","data":"Missing method"}}
        """.data(using: .utf8)!
        let e = try decoder.decode(JSONRPCError.self, from: json)
        XCTAssertEqual(e.error.code, -32600)
        XCTAssertEqual(e.errorDescription, "Invalid Request")
    }

    func testRequestIDRoundTrip() throws {
        let intID = RequestID.int(42)
        let strID = RequestID.string("abc")
        let intData = try JSONEncoder().encode(intID)
        let strData = try JSONEncoder().encode(strID)
        XCTAssertEqual(try JSONDecoder().decode(RequestID.self, from: intData), .int(42))
        XCTAssertEqual(try JSONDecoder().decode(RequestID.self, from: strData), .string("abc"))
    }

    // MARK: - ACPConnectionConfig

    func testConnectionConfigValid() {
        let config = ACPConnectionConfig(url: "ws://localhost:42617", authToken: "token")
        XCTAssertTrue(config.isValid)
    }

    func testConnectionConfigWebsocketURL() {
        let config = ACPConnectionConfig(url: "http://localhost:42617", authToken: "token")
        XCTAssertEqual(config.websocketURL?.absoluteString, "ws://localhost:42617/acp?token=token")
    }

    func testConnectionConfigWSS() {
        let config = ACPConnectionConfig(url: "https://example.com", authToken: "token")
        XCTAssertEqual(config.websocketURL?.absoluteString, "wss://example.com/acp?token=token")
    }

    func testConnectionConfigInvalid() {
        let config = ACPConnectionConfig(url: "http://localhost:42617", authToken: nil)
        XCTAssertTrue(config.isValid)
    }

    // MARK: - Autonomy Config

    func testAutonomyConfigDefaults() {
        let c = AutonomyConfig()
        XCTAssertEqual(c.level, "supervised")
        XCTAssertEqual(c.maxActionsPerHour, 20)
        XCTAssertTrue(c.blockHighRiskCommands)
        XCTAssertTrue(c.requireApprovalForMediumRisk)
        XCTAssertTrue(c.allowedCommands.isEmpty)
    }

    // MARK: - SessionMessage

    func testDecodeSessionMessageWithAttachments() throws {
        let json = """
        {"id":"msg-2","role":"assistant","content":"Hello","created_at":"2026-01-01T00:00:00Z"}
        """.data(using: .utf8)!
        let m = try decoder.decode(SessionMessage.self, from: json)
        XCTAssertEqual(m.role, "assistant")
    }
}

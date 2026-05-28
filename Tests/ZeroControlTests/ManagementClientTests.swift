import XCTest
@testable import ZeroControlMac

@MainActor
final class ManagementClientTests: XCTestCase {
    private var client: ManagementClient!

    override func setUp() {
        MockURLProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        client = ManagementClient(
            baseURL: "http://test.local",
            token: "test-token",
            session: URLSession(configuration: config)
        )
    }

    func testFetchHealth() async throws {
        MockURLProtocol.responseData = """
        {"paired":true,"runtime":{"components":{"discord":{"status":"ok"}}}}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let health = try await client.fetchHealth()
        XCTAssertTrue(health.paired ?? false)
        XCTAssertEqual(health.runtime?.components?["discord"]?.status, "ok")
    }

    func testFetchStatus() async throws {
        MockURLProtocol.responseData = """
        {"version":"0.7.5","model":"minimax-m2.7","autonomy":"full"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let status = try await client.fetchStatus()
        XCTAssertEqual(status["version"] as? String, "0.7.5")
    }

    func testHTTPError() async {
        MockURLProtocol.responseData = Data()
        MockURLProtocol.statusCode = 500
        do {
            _ = try await client.fetchHealth()
            XCTFail("Expected error")
        } catch let error as ManagementError {
            if case let .httpError(code, _) = error { XCTAssertEqual(code, 500) }
            else { XCTFail("Wrong error type") }
        } catch { XCTFail("Unexpected: \(error)") }
    }

    func testGetConfigProperty() async throws {
        MockURLProtocol.responseData = """
        {"path":"default_temperature","value":0.7,"warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let value = try await client.getConfigProperty("default_temperature")
        XCTAssertEqual(value?.doubleValue, 0.7)
    }

    func testGetConfigPropertyReturnsString() async throws {
        MockURLProtocol.responseData = """
        {"path":"agents.defaults.model.primary","value":"gpt-4o","warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let value = try await client.getConfigProperty("agents.defaults.model.primary")
        XCTAssertEqual(value?.stringValue, "gpt-4o")
    }

    func testSetConfigProperty() async throws {
        MockURLProtocol.responseData = """
        {"path":"default_temperature","value":0.5,"warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.setConfigProperty(path: "default_temperature", value: PropValue(0.5))

        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertTrue(request.url?.path.hasSuffix("/api/config/prop") ?? false)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(request.httpBody, "PUT request must have body")
        let json = try JSONSerialization.jsonObject(with: body)
        let dict = try XCTUnwrap(json as? [String: Any])
        XCTAssertEqual(dict["path"] as? String, "default_temperature")
        XCTAssertEqual(dict["value"] as? Double, 0.5)
    }

    func testResetConfigProperty() async throws {
        MockURLProtocol.responseData = """
        {"path":"default_temperature","value":1.0,"warnings":["reset to default"]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.resetConfigProperty("default_temperature")

        let request = MockURLProtocol.lastRequest
        XCTAssertEqual(request?.httpMethod, "DELETE")
    }

    func testSetConfigArrayProperty() async throws {
        MockURLProtocol.responseData = """
        {"path":"risk_profiles.default.allowed_commands","value":["git","npm"],"warnings":[]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.setConfigArrayProperty(
            path: "risk_profiles.default.allowed_commands",
            values: ["git", "npm"]
        )

        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "PUT")
        let body = try XCTUnwrap(request.httpBody)
        let json = try JSONSerialization.jsonObject(with: body)
        let dict = try XCTUnwrap(json as? [String: Any])
        XCTAssertEqual(dict["path"] as? String, "risk_profiles.default.allowed_commands")
        XCTAssertEqual(dict["value"] as? [String], ["git", "npm"])
    }

    func testListModelProviders() async throws {
        MockURLProtocol.responseData = """
        {"model_providers":[{"name":"openai","display_name":"OpenAI","local":false},{"name":"ollama","display_name":"Ollama","local":true}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let providers = try await client.listModelProviders()
        XCTAssertEqual(providers.count, 2)
        XCTAssertEqual(providers.first?.name, "openai")
        XCTAssertTrue(providers.last?.local ?? false)
    }

    func testListSessions() async throws {
        MockURLProtocol.responseData = """
        {"sessions":[{"session_id":"s1","session_key":"gw_s1","created_at":"2026-01-01T00:00:00Z","last_activity":"2026-01-01T01:00:00Z","message_count":5,"agent_alias":"default"}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let sessions = try await client.listSessions()
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions.first?.sessionId, "s1")
        XCTAssertEqual(sessions.first?.agentAlias, "default")
    }

    func testDeleteSession() async throws {
        MockURLProtocol.responseData = """
        {"status":"ok","deleted":true}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.deleteSession(id: "gw_s1")
        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "DELETE")
    }

    func testAbortSession() async throws {
        MockURLProtocol.responseData = """
        {"status":"ok"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.abortSession(id: "gw_s1")
        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertTrue(request.url?.path.hasSuffix("/abort") ?? false)
    }

    func testListMemory() async throws {
        MockURLProtocol.responseData = """
        {"entries":[{"id":"mem1","key":"test-key","content":"test content","category":"core","timestamp":"2026-01-01T00:00:00Z"}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let entries = try await client.listMemory()
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.key, "test-key")
        XCTAssertEqual(entries.first?.content, "test content")
    }

    func testStoreMemory() async throws {
        MockURLProtocol.responseData = """
        {"status":"ok"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.storeMemory(key: "k", content: "c", category: "core")

        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertTrue(request.url?.path.hasSuffix("/api/memory") ?? false)
    }

    func testDeleteMemory() async throws {
        MockURLProtocol.responseData = """
        {"status":"ok","deleted":1}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        try await client.deleteMemory(key: "test-key")

        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "DELETE")
    }

    func testListChannels() async throws {
        MockURLProtocol.responseData = """
        {"channels":[{"name":"discord.main","type":"discord","alias":"main","owning_agent":"default","enabled":true,"status":"active","health":"healthy","message_count":0}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let channels = try await client.listChannels()
        XCTAssertEqual(channels.count, 1)
        XCTAssertEqual(channels.first?.type, "discord")
        XCTAssertEqual(channels.first?.owningAgent, "default")
    }

    func testCheckReloadStatus() async throws {
        MockURLProtocol.responseData = """
        {"pending_reload":true}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let pending = try await client.checkReloadStatus()
        XCTAssertTrue(pending)
    }

    // MARK: - Skills

    func testListSkillBundles() async throws {
        MockURLProtocol.responseData = """
        {"bundles":[{"alias":"builtin","directory":"/skills/builtin","include":["*.md"],"exclude":["_*"]}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let bundles = try await client.listSkillBundles()
        XCTAssertEqual(bundles.count, 1)
        XCTAssertEqual(bundles.first?.alias, "builtin")
    }

    func testListSkills() async throws {
        MockURLProtocol.responseData = """
        {"skills":[{"bundle":"builtin","name":"test","directory":"/skills","frontmatter":{"name":"test","description":"a test"}}]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let skills = try await client.listSkills(bundle: "builtin")
        XCTAssertEqual(skills.count, 1)
        XCTAssertEqual(skills.first?.name, "test")
    }

    func testReadSkill() async throws {
        MockURLProtocol.responseData = """
        {"bundle":"builtin","name":"test","frontmatter":{"name":"test","description":"a test"},"body":"# Hello"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let detail = try await client.readSkill(bundle: "builtin", name: "test")
        XCTAssertEqual(detail.body, "# Hello")
    }

    func testFetchCost() async throws {
        MockURLProtocol.responseData = """
        {"cost":{"session_cost_usd":0.05,"daily_cost_usd":1.2,"monthly_cost_usd":30.0,"total_tokens":50000,"request_count":100}}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let cost = try await client.fetchCost()
        XCTAssertEqual(cost?.sessionCostUsd, 0.05)
        XCTAssertEqual(cost?.totalTokens, 50000)
    }

    func testRunDiagnostics() async throws {
        MockURLProtocol.responseData = """
        {"results":[{"severity":"ok","category":"system","message":"All good"}],"summary":{"ok":1,"warnings":0,"errors":0}}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let report = try await client.runDiagnostics()
        XCTAssertEqual(report.results?.count, 1)
        XCTAssertEqual(report.summary?.ok, 1)
    }

    func testListDevices() async throws {
        MockURLProtocol.responseData = """
        {"devices":[{"id":"abc123","name":"iPhone","device_type":"ios","paired_at":"2026-01-01T00:00:00Z","last_seen":"2026-05-01T00:00:00Z","ip_address":"192.168.1.10"}],"count":1}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let devices = try await client.listDevices()
        XCTAssertEqual(devices.count, 1)
        XCTAssertEqual(devices.first?.name, "iPhone")
    }

    func testPersonalityList() async throws {
        MockURLProtocol.responseData = """
        {"files":[{"filename":"system.md","exists":true,"size":1024,"mtime_ms":1700000000000}],"max_chars":10000}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let index = try await client.listPersonalityFiles()
        XCTAssertEqual(index.files.count, 1)
        XCTAssertEqual(index.files.first?.filename, "system.md")
    }

    func testPersonalityRead() async throws {
        MockURLProtocol.responseData = """
        {"filename":"system.md","content":"Hello world","exists":true,"truncated":false,"mtime_ms":1700000000000}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let file = try await client.readPersonalityFile(filename: "system.md")
        XCTAssertEqual(file.content, "Hello world")
    }

    func testFetchLogs() async throws {
        MockURLProtocol.responseData = """
        {"events":[{"action":"chat","outcome":"ok","timestamp":"2026-05-19T00:00:00Z","message":"test"}],"at_end":true,"daemon_started_at":"2026-01-01T00:00:00Z","attribution_keys":["agent"]}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let logs = try await client.fetchLogs()
        XCTAssertEqual(logs.events?.count, 1)
        XCTAssertEqual(logs.atEnd, true)
    }

    // MARK: - Edge Cases

    func testEmptyResponse() async {
        MockURLProtocol.responseData = Data()
        MockURLProtocol.statusCode = 204
        let jobs = await (try? client.listCronJobs()) ?? []
        XCTAssertTrue(jobs.isEmpty)
    }

    func testMalformedJSON() async {
        MockURLProtocol.responseData = "not json".data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        do {
            _ = try await client.fetchHealth()
            XCTFail("Expected error")
        } catch { /* expected */ }
    }

    func testNetworkError() async {
        MockURLProtocol.responseData = Data()
        MockURLProtocol.statusCode = 503
        do {
            _ = try await client.fetchHealth()
            XCTFail("Expected error")
        } catch let error as ManagementError {
            if case let .httpError(code, _) = error { XCTAssertEqual(code, 503) }
            else { XCTFail("Wrong type") }
        } catch { XCTFail("Unexpected: \(error)") }
    }

    func testUnauthorized() async {
        MockURLProtocol.responseData = "Unauthorized".data(using: .utf8)!
        MockURLProtocol.statusCode = 401
        do {
            _ = try await client.fetchHealth()
            XCTFail("Expected error")
        } catch let error as ManagementError {
            if case let .httpError(code, _) = error { XCTAssertEqual(code, 401) }
            else { XCTFail("Wrong type") }
        } catch { XCTFail("Unexpected: \(error)") }
    }

    func testDeleteDevice() async throws {
        MockURLProtocol.responseData = """
        {"message":"deleted","device_id":"d-1"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let resp = try await client.deleteDevice(id: "d-1")
        XCTAssertEqual(resp.message, "deleted")
    }

    func testRotateDeviceToken() async throws {
        MockURLProtocol.responseData = """
        {"device_id":"d-1","pairing_code":"new-code-123","message":"rotated"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let resp = try await client.rotateDeviceToken(id: "d-1")
        XCTAssertEqual(resp.pairingCode, "new-code-123")
    }

    func testWritePersonalityFile() async throws {
        MockURLProtocol.responseData = """
        {"bytes_written":13,"mtime_ms":1700000000000}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let resp = try await client.writePersonalityFile(filename: "test.md", content: "Hello World")
        XCTAssertEqual(resp.bytesWritten, 13)
    }

    func testUpdateSkill() async throws {
        MockURLProtocol.responseData = Data()
        MockURLProtocol.statusCode = 204
        let body = SkillPutBody(
            frontmatter: SkillFrontmatter(
                name: "test",
                description: "desc",
                license: nil,
                author: nil,
                version: nil,
                category: nil
            ),
            body: "# Updated"
        )
        do {
            try await client.updateSkill(bundle: "builtin", name: "test", body: body)
        } catch {
            XCTFail("Should not throw on 204")
        }
    }

    func testDeleteSkill() async throws {
        MockURLProtocol.responseData = Data()
        MockURLProtocol.statusCode = 204
        do {
            try await client.deleteSkill(bundle: "builtin", name: "test")
        } catch {
            XCTFail("Should not throw on 204")
        }
    }

    func testListMemoryWithQuery() async throws {
        MockURLProtocol.responseData = """
        {"entries":[{"id":"mem-1","key":"mem-1","content":"test"}],"count":1}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200
        let entries = try await client.listMemory(query: "test", category: "notes")
        XCTAssertEqual(entries.count, 1)
    }

    // MARK: - getConfigPropertyOptional

    func testGetConfigPropertyOptionalReturnsNilOn404() async throws {
        MockURLProtocol.responseData = "Not Found".data(using: .utf8)!
        MockURLProtocol.statusCode = 404

        let value = try await client.getConfigPropertyOptional("agents.defaults.model.primary")
        XCTAssertNil(value, "Expected nil on 404 — path absent from config")
    }

    func testGetConfigPropertyOptionalThrowsOnNon404Error() async {
        MockURLProtocol.responseData = "Server Error".data(using: .utf8)!
        MockURLProtocol.statusCode = 500

        do {
            _ = try await client.getConfigPropertyOptional("some.path")
            XCTFail("Expected error for 500 response")
        } catch ManagementError.httpError(500, _) { /* expected */ }
        catch { XCTFail("Wrong error type: \(error)") }
    }

    func testGetApiStatus() async throws {
        MockURLProtocol.responseData = """
        {"version":"0.8.0","model":"claude-3","model_provider":"anthropic","autonomy":"full","runtime":"default"}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let status = try await client.getApiStatus()
        XCTAssertEqual(status.version, "0.8.0")
        XCTAssertEqual(status.model, "claude-3")
        XCTAssertEqual(status.provider, "anthropic")
    }

    func testTriggerReload() async throws {
        MockURLProtocol.responseData = """
        {"success":true,"message":"Daemon reloaded."}
        """.data(using: .utf8)!
        MockURLProtocol.statusCode = 200

        let resp = try await client.triggerReload()
        XCTAssertTrue(resp.success)
        XCTAssertEqual(resp.message, "Daemon reloaded.")

        let request = try XCTUnwrap(MockURLProtocol.lastRequest)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertTrue(request.url?.path.contains("reload") == true)
    }
}

// MARK: - MockURLProtocol

final class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var responseData = Data()
    nonisolated(unsafe) static var statusCode = 200
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var responseQueue: [Data] = []
    /// Per-request status codes consumed in order; falls back to `statusCode` when empty.
    nonisolated(unsafe) static var statusCodeQueue: [Int] = []
    /// URL-substring → (responseData, statusCode). Checked before queue/responseData.
    nonisolated(unsafe) static var requestHandlers: [String: (Data, Int)] = [:]

    static func reset() {
        responseData = Data()
        statusCode = 200
        lastRequest = nil
        responseQueue = []
        statusCodeQueue = []
        requestHandlers = [:]
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func stopLoading() {}
    override func startLoading() {
        let captured = request
        Self.lastRequest = captured

        // Priority: requestHandlers (URL substring match) → queue → fallback.
        var currentData: Data
        var currentStatusCode: Int

        if
            let urlString = captured.url?.absoluteString,
            let (handlerData, handlerStatus) = Self.requestHandlers.first(where: { urlString.contains($0.key) })
                .map(\.value)
        {
            currentData = handlerData
            currentStatusCode = handlerStatus
        } else if !Self.responseQueue.isEmpty {
            currentData = Self.responseQueue.removeFirst()
            currentStatusCode = Self.statusCodeQueue.isEmpty
                ? Self.statusCode
                : Self.statusCodeQueue.removeFirst()
        } else {
            currentData = Self.responseData
            currentStatusCode = Self.statusCodeQueue.isEmpty
                ? Self.statusCode
                : Self.statusCodeQueue.removeFirst()
        }

        if captured.httpBody == nil, let stream = captured.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            let bufferSize = 4096
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
            defer { buffer.deallocate() }
            while stream.hasBytesAvailable {
                let bytesRead = stream.read(buffer, maxLength: bufferSize)
                guard bytesRead > 0 else { break }
                data.append(buffer, count: bytesRead)
            }
            var mutableRequest = captured
            mutableRequest.httpBody = data
            Self.lastRequest = mutableRequest
        }

        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: currentStatusCode,
            httpVersion: nil,
            headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: currentData)
        client?.urlProtocolDidFinishLoading(self)
    }
}

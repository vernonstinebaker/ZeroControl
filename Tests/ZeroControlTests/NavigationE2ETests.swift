import XCTest
@testable import ZeroControlMac

/// Programmatic (non-UI) E2E tests that drive ``ManagementClient`` against both live servers
/// and assert that every management endpoint responds correctly.
///
/// Targets:
///   - Radxa  (`ZEROCLAW_RADXA_URL`, default `http://radxa:8080`)
///   - Docker (`ZEROCLAW_DOCKER_URL`, default `http://vdsmini:42617`)
///
/// All tests skip when the target server is unreachable.  In CI the env vars are set by
/// `.gitea/workflows/uitests.yml` so both servers must be reachable from `vdsmacbookair`.
@MainActor
final class NavigationE2ETests: XCTestCase {
    // MARK: - Helpers

    private var radxaURL: String {
        ProcessInfo.processInfo.environment["ZEROCLAW_RADXA_URL"] ?? "http://radxa:8080"
    }

    private var dockerURL: String {
        ProcessInfo.processInfo.environment["ZEROCLAW_DOCKER_URL"] ?? "http://vdsmini:42617"
    }

    private func client(url: String) -> ManagementClient {
        ManagementClient(baseURL: url, token: "")
    }

    /// Returns `nil` when the server does not respond within ~3 s.
    private func reachableClient(url: String) async -> ManagementClient? {
        let c = client(url: url)
        do { _ = try await c.fetchHealth()
            return c
        } catch { return nil }
    }

    // MARK: - /api/health

    func testRadxaHealth() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        let h = try await c.fetchHealth()
        XCTAssertTrue(h.requirePairing != true, "radxa should have pairing disabled")
        XCTAssertNotNil(h.runtime)
    }

    func testDockerHealth() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        let h = try await c.fetchHealth()
        XCTAssertTrue(h.requirePairing != true, "Docker container should have pairing disabled")
        XCTAssertNotNil(h.runtime)
    }

    // MARK: - /api/status

    func testRadxaStatus() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        let s = try await c.getApiStatus()
        XCTAssertNotNil(s.version)
        XCTAssertNotNil(s.model)
        XCTAssertNotNil(s.provider)
        XCTAssertTrue(
            s.provider?.hasPrefix("siliconflow") ?? false,
            "provider should be siliconflow (got: \(s.provider ?? "nil")"
        )
        XCTAssertTrue(s.version?.hasPrefix("0.8") ?? false)
    }

    func testDockerStatus() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        let s = try await c.getApiStatus()
        XCTAssertNotNil(s.version)
        XCTAssertNotNil(s.model)
        XCTAssertNotNil(s.provider)
    }

    // MARK: - /api/config (list + get)

    private func assertConfigEndpoints(_ c: ManagementClient, label: String) async throws {
        let list = try await c.listConfig()
        XCTAssertFalse(list.entries.isEmpty, "\(label) config list must not be empty")
        for e in list.entries {
            XCTAssertFalse(e.path.isEmpty)
        }

        let prop = try await c.getConfigProperty("agents.default.max-tool-iterations")
        XCTAssertNotNil(prop, "\(label) max-tool-iterations must be present")
        if
            let v = prop?
                .stringValue { XCTAssertNotNil(Int(v), "\(label) max-tool-iterations must be an integer string") }
    }

    func testRadxaConfigEndpoints() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        try await assertConfigEndpoints(c, label: "Radxa")
    }

    func testDockerConfigEndpoints() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        try await assertConfigEndpoints(c, label: "Docker")
    }

    // MARK: - /api/cron

    private func assertCronEndpoint(_ c: ManagementClient, label: String) async throws {
        let jobs = try await c.listCronJobs()
        // May be empty — just must not throw
        for job in jobs {
            XCTAssertFalse(job.id.isEmpty, "\(label) cron job must have id")
        }
    }

    func testRadxaCronEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        try await assertCronEndpoint(c, label: "Radxa")
    }

    func testDockerCronEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        try await assertCronEndpoint(c, label: "Docker")
    }

    // MARK: - /api/channels

    private func assertChannelsEndpoint(_ c: ManagementClient, label: String) async throws {
        let channels = try await c.listChannels()
        for ch in channels {
            XCTAssertFalse(ch.id.isEmpty, "\(label) channel must have id")
        }
    }

    func testRadxaChannelsEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        try await assertChannelsEndpoint(c, label: "Radxa")
    }

    func testDockerChannelsEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        try await assertChannelsEndpoint(c, label: "Docker")
    }

    // MARK: - /api/memory

    func testRadxaMemoryEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        let memories = try await c.listMemory()
        for m in memories {
            XCTAssertFalse(m.key.isEmpty)
        }
    }

    func testDockerMemoryEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        let memories = try await c.listMemory()
        for m in memories {
            XCTAssertFalse(m.key.isEmpty)
        }
    }

    // MARK: - /api/sessions

    func testRadxaSessionsEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        let sessions = try await c.listSessions()
        for s in sessions {
            XCTAssertFalse(s.id.isEmpty)
        }
    }

    func testDockerSessionsEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        let sessions = try await c.listSessions()
        for s in sessions {
            XCTAssertFalse(s.id.isEmpty)
        }
    }

    // MARK: - /api/providers (models)

    func testRadxaProvidersEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        let providers = try await c.listModelProviders()
        XCTAssertFalse(providers.isEmpty, "Radxa must have at least one provider configured")
        for p in providers {
            XCTAssertFalse(p.id.isEmpty)
        }
    }

    func testDockerProvidersEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        let providers = try await c.listModelProviders()
        for p in providers {
            XCTAssertFalse(p.id.isEmpty)
        }
    }

    // MARK: - /api/skills

    func testRadxaSkillsEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        let skills = try await c.listSkillBundles()
        for s in skills {
            XCTAssertFalse(s.id.isEmpty)
        }
    }

    func testDockerSkillsEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        let skills = try await c.listSkillBundles()
        for s in skills {
            XCTAssertFalse(s.id.isEmpty)
        }
    }

    // MARK: - /api/cost

    func testRadxaCostEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        _ = try await c.fetchCost() // must not throw
    }

    func testDockerCostEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        _ = try await c.fetchCost()
    }

    // MARK: - /api/doctor

    func testRadxaDoctorEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        let report = try await c.runDiagnostics()
        for check in report.results ?? [] {
            XCTAssertFalse(check.message.isEmpty)
        }
    }

    func testDockerDoctorEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        let report = try await c.runDiagnostics()
        for check in report.results ?? [] {
            XCTAssertFalse(check.message.isEmpty)
        }
    }

    // MARK: - /api/personality

    func testRadxaPersonalityEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        let index = try await c.listPersonalityFiles(agent: "default")
        for p in index.files {
            XCTAssertFalse(p.filename.isEmpty)
        }
    }

    func testDockerPersonalityEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        let index = try await c.listPersonalityFiles(agent: "default")
        for p in index.files {
            XCTAssertFalse(p.filename.isEmpty)
        }
    }

    // MARK: - /api/devices

    func testRadxaDevicesEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        let devices = try await c.listDevices()
        for d in devices {
            XCTAssertFalse(d.id.isEmpty)
        }
    }

    func testDockerDevicesEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        let devices = try await c.listDevices()
        for d in devices {
            XCTAssertFalse(d.id.isEmpty)
        }
    }

    // MARK: - /api/logs

    func testRadxaLogsEndpoint() async throws {
        guard let c = await reachableClient(url: radxaURL) else { throw XCTSkip("Radxa unreachable") }
        let logs = try await c.fetchLogs(limit: 5)
        // events is [[String: Any]]? — just assert the response decoded without throwing
        XCTAssertNotNil(logs)
    }

    func testDockerLogsEndpoint() async throws {
        guard let c = await reachableClient(url: dockerURL) else { throw XCTSkip("Docker unreachable") }
        let logs = try await c.fetchLogs(limit: 5)
        XCTAssertNotNil(logs)
    }
}

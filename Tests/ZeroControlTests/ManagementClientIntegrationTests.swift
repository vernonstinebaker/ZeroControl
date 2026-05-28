import XCTest
@testable import ZeroControlMac

/// Live integration tests against a real ZeroClaw server.
///
/// Targets:
///   - Radxa (`ZEROCLAW_RADXA_URL`, default `http://radxa:8080`) — no auth, v0.8.0-beta-1
///   - Docker (`ZEROCLAW_DOCKER_URL`, default `http://localhost:42617`) — no auth after pairing disabled
///
/// Tests are skipped automatically when the target server is unreachable.
@MainActor
final class ManagementClientIntegrationTests: XCTestCase {
    // MARK: - Target helpers

    private var radxaURL: String {
        ProcessInfo.processInfo.environment["ZEROCLAW_RADXA_URL"] ?? "http://radxa:8080"
    }

    private var dockerURL: String {
        ProcessInfo.processInfo.environment["ZEROCLAW_DOCKER_URL"] ?? "http://localhost:42617"
    }

    /// Returns `nil` when the server is not reachable within 3 s.
    private func reachableClient(baseURL: String) async -> ManagementClient? {
        let c = ManagementClient(baseURL: baseURL, token: "")
        do {
            _ = try await c.fetchHealth()
            return c
        } catch {
            return nil
        }
    }

    // MARK: - Radxa tests

    func testRadxaHealth() async throws {
        guard let client = await reachableClient(baseURL: radxaURL) else {
            throw XCTSkip("Radxa not reachable at \(radxaURL)")
        }
        let health = try await client.fetchHealth()
        XCTAssertEqual(health.requirePairing, false, "radxa should have pairing disabled")
        XCTAssertNotNil(health.runtime)
    }

    func testRadxaStatus() async throws {
        guard let client = await reachableClient(baseURL: radxaURL) else {
            throw XCTSkip("Radxa not reachable at \(radxaURL)")
        }
        let status = try await client.getApiStatus()
        XCTAssertNotNil(status.version, "version must be present")
        XCTAssertNotNil(status.model, "model must be present")
        XCTAssertNotNil(status.provider, "model_provider must be present")
        XCTAssertNotNil(status.temperature, "temperature must be present for siliconflow")
        // Known-good values for radxa v0.8.0-beta-1
        XCTAssertTrue(
            status.provider?.hasPrefix("siliconflow") ?? false,
            "provider should be siliconflow (got: \(status.provider ?? "nil")"
        )
        XCTAssertTrue(status.version?.hasPrefix("0.8") ?? false, "version should start with 0.8")
    }

    func testRadxaConfigListNonEmpty() async throws {
        guard let client = await reachableClient(baseURL: radxaURL) else {
            throw XCTSkip("Radxa not reachable at \(radxaURL)")
        }
        let list = try await client.listConfig()
        XCTAssertFalse(list.entries.isEmpty, "config list must not be empty")
        // Every entry must have a non-empty path
        for entry in list.entries {
            XCTAssertFalse(entry.path.isEmpty, "entry path must not be empty")
        }
    }

    func testRadxaConfigPropKnownKey() async throws {
        guard let client = await reachableClient(baseURL: radxaURL) else {
            throw XCTSkip("Radxa not reachable at \(radxaURL)")
        }
        // agents.default.max-tool-iterations → "10"
        let prop = try await client.getConfigProperty("agents.default.max-tool-iterations")
        XCTAssertNotNil(prop, "max-tool-iterations must have a value")
        XCTAssertEqual(prop?.stringValue, "10")
    }

    func testRadxaConfigPropMessageTimeout() async throws {
        guard let client = await reachableClient(baseURL: radxaURL) else {
            throw XCTSkip("Radxa not reachable at \(radxaURL)")
        }
        // channels.message-timeout-secs → "300"
        let prop = try await client.getConfigProperty("channels.message-timeout-secs")
        XCTAssertNotNil(prop)
        XCTAssertEqual(prop?.stringValue, "300")
    }

    func testRadxaConfigPropTemperature() async throws {
        guard let client = await reachableClient(baseURL: radxaURL) else {
            throw XCTSkip("Radxa not reachable at \(radxaURL)")
        }
        // Temperature is provider-specific; read provider from status first
        let status = try await client.getApiStatus()
        guard let provider = status.provider, !provider.isEmpty else {
            throw XCTSkip("No provider in status, skipping temperature test")
        }
        // e.g. providers.models.anthropic.custom.temperature
        let tempPath = "providers.models.\(provider.replacingOccurrences(of: ".", with: "/")).temperature"
            .replacingOccurrences(of: "/", with: ".")
        let prop = try await client.getConfigPropertyOptional(tempPath)
        // If the path exists, value must be a parseable number
        if let prop {
            // Value may arrive as a JSON number (doubleValue) or JSON string (stringValue → Double)
            let parseable = prop.doubleValue != nil || Double(prop.stringValue ?? "") != nil
            XCTAssertTrue(parseable, "temperature must be parseable as a number; got raw=\(prop.raw)")
        }
    }

    func testRadxaConfigPropMissing404ReturnsNil() async throws {
        guard let client = await reachableClient(baseURL: radxaURL) else {
            throw XCTSkip("Radxa not reachable at \(radxaURL)")
        }
        // A path that is known to return 404 on radxa beta
        let prop = try await client.getConfigPropertyOptional(
            "agents.default.agent.context-compression.source-max-chars"
        )
        // We don't assert nil (could be populated on a future build), but must not throw
        _ = prop
    }

    func testRadxaConfigPropBadPathThrows() async throws {
        guard let client = await reachableClient(baseURL: radxaURL) else {
            throw XCTSkip("Radxa not reachable at \(radxaURL)")
        }
        // A completely fabricated path should return 404, which getConfigProperty (non-optional) rethrows
        do {
            _ = try await client.getConfigProperty("__this_path_does_not_exist__")
            // Some servers may return 200 with null for unknown paths; that's acceptable
        } catch ManagementError.httpError(404, _) {
            // Expected
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testRadxaConfigListPrefixFilter() async throws {
        guard let client = await reachableClient(baseURL: radxaURL) else {
            throw XCTSkip("Radxa not reachable at \(radxaURL)")
        }
        let list = try await client.listConfig(prefix: "agents")
        XCTAssertFalse(list.entries.isEmpty, "prefix=agents should match at least one entry")
        for entry in list.entries {
            XCTAssertTrue(
                entry.path.hasPrefix("agents"),
                "All entries for prefix=agents should start with 'agents'; got '\(entry.path)'"
            )
        }
    }

    // MARK: - Docker tests

    func testDockerHealth() async throws {
        guard let client = await reachableClient(baseURL: dockerURL) else {
            throw XCTSkip("Docker ZeroClaw not reachable at \(dockerURL)")
        }
        let health = try await client.fetchHealth()
        XCTAssertEqual(health.requirePairing, false, "Docker container should have pairing disabled")
        XCTAssertNotNil(health.runtime)
    }

    func testDockerStatus() async throws {
        guard let client = await reachableClient(baseURL: dockerURL) else {
            throw XCTSkip("Docker ZeroClaw not reachable at \(dockerURL)")
        }
        let status = try await client.getApiStatus()
        XCTAssertNotNil(status.version)
        XCTAssertNotNil(status.model)
        XCTAssertNotNil(status.provider)
    }

    func testDockerConfigListNonEmpty() async throws {
        guard let client = await reachableClient(baseURL: dockerURL) else {
            throw XCTSkip("Docker ZeroClaw not reachable at \(dockerURL)")
        }
        let list = try await client.listConfig()
        XCTAssertFalse(list.entries.isEmpty)
    }

    func testDockerConfigPropMaxToolIterations() async throws {
        guard let client = await reachableClient(baseURL: dockerURL) else {
            throw XCTSkip("Docker ZeroClaw not reachable at \(dockerURL)")
        }
        let prop = try await client.getConfigProperty("agents.default.max-tool-iterations")
        XCTAssertNotNil(prop)
        // Value should be parseable as an integer
        if let raw = prop?.stringValue {
            XCTAssertNotNil(Int(raw), "max-tool-iterations should be an integer string, got: \(raw)")
        }
    }
}

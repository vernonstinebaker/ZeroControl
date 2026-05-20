import Foundation
import Observation

// MARK: - Config Property Paths

enum ConfigPath {
    // Agent-level paths (v0.8 hyphen-separated)
    static let modelProvider        = "agents.default.model-provider"
    static let maxToolIterations    = "agents.default.max-tool-iterations"
    static let compactContext       = "agents.default.compact-context"
    static let compactionThreshold  = "agents.default.agent.context-compression.source-max-chars"
    static let messageTimeoutSecs   = "channels.message-timeout-secs"

    // Provider-specific paths — require the provider alias (e.g. "anthropic.custom")
    static func temperature(for provider: String) -> String {
        "providers.models.\(provider).temperature"
    }
    static func model(for provider: String) -> String {
        "providers.models.\(provider).model"
    }
}

// MARK: - ViewModel

@Observable
@MainActor
final class AgentConfigViewModel {
    private(set) var config: AgentConfig = .init()
    private(set) var isLoading = false
    private(set) var isSaving = false
    private(set) var isLoaded = false
    var errorMessage: String?
    var confirmationMessage: String?
    var pendingReload = false

    private let client: ManagementClient

    init(client: ManagementClient) {
        self.client = client
    }

    // MARK: - Load

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        isLoaded = false
        errorMessage = nil
        confirmationMessage = nil
        defer { isLoading = false }

        do {
            async let iterVal      = client.getConfigProperty(ConfigPath.maxToolIterations)
            async let timeoutVal   = client.getConfigProperty(ConfigPath.messageTimeoutSecs)
            async let compactVal   = client.getConfigProperty(ConfigPath.compactContext)
            async let thresholdVal = client.getConfigPropertyOptional(ConfigPath.compactionThreshold)
            async let reloadVal    = client.checkReloadStatus()
            async let statusResp   = client.getApiStatus()

            let status = try? await statusResp

            var c = AgentConfig()
            c.primaryModel = status?.model ?? ""
            c.provider     = status?.provider ?? ""
            c.temperature  = status?.temperature ?? 1.0

            if let t = try await iterVal?.intValue { c.maxToolIterations = t }
            if let t = try await timeoutVal?.intValue { c.messageTimeoutSecs = t }
            c.compactContext      = try await compactVal?.boolValue ?? false
            c.compactionThreshold = try await thresholdVal?.intValue ?? 8000

            config = c
            pendingReload = try await reloadVal
            isLoaded = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Setters

    func setTemperature(_ value: Double) async {
        guard !config.provider.isEmpty else {
            errorMessage = "Provider unknown — load configuration first."
            return
        }
        await applyChange(
            path: ConfigPath.temperature(for: config.provider),
            value: PropValue(value),
            hotReload: true,
            update: { $0.temperature = value },
            confirmation: "Temperature set to \(String(format: "%.2f", value))."
        )
    }

    func setPrimaryModel(_ model: String) async {
        guard !model.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        guard !config.provider.isEmpty else {
            errorMessage = "Provider unknown — load configuration first."
            return
        }
        await applyChange(
            path: ConfigPath.model(for: config.provider),
            value: PropValue(model),
            hotReload: true,
            update: { $0.primaryModel = model },
            confirmation: "Primary model set to \"\(model)\"."
        )
    }

    func setMaxToolIterations(_ value: Int) async {
        await applyChange(
            path: ConfigPath.maxToolIterations,
            value: PropValue(value),
            hotReload: true,
            update: { $0.maxToolIterations = value },
            confirmation: "Max tool iterations set to \(value)."
        )
    }

    func setMessageTimeout(_ seconds: Int) async {
        await applyChange(
            path: ConfigPath.messageTimeoutSecs,
            value: PropValue(seconds),
            hotReload: true,
            update: { $0.messageTimeoutSecs = seconds },
            confirmation: "Message timeout set to \(seconds)s."
        )
    }

    func setCompactContext(_ enabled: Bool) async {
        await applyChange(
            path: ConfigPath.compactContext,
            value: PropValue(enabled),
            hotReload: false,
            update: { $0.compactContext = enabled },
            confirmation: "Compact context \(enabled ? "enabled" : "disabled"). Restart daemon to apply."
        )
    }

    func setCompactionThreshold(_ value: Int) async {
        await applyChange(
            path: ConfigPath.compactionThreshold,
            value: PropValue(value),
            hotReload: false,
            update: { $0.compactionThreshold = value },
            confirmation: "Compaction threshold set to \(value) chars. Restart daemon to apply."
        )
    }

    func reload() async {
        isSaving = true
        errorMessage = nil
        confirmationMessage = nil
        defer { isSaving = false }
        do {
            let resp = try await client.triggerReload()
            pendingReload = false
            confirmationMessage = resp.message
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Private

    private func applyChange(
        path: String,
        value: PropValue,
        hotReload: Bool,
        update: @MainActor (inout AgentConfig) -> Void,
        confirmation: String
    ) async {
        isSaving = true
        errorMessage = nil
        confirmationMessage = nil
        defer { isSaving = false }

        do {
            try await client.setConfigProperty(path: path, value: value)
            if hotReload {
                let reloadResp = try await client.triggerReload()
                pendingReload = false
                confirmationMessage = reloadResp.message
            } else {
                pendingReload = true
                confirmationMessage = confirmation
            }
            update(&config)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

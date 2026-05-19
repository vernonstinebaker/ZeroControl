import Foundation
import Observation

// MARK: - Config Property Paths

enum ConfigPath {
    static let primaryModel = "agents.defaults.model.primary"
    static let temperature = "default_temperature"
    static let maxToolIterations = "agent.max_tool_iterations"
    static let messageTimeoutSecs = "agent.message_timeout_secs"
    static let compactContext = "agent.compact_context"
    static let compactionThreshold = "agent.compaction_max_source_chars"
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
            let modelVal = try await client.getConfigProperty(ConfigPath.primaryModel)
            let tempVal = try await client.getConfigProperty(ConfigPath.temperature)
            let iterVal = try await client.getConfigProperty(ConfigPath.maxToolIterations)
            let timeoutVal = try await client.getConfigProperty(ConfigPath.messageTimeoutSecs)
            let compactVal = try await client.getConfigProperty(ConfigPath.compactContext)
            let thresholdVal = try await client.getConfigProperty(ConfigPath.compactionThreshold)
            let reloadVal = try await client.checkReloadStatus()

            var c = AgentConfig()
            c.primaryModel = modelVal?.stringValue ?? ""
            if let t = tempVal?.doubleValue { c.temperature = t }
            else if let t = tempVal?.intValue { c.temperature = Double(t) }
            c.maxToolIterations = iterVal?.intValue ?? 25
            c.messageTimeoutSecs = timeoutVal?.intValue ?? 300
            c.compactContext = compactVal?.boolValue ?? false
            c.compactionThreshold = thresholdVal?.intValue ?? 8000

            config = c
            pendingReload = reloadVal
            isLoaded = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Setters

    func setTemperature(_ value: Double) async {
        await applyChange(
            path: ConfigPath.temperature,
            value: PropValue(value),
            hotReload: true,
            update: { $0.temperature = value },
            confirmation: "Temperature set to \(String(format: "%.2f", value))."
        )
    }

    func setPrimaryModel(_ model: String) async {
        guard !model.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        await applyChange(
            path: ConfigPath.primaryModel,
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

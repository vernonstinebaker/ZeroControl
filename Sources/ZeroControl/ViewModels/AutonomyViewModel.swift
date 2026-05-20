import Foundation
import Observation

enum AutonomyPath {
    static let level = "risk_profiles.default.level"
    static let maxActionsPerHour = "runtime_profiles.default.max_actions_per_hour"
    static let blockHighRisk = "risk_profiles.default.block_high_risk_commands"
    static let requireApproval = "risk_profiles.default.require_approval_for_medium_risk"
    static let allowedCommands = "risk_profiles.default.allowed_commands"
}

@Observable
@MainActor
final class AutonomyViewModel {
    private(set) var config: AutonomyConfig = .init()
    private(set) var isLoading = false
    private(set) var isSaving = false
    private(set) var isLoaded = false
    /// True when the server has no `risk_profiles.default` / `runtime_profiles.default`
    /// sections in its config. Editing is still allowed — the save may 404 if the
    /// gateway itself rejects writes to absent HashMap keys.
    private(set) var profilesMissing = false
    var pendingReload = false
    var errorMessage: String?
    var confirmationMessage: String?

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
            // Fetch all paths in parallel; 404 (absent profile) returns nil — use defaults.
            async let levelResult = client.getConfigPropertyOptional(AutonomyPath.level)
            async let maxActionsResult = client.getConfigPropertyOptional(AutonomyPath.maxActionsPerHour)
            async let blockResult = client.getConfigPropertyOptional(AutonomyPath.blockHighRisk)
            async let approvalResult = client.getConfigPropertyOptional(AutonomyPath.requireApproval)
            async let commandsResult = client.getConfigPropertyOptional(AutonomyPath.allowedCommands)

            let rawLevel = try await levelResult
            let rawMaxActions = try await maxActionsResult
            let rawBlock = try await blockResult
            let rawApproval = try await approvalResult
            _ = try await commandsResult

            var c = AutonomyConfig()
            c.level = rawLevel?.stringValue ?? "supervised"
            c.maxActionsPerHour = rawMaxActions?.intValue ?? 20
            c.blockHighRiskCommands = rawBlock?.boolValue ?? true
            c.requireApprovalForMediumRisk = rawApproval?.boolValue ?? true
            // allowedCommands not yet parsed from PropValue (array type)

            // Surface a non-fatal warning when the risk/runtime profiles don't exist
            // yet in this server's config (rawLevel nil = risk_profiles.default absent).
            profilesMissing = rawLevel == nil

            config = c
            isLoaded = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Setters

    func setLevel(_ level: String) async {
        await applyChange(
            path: AutonomyPath.level,
            value: PropValue(level),
            confirmation: "Autonomy level set to \"\(level)\". Restart daemon to apply.",
            update: { $0.level = level }
        )
    }

    func setMaxActionsPerHour(_ value: Int) async {
        await applyChange(
            path: AutonomyPath.maxActionsPerHour,
            value: PropValue(value),
            confirmation: "Max actions per hour set to \(value). Restart daemon to apply.",
            update: { $0.maxActionsPerHour = value }
        )
    }

    func setBlockHighRiskCommands(_ enabled: Bool) async {
        await applyChange(
            path: AutonomyPath.blockHighRisk,
            value: PropValue(enabled),
            confirmation: "Block high-risk commands \(enabled ? "enabled" : "disabled"). Restart daemon to apply.",
            update: { $0.blockHighRiskCommands = enabled }
        )
    }

    func setRequireApprovalForMediumRisk(_ enabled: Bool) async {
        await applyChange(
            path: AutonomyPath.requireApproval,
            value: PropValue(enabled),
            confirmation: "Require approval for medium-risk \(enabled ? "enabled" : "disabled"). Restart daemon to apply.",
            update: { $0.requireApprovalForMediumRisk = enabled }
        )
    }

    func setAllowedCommands(_ commands: [String]) async {
        isSaving = true
        errorMessage = nil
        confirmationMessage = nil
        defer { isSaving = false }

        do {
            try await client.setConfigArrayProperty(path: AutonomyPath.allowedCommands, values: commands)
            config.allowedCommands = commands
            pendingReload = true
            confirmationMessage = "Allowed commands list updated. Restart daemon to apply."
        } catch {
            errorMessage = error.localizedDescription
        }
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
        confirmation: String,
        update: @MainActor (inout AutonomyConfig) -> Void
    ) async {
        isSaving = true
        errorMessage = nil
        confirmationMessage = nil
        defer { isSaving = false }

        do {
            try await client.setConfigProperty(path: path, value: value)
            update(&config)
            pendingReload = true
            confirmationMessage = confirmation
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

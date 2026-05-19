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
            let levelVal = try await client.getConfigProperty(AutonomyPath.level)
            let maxActionsVal = try await client.getConfigProperty(AutonomyPath.maxActionsPerHour)
            let blockVal = try await client.getConfigProperty(AutonomyPath.blockHighRisk)
            let approvalVal = try await client.getConfigProperty(AutonomyPath.requireApproval)
            let commandsVal = try await client.getConfigProperty(AutonomyPath.allowedCommands)

            var c = AutonomyConfig()
            c.level = levelVal?.stringValue ?? "supervised"
            c.maxActionsPerHour = maxActionsVal?.intValue ?? 20
            c.blockHighRiskCommands = blockVal?.boolValue ?? true
            c.requireApprovalForMediumRisk = approvalVal?.boolValue ?? true
            // allowedCommands is loaded but not parsed from PropValue (array)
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
            confirmationMessage = "Allowed commands list updated. Restart daemon to apply."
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
            confirmationMessage = confirmation
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

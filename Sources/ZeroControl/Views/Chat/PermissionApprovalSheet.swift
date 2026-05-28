import Foundation
import SwiftUI

@MainActor
@Observable
final class PermissionApprovalViewModel {
    private(set) var pendingPermission: PendingPermission?
    private var client: (any ACPClientProtocol)?

    struct PendingPermission: Identifiable {
        let id: String
        let title: String
        let toolName: String
        let summary: String
        let options: [PermissionOption]
    }

    func configure(client: any ACPClientProtocol) {
        self.client = client
    }

    func present(_ permission: PendingPermission) {
        pendingPermission = permission
    }

    func approve(_ option: PermissionOption) {
        guard let perm = pendingPermission else { return }
        Task {
            await client?.respondToPermission(
                id: perm.id,
                outcome: PermissionOutcome(outcome: "selected", optionId: option.optionId)
            )
        }
        pendingPermission = nil
    }

    func reject() {
        guard let perm = pendingPermission else { return }
        Task {
            await client?.respondToPermission(
                id: perm.id,
                outcome: PermissionOutcome(outcome: "cancelled", optionId: nil)
            )
        }
        pendingPermission = nil
    }

    func dismiss() {
        pendingPermission = nil
    }
}

struct PermissionApprovalSheet: View {
    let viewModel: PermissionApprovalViewModel

    var body: some View {
        if let permission = viewModel.pendingPermission {
            VStack(spacing: DesignTokens.Spacing.lg) {
                Image(systemName: "checkmark.shield")
                    .font(.system(size: 40))
                    .foregroundStyle(.orange)
                    .padding(.top, DesignTokens.Spacing.xl)

                Text("Tool Approval Required")
                    .font(.title2)
                    .fontWeight(.semibold)

                Text(permission.title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(permission.summary)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                GlassCard {
                    HStack {
                        Image(systemName: "hammer")
                            .foregroundStyle(.orange)
                        Text(permission.toolName)
                            .font(.body.monospaced())
                            .fontWeight(.medium)
                    }
                }

                VStack(spacing: DesignTokens.Spacing.sm) {
                    ForEach(permission.options, id: \.optionId) { option in
                        Button(
                            action: { viewModel.approve(option) },
                            label: {
                                Text(option.name)
                                    .font(.body)
                                    .fontWeight(.medium)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, DesignTokens.Spacing.sm)
                            }
                        )
                        .buttonStyle(.borderedProminent)
                        .tint(option.kind == "allow_always" ? .green : .blue)
                    }
                    Button(
                        role: .destructive,
                        action: { viewModel.reject() },
                        label: {
                            Text("Reject")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, DesignTokens.Spacing.sm)
                        }
                    )
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal, DesignTokens.Spacing.xl)
                .padding(.bottom, DesignTokens.Spacing.xl)
            }
            .padding(.horizontal, 16)
            .frame(minWidth: 300, minHeight: 350)
        }
    }
}

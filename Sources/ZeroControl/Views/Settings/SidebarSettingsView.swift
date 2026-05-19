import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case dashboard
    case servers
    case sessions
    case mcpServers
    case about

    var id: String {
        rawValue
    }

    var label: String {
        switch self {
        case .dashboard: "Dashboard"
        case .servers: "Servers"
        case .sessions: "Sessions"
        case .mcpServers: "MCP"
        case .about: "About"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: "rectangle.grid.1x2"
        case .servers: "network"
        case .sessions: "bubble.left.and.bubble.right"
        case .mcpServers: "hammer"
        case .about: "info.circle"
        }
    }
}

struct SidebarSettingsView: View {
    let viewModel: ChatViewModel
    @State private var selectedTab: SettingsTab = .dashboard
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            contentArea
        }
        .frame(minWidth: 680, minHeight: 440)
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            VStack(spacing: DesignTokens.Spacing.sm) {
                Image(systemName: "server.rack")
                    .font(.title)
                    .foregroundStyle(.blue)
                Text("ZeroControl")
                    .font(.headline)
            }
            .padding(.vertical, DesignTokens.Spacing.lg)

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(SettingsTab.allCases) { tab in
                        SidebarItemView(
                            tab: tab,
                            isSelected: selectedTab == tab,
                            action: { selectedTab = tab }
                        )
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.sm)
            }

            Spacer()

            VStack(spacing: DesignTokens.Spacing.xs) {
                Divider()
                Button(
                    action: { dismiss() },
                    label: { Label("Close", systemImage: "xmark.circle") }
                )
                .buttonStyle(.borderless)
                .padding(.bottom, DesignTokens.Spacing.sm)
            }
        }
        .frame(width: 180)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder
    private var contentArea: some View {
        switch selectedTab {
        case .dashboard:
            DashboardView(viewModel: viewModel)
        case .servers:
            ServersSettingsContent(viewModel: viewModel)
        case .sessions:
            SessionsSettingsContent(viewModel: viewModel)
        case .mcpServers:
            MCPSettingsContent(viewModel: viewModel)
        case .about:
            AboutSettingsContent(viewModel: viewModel)
        }
    }
}

private struct SidebarItemView: View {
    let tab: SettingsTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DesignTokens.Spacing.sm) {
                Image(systemName: tab.icon)
                    .frame(width: 20)
                Text(tab.label)
                    .font(.body)
                Spacer()
            }
            .padding(.horizontal, DesignTokens.Spacing.sm)
            .padding(.vertical, 6)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(0.1))
                } else {
                    RoundedRectangle(cornerRadius: 6).fill(.clear)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

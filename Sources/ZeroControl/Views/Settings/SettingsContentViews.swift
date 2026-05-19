import SwiftUI

struct DashboardView: View {
    let viewModel: ChatViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                Text("Dashboard")
                    .font(.title2)
                    .fontWeight(.semibold)
                    .padding(.top)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: DesignTokens.Spacing.md) {
                    DashboardStatCard(
                        title: "Servers",
                        value: "\(viewModel.serverManager.servers.count)",
                        icon: "network",
                        color: .blue,
                        subtitle: viewModel.serverManager.activeServer?.displayName ?? "None"
                    )
                    DashboardStatCard(
                        title: "Status",
                        value: viewModel.isConnected ? "Connected" : "Offline",
                        icon: viewModel.isConnected ? "checkmark.circle" : "xmark.circle",
                        color: viewModel.isConnected ? .green : .red,
                        subtitle: viewModel.displayModel
                    )
                    DashboardStatCard(
                        title: "Sessions",
                        value: viewModel.sessionId != nil ? "1 active" : "0",
                        icon: "bubble.left.and.bubble.right",
                        color: .orange,
                        subtitle: "Conversations: \(viewModel.conversationStore.conversations.count)"
                    )
                    DashboardStatCard(
                        title: "MCP Tools",
                        value: "\(viewModel.mcpManager.servers.count)",
                        icon: "hammer",
                        color: .purple,
                        subtitle: viewModel.mcpManager.servers.isEmpty
                            ? "No MCP servers" : "\(viewModel.mcpManager.tools.count) tools"
                    )
                }

                if let active = viewModel.serverManager.activeServer {
                    GlassSurface {
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                            Label("Active Server", systemImage: "network")
                                .font(.headline)
                            LabeledContent("Name", value: active.displayName)
                            LabeledContent("URL", value: active.url)
                                .font(.caption.monospaced())
                            LabeledContent("Auth", value: active.authToken != nil ? "Bearer token" : "None")
                        }
                    }
                }
            }
            .padding()
        }
    }
}

struct DashboardStatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    let subtitle: String

    var body: some View {
        GlassSurface {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                HStack {
                    Image(systemName: icon)
                        .foregroundStyle(color)
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(value)
                    .font(.title)
                    .fontWeight(.bold)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
    }
}

struct ServersSettingsContent: View {
    let viewModel: ChatViewModel
    @State private var pairCode: String = ""
    @State private var isPairing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                Text("Servers")
                    .font(.title2).fontWeight(.semibold).padding(.top)

                ForEach(viewModel.serverManager.servers) { server in
                    GlassSurface {
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(server.displayName).font(.headline)
                                    Text(server.url).font(.caption.monospaced()).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if viewModel.serverManager.activeServerID == server.id {
                                    Circle().fill(.green).frame(width: 8, height: 8)
                                }
                            }
                            if viewModel.serverManager.activeServerID == server.id, !viewModel.isConnected {
                                HStack {
                                    TextField("Pairing Code", text: $pairCode)
                                        .textFieldStyle(.roundedBorder).frame(width: 120)
                                    Button("Pair & Connect") {
                                        isPairing = true
                                        viewModel.serverURL = server.url
                                        Task {
                                            await viewModel.pairAndConnect(code: pairCode)
                                            isPairing = false
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(pairCode.isEmpty || isPairing)
                                }
                            }
                        }
                    }
                }

                if viewModel.serverManager.servers.isEmpty {
                    ContentUnavailableView(
                        "No Servers",
                        systemImage: "network.slash",
                        description: Text("Add a ZeroClaw server in Settings")
                    )
                }

                Button(
                    action: {
                        viewModel.serverManager.add(ServerConnection(name: "", url: "http://localhost:42617"))
                    },
                    label: { Label("Add Server", systemImage: "plus") }
                )
                .buttonStyle(.bordered)
            }
            .padding()
        }
    }
}

struct SessionsSettingsContent: View {
    let viewModel: ChatViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                Text("Sessions")
                    .font(.title2).fontWeight(.semibold).padding(.top)

                Text("Active: \(viewModel.sessionId != nil ? viewModel.sessionId! : "none")")
                    .font(.caption.monospaced())

                if viewModel.conversationStore.conversations.isEmpty {
                    ContentUnavailableView(
                        "No Conversations",
                        systemImage: "bubble.left",
                        description: Text("Start a chat to save conversations")
                    )
                }
                ForEach(viewModel.conversationStore.conversations) { conversation in
                    GlassSurface {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(conversation.title).font(.headline)
                            Text(conversation.lastPreview).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            Text(conversation.updatedAt, style: .relative).font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .padding()
        }
    }
}

struct MCPSettingsContent: View {
    let viewModel: ChatViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                Text("MCP Servers")
                    .font(.title2).fontWeight(.semibold).padding(.top)
                Text("\(viewModel.mcpManager.servers.count) configured")
                    .font(.caption).foregroundStyle(.secondary)
                ContentUnavailableView(
                    "MCP Management",
                    systemImage: "hammer",
                    description: Text("Add MCP servers to extend the agent with tools")
                )
            }
            .padding()
        }
    }
}

struct AboutSettingsContent: View {
    let viewModel: ChatViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                Text("Settings")
                    .font(.title2).fontWeight(.semibold).padding(.top)

                GlassSurface {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                        LabeledContent("Version", value: "0.2.0")
                        LabeledContent("Protocol", value: "ACP v1 (WebSocket)")
                        LabeledContent("MCP", value: "Supported")
                        LabeledContent("Platform", value: "macOS 15+ / iOS 26+")
                    }
                }

                GlassSurface {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        Text("Appearance")
                            .font(.headline)
                        AppearancePicker(manager: viewModel.appearanceManager)
                    }
                }
            }
            .padding()
        }
    }
}

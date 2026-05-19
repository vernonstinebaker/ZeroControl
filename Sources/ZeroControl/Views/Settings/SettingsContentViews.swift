import SwiftUI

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
                Text("MCP Servers & Tools").font(.title2).fontWeight(.semibold).padding(.top)
                ContentUnavailableView(
                    "Server-Managed",
                    systemImage: "hammer",
                    description: Text(
                        "MCP servers and tools are configured on the ZeroClaw daemon. Connect to an instance and use the Chat tab to interact with its tools."
                    )
                )
            }.padding()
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

import SwiftUI

@main
struct ZeroControlApp: App {
    @State private var chatVM = ChatViewModel(client: ACPClient())

    var body: some Scene {
        WindowGroup {
            RootView(viewModel: chatVM)
        }
        Settings {
            SidebarSettingsView(viewModel: chatVM)
        }
    }

    init() {
        if let url = UserDefaults.standard.string(forKey: "serverURL"), !url.isEmpty {
            chatVM.serverURL = url
        }
        chatVM.appearanceManager.apply()
    }
}

// MARK: - Root + Tabs

struct RootView: View {
    let viewModel: ChatViewModel
    @State private var selectedTab = AppTab.dashboard

    enum AppTab: String, CaseIterable {
        case dashboard, chat, sessions, mcp, settings
        var label: String {
            rawValue.capitalized
        }

        var icon: String {
            switch self {
            case .dashboard: "rectangle.grid.1x2"
            case .chat: "bubble.left.and.bubble.right"
            case .sessions: "list.bullet.rectangle"
            case .mcp: "hammer"
            case .settings: "gearshape"
            }
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardTab(viewModel: viewModel).tabItem {
                Label("Dashboard", systemImage: "rectangle.grid.1x2")
            }.tag(AppTab.dashboard)

            ChatTab(viewModel: viewModel).tabItem {
                Label("Chat", systemImage: "bubble.left.and.bubble.right")
            }.tag(AppTab.chat)

            SessionsTab(viewModel: viewModel).tabItem {
                Label("Sessions", systemImage: "list.bullet.rectangle")
            }.tag(AppTab.sessions)

            MCPTab(viewModel: viewModel).tabItem {
                Label("MCP", systemImage: "hammer")
            }.tag(AppTab.mcp)

            SettingsPane(viewModel: viewModel).tabItem {
                Label("Settings", systemImage: "gearshape")
            }.tag(AppTab.settings)
        }
    }
}

// MARK: - Dashboard

struct DashboardTab: View {
    let viewModel: ChatViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SettingsHeader(title: "Dashboard", icon: "rectangle.grid.1x2")

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    StatTile(
                        title: "Servers",
                        value: "\(viewModel.serverManager.servers.count)",
                        icon: "network",
                        color: .blue,
                        detail: viewModel.serverManager.activeServer?.displayName ?? "—"
                    )
                    StatTile(
                        title: "Status",
                        value: viewModel.isConnected ? "Connected" : "Offline",
                        icon: viewModel.isConnected ? "checkmark.circle.fill" : "xmark.circle",
                        color: viewModel.isConnected ? .green : .red,
                        detail: viewModel.displayModel
                    )
                    StatTile(
                        title: "Sessions",
                        value: viewModel.sessionId != nil ? "Active" : "0",
                        icon: "bubble.left.and.bubble.right",
                        color: .orange,
                        detail: "\(viewModel.conversationStore.conversations.count) saved"
                    )
                    StatTile(
                        title: "MCP",
                        value: "\(0)",
                        icon: "hammer",
                        color: .purple,
                        detail: "\(0) tools"
                    )
                }

                if let active = viewModel.serverManager.activeServer {
                    GlassSurface {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Active Server", systemImage: "network").font(.headline)
                            LabeledContent("Name", value: active.displayName).font(.callout)
                            LabeledContent("URL", value: active.url).font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                Circle().fill(viewModel.isConnected ? Color.green : Color.red).frame(
                                    width: 7,
                                    height: 7
                                )
                                Text(viewModel.isConnected ? "Connected" : "Disconnected").font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }.padding()
        }
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    let detail: String
    var body: some View {
        GlassSurface {
            VStack(alignment: .leading, spacing: 6) {
                HStack { Image(systemName: icon).foregroundStyle(color)
                    Text(title).font(.caption).foregroundStyle(.secondary)
                }
                Text(value).font(.largeTitle).fontWeight(.bold)
                Text(detail).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
    }
}

// MARK: - Chat Tab

struct ChatTab: View {
    let viewModel: ChatViewModel
    @State private var showModelPicker = false
    @State private var showPermissionSheet = false
    var body: some View {
        ChatView(viewModel: viewModel, showModelPicker: $showModelPicker)
            .sheet(isPresented: $showModelPicker) { ModelPickerView(viewModel: viewModel.modelPicker) }
            .sheet(isPresented: $showPermissionSheet) {
                PermissionApprovalSheet(viewModel: viewModel.permissionApproval)
            }
            .onChange(of: viewModel.permissionApproval.pendingPermission != nil) { _, h in showPermissionSheet = h }
    }
}

// MARK: - Sessions Tab

struct SessionsTab: View {
    let viewModel: ChatViewModel
    var body: some View {
        VStack(spacing: 0) {
            SettingsHeader(title: "Sessions", icon: "list.bullet.rectangle").padding(.horizontal).padding(.top)
            if viewModel.conversationStore.conversations.isEmpty {
                Spacer()
                ContentUnavailableView(
                    "No Conversations",
                    systemImage: "bubble.left",
                    description: Text("Start chatting to save conversations")
                )
                Spacer()
            } else {
                List {
                    ForEach(viewModel.conversationStore.conversations) { c in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(c.title).font(.headline)
                            Text(c.lastPreview).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            Text(c.updatedAt, style: .relative).font(.caption2).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { viewModel.restoreConversation(c) }
                    }
                    .onDelete { i in
                        for idx in i {
                            viewModel.deleteConversation(viewModel.conversationStore.conversations[idx])
                        }
                    }
                }
            }
        }
    }
}

// MARK: - MCP Tab

struct MCPTab: View {
    let viewModel: ChatViewModel
    var body: some View {
        VStack(spacing: 0) {
            SettingsHeader(title: "Tools", icon: "hammer").padding(.horizontal).padding(.top)
            Spacer()
            ContentUnavailableView(
                "Server-Side Tools",
                systemImage: "hammer",
                description: Text(
                    "MCP servers, providers, and tools are configured on the ZeroClaw daemon, not in ZeroControl. Connect to an instance to see available tools in the Chat tab."
                )
            )
            Spacer()
        }
    }
}

// MARK: - Settings Tab

struct SettingsPane: View {
    let viewModel: ChatViewModel
    @State private var pairCode = ""
    @State private var isPairing = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SettingsHeader(title: "Settings", icon: "gearshape")

                GlassSurface {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Appearance").font(.headline)
                        AppearancePicker(manager: viewModel.appearanceManager)
                    }
                }

                GlassSurface {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Servers").font(.headline)
                        ForEach(viewModel.serverManager.servers) { s in
                            HStack {
                                VStack(alignment: .leading) { Text(s.displayName).font(.callout)
                                    Text(s.url).font(.caption.monospaced()).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if viewModel.serverManager.activeServerID == s.id { ServiceDot(color: .green) }
                            }
                            Divider()
                        }
                        if !viewModel.isConnected {
                            HStack {
                                TextField("Pairing Code", text: $pairCode).textFieldStyle(.roundedBorder)
                                    .frame(width: 120)
                                Button("Pair & Connect") {
                                    isPairing = true
                                    Task { await viewModel.pairAndConnect(code: pairCode)
                                        isPairing = false
                                    }
                                }.buttonStyle(.borderedProminent).disabled(pairCode.isEmpty || isPairing)
                            }
                        }
                        Button(action: {
                            viewModel.serverManager.add(ServerConnection(name: "", url: "http://localhost:42617"))
                        }) { Label("Add Server", systemImage: "plus") }.buttonStyle(.bordered)
                    }
                }

                GlassSurface {
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent("Version", value: "0.2.0").font(.callout)
                        LabeledContent("Protocol", value: "ACP v1 + JSON-RPC 2.0").font(.caption)
                            .foregroundStyle(.secondary)
                        LabeledContent("MCP", value: "HTTP + stdio").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.padding()
        }
    }
}

// MARK: - Reusable (llmserverplus style)

struct SettingsHeader: View {
    let title: String
    let icon: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.title2).foregroundStyle(.blue)
            Text(title).font(.title2).fontWeight(.semibold)
            Spacer()
        }
    }
}

struct ServiceDot: View {
    let color: Color
    var body: some View {
        Circle().fill(color).frame(width: 7, height: 7)
    }
}

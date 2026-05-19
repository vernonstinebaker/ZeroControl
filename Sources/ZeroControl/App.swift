import SwiftUI

@main
struct ZeroControlApp: App {
    @State private var chatVM = ChatViewModel(client: ACPClient())

    var body: some Scene {
        WindowGroup {
            RootView(viewModel: chatVM)
        }
    }

    init() {
        if
            let savedURL = UserDefaults.standard.string(forKey: "serverURL"),
            !savedURL.isEmpty
        {
            chatVM.serverURL = savedURL
        }
    }
}

struct RootView: View {
    let viewModel: ChatViewModel
    @State private var selectedTab: AppTab = .chat

    enum AppTab: String, CaseIterable {
        case dashboard
        case chat
        case sessions
        case mcp
        case settings

        var label: String {
            switch self {
            case .dashboard: "Dashboard"
            case .chat: "Chat"
            case .sessions: "Sessions"
            case .mcp: "MCP"
            case .settings: "Settings"
            }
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
            Tab(AppTab.dashboard.label, systemImage: AppTab.dashboard.icon, value: AppTab.dashboard) {
                DashboardTabView(viewModel: viewModel)
            }

            Tab(AppTab.chat.label, systemImage: AppTab.chat.icon, value: AppTab.chat) {
                ChatTabView(viewModel: viewModel)
            }

            Tab(AppTab.sessions.label, systemImage: AppTab.sessions.icon, value: AppTab.sessions) {
                SessionsTabView(viewModel: viewModel)
            }

            Tab(AppTab.mcp.label, systemImage: AppTab.mcp.icon, value: AppTab.mcp) {
                MCPTabView(viewModel: viewModel)
            }

            Tab(AppTab.settings.label, systemImage: AppTab.settings.icon, value: AppTab.settings) {
                SettingsTabView(viewModel: viewModel)
            }
        }
    }
}

// MARK: - Tab Views

struct DashboardTabView: View {
    let viewModel: ChatViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                Text("Dashboard").font(.title2).fontWeight(.semibold).padding(.top)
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
                        value: viewModel.sessionId != nil ? "Active" : "0",
                        icon: "bubble.left.and.bubble.right",
                        color: .orange,
                        subtitle: "\(viewModel.conversationStore.conversations.count) conversations"
                    )
                    DashboardStatCard(
                        title: "MCP",
                        value: "\(viewModel.mcpManager.servers.count)",
                        icon: "hammer",
                        color: .purple,
                        subtitle: "\(viewModel.mcpManager.tools.count) tools"
                    )
                }
                if let active = viewModel.serverManager.activeServer {
                    GlassSurface {
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                            Label("Active Server", systemImage: "network").font(.headline)
                            LabeledContent("Name", value: active.displayName)
                            LabeledContent("URL", value: active.url).font(.caption.monospaced())
                        }
                    }
                }
            }.padding()
        }
    }
}

struct ChatTabView: View {
    let viewModel: ChatViewModel
    @State private var showModelPicker = false
    @State private var showPermissionSheet = false

    var body: some View {
        ChatView(viewModel: viewModel, showModelPicker: $showModelPicker)
            .sheet(isPresented: $showModelPicker) { ModelPickerView(viewModel: viewModel.modelPicker) }
            .sheet(isPresented: $showPermissionSheet) {
                PermissionApprovalSheet(viewModel: viewModel.permissionApproval)
            }
            .onChange(of: viewModel.permissionApproval.pendingPermission != nil) { _, has in showPermissionSheet = has }
    }
}

struct SessionsTabView: View {
    let viewModel: ChatViewModel

    var body: some View {
        List {
            if viewModel.conversationStore.conversations.isEmpty {
                ContentUnavailableView(
                    "No Conversations",
                    systemImage: "bubble.left",
                    description: Text("Start chatting to save conversations")
                )
            }
            ForEach(viewModel.conversationStore.conversations) { conversation in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(conversation.title).font(.headline)
                        Text(conversation.lastPreview).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        Text(conversation.updatedAt, style: .relative).font(.caption2).foregroundStyle(.tertiary)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
                .onTapGesture { viewModel.restoreConversation(conversation) }
            }
            .onDelete { idx in
                for i in idx {
                    viewModel.deleteConversation(viewModel.conversationStore.conversations[i])
                }
            }
        }
    }
}

struct MCPTabView: View {
    let viewModel: ChatViewModel
    @State private var showAddSheet = false

    var body: some View {
        List {
            if viewModel.mcpManager.servers.isEmpty {
                ContentUnavailableView(
                    "No MCP Servers",
                    systemImage: "hammer",
                    description: Text("Add servers to give the agent tools")
                )
            }
            ForEach(viewModel.mcpManager.servers) { server in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: server.transport == .http ? "globe" : "terminal").foregroundStyle(.orange)
                        Text(server.label.isEmpty ? "MCP Server" : server.label).font(.headline)
                    }
                    Text(server.transport == .http ? server.url : server.command).font(.caption.monospaced())
                        .foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .onDelete { idx in
                for i in idx {
                    viewModel.mcpManager.remove(viewModel.mcpManager.servers[i])
                }
            }
        }
        .toolbar {
            Button(
                action: { showAddSheet = true },
                label: { Image(systemName: "plus") }
            )
        }
        .sheet(isPresented: $showAddSheet) {
            MCPAddSheet(viewModel: viewModel, isPresented: $showAddSheet)
        }
    }
}

struct SettingsTabView: View {
    let viewModel: ChatViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                Text("Settings").font(.title2).fontWeight(.semibold).padding(.top)

                GlassSurface {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        Text("Appearance").font(.headline)
                        AppearancePicker(manager: viewModel.appearanceManager)
                    }
                }

                GlassSurface {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                        ForEach(viewModel.serverManager.servers) { server in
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
                        }
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                            if !viewModel.isConnected {
                                HStack {
                                    TextField("Pairing Code", text: $pairCode).textFieldStyle(.roundedBorder)
                                        .frame(width: 120)
                                    Button("Pair & Connect") {
                                        isPairing = true
                                        Task {
                                            await viewModel.pairAndConnect(code: pairCode)
                                            isPairing = false
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(pairCode.isEmpty || isPairing)
                                }
                            }
                            Button(
                                action: { viewModel.serverManager.add(ServerConnection(
                                    name: "",
                                    url: "http://localhost:42617"
                                )) },
                                label: { Label("Add Server", systemImage: "plus") }
                            ).buttonStyle(.bordered)
                        }
                    }
                }
            }.padding()
        }
    }

    @State private var pairCode = ""
    @State private var isPairing = false
}

private struct MCPAddSheet: View {
    let viewModel: ChatViewModel
    @Binding var isPresented: Bool
    @State private var label = ""
    @State private var url = ""

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Text("Add MCP Server").font(.title2).padding(.top)
            TextField("Label", text: $label).textFieldStyle(.roundedBorder)
            TextField("HTTP URL", text: $url).textFieldStyle(.roundedBorder)
            HStack {
                Button("Cancel") { isPresented = false }.buttonStyle(.bordered)
                Button("Add") {
                    viewModel.mcpManager.add(MCPServerConfig(label: label, transport: .http, url: url))
                    isPresented = false
                }
                .buttonStyle(.borderedProminent).disabled(label.isEmpty || url.isEmpty)
            }
        }.padding().frame(width: 360)
    }
}

import SwiftUI

@main
struct ZeroControlApp: App {
    @State private var chatVM = ChatViewModel(client: ACPClient())

    var body: some Scene {
        WindowGroup {
            RootView(viewModel: chatVM)
                .onAppear {
                    chatVM.appearanceManager.apply()
                    if let url = UserDefaults.standard.string(forKey: "serverURL"), !url.isEmpty {
                        chatVM.serverURL = url
                    }
                }
        }
        .defaultSize(width: 900, height: 600)
        Settings {
            SidebarSettingsView(viewModel: chatVM)
        }
    }

    init() {}
}

// MARK: - Root

struct RootView: View {
    let viewModel: ChatViewModel
    @State private var selectedTab: AppTab = .dashboard
    @State private var showError = false
    @State private var errorMessage = ""

    enum AppTab: String, CaseIterable {
        case dashboard, servers, sessions, tools, settings
        var label: String {
            rawValue.capitalized
        }

        var icon: String {
            switch self {
            case .dashboard: "rectangle.grid.1x2"
            case .servers: "network"
            case .sessions: "bubble.left.and.bubble.right"
            case .tools: "hammer"
            case .settings: "gearshape"
            }
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.allCases, id: \.rawValue) { tab in
                NavigationStack {
                    tabContent(for: tab)
                        .navigationTitle(tab.label)
                    #if os(iOS)
                        .navigationBarTitleDisplayMode(.inline)
                    #endif
                }
                .tabItem { Label(tab.label, systemImage: tab.icon) }
                .tag(tab)
            }
        }
        #if os(iOS)
        .tabViewStyle(.sidebarAdaptable)
        #endif
        .alert("Error", isPresented: $showError) {
            Button("OK") { showError = false }
        } message: {
            Text(errorMessage)
        }
        .task {
            viewModel.loadConversations()
        }
    }

    @ViewBuilder
    private func tabContent(for tab: AppTab) -> some View {
        switch tab {
        case .dashboard:
            DashboardView(viewModel: viewModel)
        case .servers:
            ServersListView(viewModel: viewModel)
        case .sessions:
            SessionsView(viewModel: viewModel)
        case .tools:
            ToolsView()
        case .settings:
            SettingsForm(viewModel: viewModel)
        }
    }
}

// MARK: - Dashboard

struct DashboardView: View {
    let viewModel: ChatViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Server Status").font(.headline)
                                Text(viewModel.serverURL.isEmpty ? "Not configured" : viewModel.serverURL)
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Circle()
                                .fill(viewModel.isConnected ? Color.green : Color.secondary)
                                .frame(width: 12, height: 12)
                                .symbolEffect(
                                    .pulse.wholeSymbol,
                                    options: .repeat(.periodic(delay: 2.0)),
                                    isActive: viewModel.isConnected
                                )
                        }
                        if viewModel.isConnected {
                            LabeledContent("Model", value: viewModel.displayModel).font(.callout)
                            LabeledContent("Agent", value: "default").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Quick Stats").font(.headline)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                            DashboardStatCard(
                                title: "Servers", count: viewModel.serverManager.servers.count,
                                icon: "network", color: .blue
                            )
                            DashboardStatCard(
                                title: viewModel.isConnected ? "Connected" : "Offline",
                                count: viewModel.isConnected ? 1 : 0,
                                icon: viewModel.isConnected ? "checkmark.circle.fill" : "xmark.circle",
                                color: viewModel.isConnected ? .green : .red
                            )
                            DashboardStatCard(
                                title: "Sessions",
                                count: viewModel.conversationStore.conversations.count,
                                icon: "bubble.left.and.bubble.right", color: .orange
                            )
                            DashboardStatCard(
                                title: "Messages",
                                count: viewModel.messages.count,
                                icon: "message", color: .purple
                            )
                        }
                    }
                }

                if let active = viewModel.serverManager.activeServer {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Connection", systemImage: "network").font(.headline)
                            LabeledContent("Name", value: active.displayName).font(.callout)
                            LabeledContent("URL", value: active.url).font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                Circle().fill(viewModel.isConnected ? Color.green : Color.orange).frame(
                                    width: 6,
                                    height: 6
                                )
                                Text(viewModel.isConnected ? "Paired & Connected" : "Pairing required").font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Quick Actions").font(.headline)
                        HStack(spacing: 12) {
                            ActionButton(title: "New Session", icon: "plus.bubble", color: .blue) {
                                Task { await viewModel.startSession() }
                            }
                            .disabled(!viewModel.isConnected)
                            ActionButton(title: "Clear Chat", icon: "trash", color: .orange) {
                                viewModel.clearMessages()
                            }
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
    let count: Int
    let icon: String
    let color: Color
    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon).font(.title3).foregroundStyle(color)
                Text("\(count)").font(.largeTitle).fontWeight(.bold).contentTransition(.numericText())
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
    }
}

struct ActionButton: View {
    let title: String
    let icon: String
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.callout).frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .background(color.opacity(0.12), in: .rect(cornerRadius: 12))
        .foregroundStyle(color)
    }
}

// MARK: - Servers

struct ServersListView: View {
    let viewModel: ChatViewModel
    @State private var selectedServerID: String?
    @State private var showAddSheet = false
    @State private var newName = ""
    @State private var newURL = "http://localhost:42617"

    var body: some View {
        Group {
            #if os(macOS)
                NavigationSplitView {
                    serverList.navigationSplitViewColumnWidth(min: 200, ideal: 240)
                } detail: {
                    if let s = viewModel.serverManager.servers.first(where: { $0.id == selectedServerID }) {
                        ServerChatView(viewModel: viewModel, server: s)
                    } else {
                        ContentUnavailableView(
                            "Select a Server",
                            systemImage: "network",
                            description: Text("Choose a server from the list to chat")
                        )
                    }
                }
            #else
                if let s = viewModel.serverManager.servers.first(where: { $0.id == selectedServerID }) {
                    ServerChatView(viewModel: viewModel, server: s)
                        .toolbar { ToolbarItem(placement: .automatic) { Button("Back") { selectedServerID = nil } } }
                } else {
                    serverList
                }
            #endif
        }
        .sheet(isPresented: $showAddSheet) {
            VStack(spacing: 16) {
                Text("Add Server").font(.title2).padding(.top)
                TextField("Display Name (optional)", text: $newName).textFieldStyle(.roundedBorder)
                TextField("URL", text: $newURL).textFieldStyle(.roundedBorder)
                HStack {
                    Button("Cancel") { showAddSheet = false }.buttonStyle(.bordered)
                    Button("Add") { viewModel.serverManager.add(ServerConnection(name: newName, url: newURL))
                        showAddSheet = false
                    }
                    .buttonStyle(.borderedProminent).disabled(newURL.isEmpty)
                }
            }.padding().frame(width: 360)
        }
    }

    private var serverList: some View {
        List(selection: $selectedServerID) {
            Section {
                if viewModel.serverManager.servers.isEmpty {
                    Text("No servers configured").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(viewModel.serverManager.servers) { server in
                    HStack(spacing: 10) {
                        Circle().fill(serverDotColor(server)).frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(server.displayName.isEmpty ? server.url : server.displayName).font(.callout)
                            Text(server.url).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                    .onTapGesture { selectServer(server) }
                    .tag(server.id)
                }
                .onDelete { i in for idx in i {
                    viewModel.serverManager.remove(viewModel.serverManager.servers[idx])
                } }
            } header: {
                HStack {
                    Text("Servers")
                    Spacer()
                    Button(action: { showAddSheet = true }) { Image(systemName: "plus") }.buttonStyle(.plain)
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func selectServer(_ server: ServerConnection) {
        viewModel.selectServer(server)
        selectedServerID = server.id
    }

    private func serverDotColor(_ server: ServerConnection) -> Color {
        if viewModel.serverManager.activeServerID == server.id, viewModel.isConnected { return .green }
        if viewModel.serverManager.activeServerID == server.id { return .yellow }
        return .gray
    }
}

struct ServerChatView: View {
    let viewModel: ChatViewModel
    let server: ServerConnection
    @State private var showModelPicker = false
    @State private var showPermissionSheet = false
    @State private var pairCode = ""
    @State private var isPairing = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(viewModel.isConnected ? Color.green : Color.orange).frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(server.displayName).font(.callout).fontWeight(.medium)
                    Text(viewModel.isConnected ? viewModel.displayModel : "Disconnected").font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal).padding(.vertical, 8).background(.thinMaterial)
            Divider()
            if viewModel.isConnected, viewModel.serverManager.activeServerID == server.id {
                ChatView(viewModel: viewModel, showModelPicker: $showModelPicker)
            } else {
                VStack(spacing: 16) {
                    Spacer()
                    ContentUnavailableView(
                        "Not Connected",
                        systemImage: "network.slash",
                        description: Text("Pair and connect to \(server.displayName)")
                    )
                    HStack {
                        TextField("Pairing Code", text: $pairCode).textFieldStyle(.roundedBorder).frame(width: 140)
                        Button("Pair & Connect") {
                            isPairing = true
                            viewModel.selectServer(server)
                            Task { await viewModel.pairAndConnect(code: pairCode)
                                isPairing = false
                            }
                        }.buttonStyle(.borderedProminent).disabled(pairCode.isEmpty || isPairing)
                        if isPairing { ProgressView().scaleEffect(0.7) }
                    }
                    Text("zeroclaw gateway get-paircode --new").font(.caption2.monospaced()).foregroundStyle(.tertiary)
                    Spacer()
                }.padding()
            }
        }
        .sheet(isPresented: $showModelPicker) { ModelPickerView(viewModel: viewModel.modelPicker) }
        .sheet(isPresented: $showPermissionSheet) { PermissionApprovalSheet(viewModel: viewModel.permissionApproval) }
        .onChange(of: viewModel.permissionApproval.pendingPermission != nil) { _, h in showPermissionSheet = h }
    }
}

// MARK: - Chat (legacy)

struct ChatTabView: View {
    let viewModel: ChatViewModel
    @State private var showModelPicker = false
    @State private var showPermissionSheet = false

    var body: some View {
        VStack(spacing: 0) {
            modelSelectorBar
            Divider()
            ChatView(viewModel: viewModel, showModelPicker: $showModelPicker)
        }
        .sheet(isPresented: $showModelPicker) {
            ModelPickerView(viewModel: viewModel.modelPicker)
            #if os(iOS)
                .presentationDetents([.medium, .large])
            #endif
        }
        .sheet(isPresented: $showPermissionSheet) {
            PermissionApprovalSheet(viewModel: viewModel.permissionApproval)
        }
        .onChange(of: viewModel.permissionApproval.pendingPermission != nil) { _, h in showPermissionSheet = h }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button(action: { viewModel.clearMessages() }) {
                    Image(systemName: "trash")
                }
                .disabled(viewModel.messages.isEmpty)
            }
        }
    }

    private var modelSelectorBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "cpu").foregroundStyle(.blue)
            Text(viewModel.displayModel).font(.callout).fontWeight(.medium)
            Spacer()
            Button(action: { showModelPicker = true }) {
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.thinMaterial)
    }
}

// MARK: - Sessions

struct SessionsView: View {
    let viewModel: ChatViewModel
    var body: some View {
        Group {
            if viewModel.conversationStore.conversations.isEmpty {
                ContentUnavailableView(
                    "No Conversations",
                    systemImage: "bubble.left",
                    description: Text("Start chatting to save conversations")
                )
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

// MARK: - Tools

struct ToolsView: View {
    var body: some View {
        ContentUnavailableView(
            "Server-Side Tools",
            systemImage: "hammer",
            description: Text(
                "MCP servers, providers, and tools are configured on the ZeroClaw daemon, not in ZeroControl. Connect to an instance to interact with its tools in Chat."
            )
        )
    }
}

// MARK: - Settings

struct SettingsForm: View {
    let viewModel: ChatViewModel
    @State private var pairCode = ""
    @State private var isPairing = false

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Appearance").font(.caption).foregroundStyle(.secondary)
                    AppearancePicker(manager: viewModel.appearanceManager)
                }
            } header: { Text("Appearance") }

            Section {
                ForEach(viewModel.serverManager.servers) { s in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(s.displayName).font(.callout)
                            Text(s.url).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if viewModel.serverManager.activeServerID == s.id {
                            Circle().fill(.green).frame(width: 8, height: 8)
                        }
                    }
                }
                .onDelete { i in for idx in i {
                    viewModel.serverManager.remove(viewModel.serverManager.servers[idx])
                } }

                if !viewModel.isConnected, viewModel.serverManager.activeServer != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Pairing Code").font(.caption).foregroundStyle(.secondary)
                        Text("Get from daemon: zeroclaw gateway get-paircode --new")
                            .font(.caption2.monospaced()).foregroundStyle(.tertiary)
                        HStack {
                            TextField("6-digit code", text: $pairCode)
                                .textFieldStyle(.roundedBorder).frame(width: 120)
                            Button("Pair & Connect") {
                                isPairing = true
                                Task { await viewModel.pairAndConnect(code: pairCode)
                                    isPairing = false
                                }
                            }
                            .buttonStyle(.borderedProminent).disabled(pairCode.isEmpty || isPairing)
                            if isPairing { ProgressView().scaleEffect(0.7) }
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Servers")
                    Spacer()
                    Button(action: { viewModel.serverManager.add(ServerConnection(
                        name: "",
                        url: "http://localhost:42617"
                    )) }) {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.plain)
                }
            }

            Section {
                LabeledContent("Version", value: "0.2.0").font(.callout)
                LabeledContent("Protocol", value: "ACP v1 + JSON-RPC 2.0").font(.caption).foregroundStyle(.secondary)
            } header: { Text("About") }
        }
        .formStyle(.grouped)
    }
}

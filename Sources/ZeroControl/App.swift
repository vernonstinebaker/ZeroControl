import SwiftUI

@main
struct ZeroControlApp: App {
    @State private var chatVM = ChatViewModel(client: ACPClient())

    var body: some Scene {
        WindowGroup {
            MainView(viewModel: chatVM)
                .onAppear {
                    chatVM.appearanceManager.apply()
                    if let url = UserDefaults.standard.string(forKey: "serverURL"), !url.isEmpty {
                        chatVM.serverURL = url
                    }
                }
        }
        .defaultSize(width: 900, height: 600)
    }
}

// MARK: - Main

struct MainView: View {
    let viewModel: ChatViewModel
    @State private var selectedTab: AppTab = .servers
    @State private var showSettings = false

    enum AppTab: CaseIterable { case servers, chat
        var label: String {
            switch self { case .servers: "Servers"
            case .chat: "Chat" }
        }

        var icon: String {
            switch self { case .servers: "network"
            case .chat: "bubble.left.and.bubble.right" }
        }
    }

    var body: some View {
        Group {
            #if os(macOS)
                NavigationSplitView {
                    List(selection: $selectedTab) {
                        ForEach(AppTab.allCases, id: \.label) { t in Label(t.label, systemImage: t.icon).tag(t) }
                    }.listStyle(.sidebar).frame(minWidth: 180)
                } detail: {
                    tabContent(for: selectedTab).frame(minWidth: 500, minHeight: 400)
                }
            #else
                TabView(selection: $selectedTab) {
                    ForEach(AppTab.allCases, id: \.label) { t in
                        NavigationStack {
                            tabContent(for: t).navigationTitle(t.label).navigationBarTitleDisplayMode(.inline)
                        }
                        .tabItem { Label(t.label, systemImage: t.icon) }.tag(t)
                    }
                }.tabViewStyle(.sidebarAdaptable)
            #endif
        }
        .sheet(isPresented: $showSettings) { SettingsSheet(viewModel: viewModel) }
        .task { viewModel.loadConversations() }
    }

    @ViewBuilder
    private func tabContent(for tab: AppTab) -> some View {
        switch tab {
        case .servers: ServersView(viewModel: viewModel)
        case .chat: ChatTabView(viewModel: viewModel)
        }
    }
}

// MARK: - Servers (NullClawUI ServersView pattern)

struct ServersView: View {
    let viewModel: ChatViewModel
    @State private var showAddSheet = false
    @State private var showDetail: ServerConnection?
    @State private var discoveryModel = GatewayDiscoveryModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if viewModel.serverManager.servers.isEmpty {
                        ContentUnavailableView(
                            "No Servers",
                            systemImage: "network.slash",
                            description: Text("Add a ZeroClaw server to get started")
                        )
                    }
                    ForEach(viewModel.serverManager.servers) { server in
                        ServerCard(server: server, viewModel: viewModel, onTap: { showDetail = server })
                    }
                }.padding()
            }
            .navigationDestination(item: $showDetail) { server in
                ServerDetailView(server: server, viewModel: viewModel)
            }
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button(action: { showAddSheet = true }) { Image(systemName: "plus") }
                        .accessibilityLabel("Add Server")
                }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AddServerSheet(
                viewModel: viewModel,
                discoveryModel: discoveryModel,
                showAddSheet: $showAddSheet
            )
            .onAppear { discoveryModel.start() }
            .onDisappear { discoveryModel.stop() }
        }
    }

    @State private var newName = ""
    @State private var newURL = "http://localhost:42617"
}

// MARK: - Add Server Sheet

struct AddServerSheet: View {
    let viewModel: ChatViewModel
    let discoveryModel: GatewayDiscoveryModel
    @Binding var showAddSheet: Bool
    @State private var name = ""
    @State private var url = "http://localhost:42617"

    var body: some View {
        VStack(spacing: 12) {
            Text("Add Server").font(.title2).padding(.top)
            TextField("Name (optional)", text: $name).textFieldStyle(.roundedBorder)
                .accessibilityLabel("Server name")
            TextField("URL", text: $url).textFieldStyle(.roundedBorder)
                .accessibilityLabel("Server URL")

            if !discoveryModel.discovered.isEmpty {
                Section("Discovered on LAN") {
                    ForEach(discoveryModel.discovered) { gw in
                        HStack {
                            Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.green)
                            Text(gw.name).font(.body)
                            Spacer()
                            Button("Use") {
                                name = gw.name
                                url = gw.url
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Use discovered server \(gw.name)")
                        }
                    }
                }
                .padding(.vertical, 4)
            } else if discoveryModel.isScanning {
                HStack { Spacer(); ProgressView("Scanning..."); Spacer() }.padding(.vertical, 8)
            } else {
                Text("No ZeroClaw instances found on LAN").font(.caption).foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            }

            HStack {
                Button("Cancel") { showAddSheet = false }.buttonStyle(.bordered)
                Button("Add") {
                    viewModel.serverManager.add(ServerConnection(name: name, url: url))
                    showAddSheet = false
                }
                .buttonStyle(.borderedProminent).disabled(url.isEmpty)
            }
            .padding(.bottom)
        }
        .padding().frame(width: 380)
    }
}

struct ServerCard: View {
    let server: ServerConnection
    let viewModel: ChatViewModel
    let onTap: () -> Void
    let isActive: Bool

    init(server: ServerConnection, viewModel: ChatViewModel, onTap: @escaping () -> Void) {
        self.server = server
        self.viewModel = viewModel
        self.onTap = onTap
        isActive = viewModel.serverManager.activeServerID == server.id
    }

    var body: some View {
        Button(action: onTap) {
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(server.displayName).font(.headline)
                            Text(server.url).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Circle().fill(statusColor).frame(width: 10, height: 10)
                            .symbolEffect(
                                .pulse.wholeSymbol,
                                options: .repeat(.periodic(delay: 2)),
                                isActive: isActive && viewModel.isConnected
                            )
                    }
                    if isActive {
                        HStack(spacing: 16) {
                            StatBadge(label: "Model", value: viewModel.displayModel)
                            StatBadge(label: "Status",
                                value: viewModel.isReconnecting ? "Reconnecting" :
                                        viewModel.isConnected ? "Connected" : "Offline")
                            StatBadge(label: "Sessions", value: "\(viewModel.conversationStore.conversations.count)")
                        }.font(.caption)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(server.displayName) server")
        .accessibilityHint("Tap to view server details and management")
        .accessibilityAddTraits(.isButton)
        .contextMenu {
            Button { viewModel.selectServer(server) } label: { Label("Set Active", systemImage: "checkmark") }
            Divider()
            Button(role: .destructive) { viewModel.serverManager.remove(server) } label: { Label(
                "Delete",
                systemImage: "trash"
            ) }
        }
    }

    private var statusColor: Color {
        if isActive, viewModel.isConnected { return .green }
        if isActive { return .yellow }
        if server.authToken != nil { return .blue }
        return .gray
    }
}

struct StatBadge: View {
    let label: String
    let value: String
    var body: some View {
        VStack(spacing: 2) { Text(value).fontWeight(.semibold)
            Text(label).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Server Detail (NullClawUI GatewayDetailView pattern)

struct ServerDetailView: View {
    let server: ServerConnection
    let viewModel: ChatViewModel
    @State private var pairCode = ""
    @State private var isPairing = false
    @State private var health: HealthResponse?
    @State private var configSummary: [String: String] = [:]
    @State private var isLoadingInfo = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(server.displayName).font(.title3).fontWeight(.semibold)
                                Text(server.url).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Circle().fill(statusColor).frame(width: 12, height: 12)
                        }
                        if viewModel.serverManager.activeServerID == server.id, viewModel.isConnected {
                            LabeledContent("Model", value: viewModel.displayModel).font(.callout)
                        }
                    }
                }

                if !viewModel.isConnected || viewModel.serverManager.activeServerID != server.id {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Pairing").font(.headline)
                            Text("Run: zeroclaw gateway get-paircode --new")
                                .font(.caption.monospaced()).foregroundStyle(.secondary)
                            HStack {
                                TextField("Code", text: $pairCode).textFieldStyle(.roundedBorder).frame(width: 140)
                                    .accessibilityLabel("Pairing code")
                                Button("Pair & Connect") {
                                    isPairing = true
                                    viewModel.selectServer(server)
                                    Task { await viewModel.pairAndConnect(code: pairCode)
                                        isPairing = false
                                    }
                                }.buttonStyle(.borderedProminent).disabled(pairCode.isEmpty || isPairing)
                                .accessibilityHint("Pairs and connects to the ZeroClaw server")
                                if isPairing { ProgressView().scaleEffect(0.7) }
                            }
                        }
                    }
                }

                if viewModel.isConnected, let token = viewModel.authToken {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Server Info").font(.headline)
                            if isLoadingInfo {
                                HStack { Spacer()
                                    ProgressView("Loading...")
                                    Spacer()
                                }
                            } else {
                                ForEach(configSummary.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                                    LabeledContent(key, value: value).font(.callout)
                                }
                                if let runtime = health?.runtime?.components {
                                    ForEach(runtime.sorted(by: { $0.key < $1.key }), id: \.key) { name, comp in
                                        HStack {
                                            Circle().fill(comp.status == "ok" ? Color.green : Color.red).frame(
                                                width: 6,
                                                height: 6
                                            )
                                            Text(name).font(.caption)
                                            Spacer()
                                            Text(comp.status ?? "unknown").font(.caption2).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                if configSummary.isEmpty, health?.runtime?.components == nil {
                                    Text("No data available").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .task {
                        isLoadingInfo = true
                        let mgmt = ManagementClient(baseURL: server.url, token: token)
                        if let h = try? await mgmt.fetchHealth() { health = h }
                        if let s = try? await mgmt.fetchStatus() as? [String: [String: Any]] {
                            // Extract top-level config keys
                            for (key, value) in s {
                                if let str = value as? String { configSummary[key] = str }
                                else if
                                    let dict = value as? [String: Any],
                                    let name = dict["name"] as? String ??
                                    dict["model"] as? String { configSummary[key] = name }
                            }
                        }
                        isLoadingInfo = false
                    }
                }

                if viewModel.isConnected, let token = viewModel.authToken {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Management").font(.headline)
                            NavigationLink(destination: AgentConfigView(server: server, authToken: token)) {
                                Label("Agent Configuration", systemImage: "slider.horizontal.3")
                            }
                            NavigationLink(destination: AutonomyView(server: server, authToken: token)) {
                                Label("Autonomy & Safety", systemImage: "shield")
                            }
                            NavigationLink(destination: CronJobListView(server: server, authToken: token)) {
                                Label("Cron Jobs", systemImage: "clock.arrow.2.circlepath")
                            }
                            NavigationLink(destination: ChannelStatusListView(server: server, authToken: token)) {
                                Label("Channels", systemImage: "antenna.radiowaves.left.and.right")
                            }
                            NavigationLink(destination: MemoryListView(server: server, authToken: token)) {
                                Label("Memory", systemImage: "brain")
                            }
                            NavigationLink(destination: SessionListView(server: server, authToken: token)) {
                                Label("Sessions", systemImage: "rectangle.3.group")
                            }
                            NavigationLink(destination: ModelProviderListView(server: server, authToken: token)) {
                                Label("Models", systemImage: "cpu")
                            }
                            NavigationLink(destination: SkillBundleListView(server: server, authToken: token)) {
                                Label("Skills", systemImage: "book")
                            }
                            NavigationLink(destination: CostSummaryView(server: server, authToken: token)) {
                                Label("Cost", systemImage: "dollarsign")
                            }
                            NavigationLink(destination: DoctorView(server: server, authToken: token)) {
                                Label("Doctor", systemImage: "stethoscope")
                            }
                            NavigationLink(destination: PersonalityListView(server: server, authToken: token)) {
                                Label("Personality", systemImage: "person")
                            }
                            NavigationLink(destination: DeviceListView(server: server, authToken: token)) {
                                Label("Devices", systemImage: "ipad")
                            }
                            NavigationLink(destination: LogListView(server: server, authToken: token)) {
                                Label("Logs", systemImage: "text.alignleft")
                            }
                        }
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Actions").font(.headline)
                        Button(action: {
                            viewModel.selectServer(server)
                            if !viewModel.isConnected { Task { await viewModel.connect() } }
                        }) {
                            Label(
                                viewModel.serverManager.activeServerID == server.id ? "Active Server" : "Set as Active",
                                systemImage: viewModel.serverManager.activeServerID == server
                                    .id ? "checkmark.circle.fill" : "circle"
                            )
                        }
                        .buttonStyle(.bordered).disabled(viewModel.serverManager.activeServerID == server.id)
                        .accessibilityLabel("Set as active server")
                        if viewModel.serverManager.activeServerID == server.id, viewModel.isConnected {
                            Button(role: .destructive) { Task { await viewModel.disconnect() } } label: { Label(
                                "Disconnect",
                                systemImage: "xmark.circle"
                            ) }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Disconnect from server")
                        }
                        Button(action: {
                            Task {
                                await viewModel.startSession()
                                viewModel.conversationStore.startNew(
                                    title: "Chat with \(server.displayName)",
                                    modelName: viewModel.displayModel,
                                    serverURL: server.url
                                )
                            }
                        }) {
                            Label("New Chat Session", systemImage: "plus.bubble")
                        }.buttonStyle(.bordered)
                            .disabled(!viewModel.isConnected || viewModel.serverManager.activeServerID != server.id)
                            .accessibilityLabel("Start new chat session")
                    }
                }
            }.padding()
        }
        .navigationTitle("Server Detail")
    }

    private var statusColor: Color {
        if viewModel.serverManager.activeServerID == server.id, viewModel.isConnected { return .green }
        if viewModel.serverManager.activeServerID == server.id { return .yellow }
        return .gray
    }
}

// MARK: - Chat

struct ChatTabView: View {
    let viewModel: ChatViewModel
    @State private var showModelPicker = false
    @State private var showPermissionSheet = false
    @State private var showSessions = false
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.isConnected {
                ChatView(viewModel: viewModel, showModelPicker: $showModelPicker)
            } else {
                VStack(spacing: 16) {
                    Spacer()
                    ContentUnavailableView(
                        "Not Connected",
                        systemImage: "network.slash",
                        description: Text("Switch to the Servers tab and connect to a ZeroClaw instance")
                    )
                    Spacer()
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Menu {
                    Button(action: { showModelPicker = true }) { Label("Change Model", systemImage: "cpu") }
                    Divider()
                    Button(action: { showSessions = true }) { Label(
                        "Conversations",
                        systemImage: "list.bullet.rectangle"
                    ) }
                    Button(action: { viewModel.clearMessages() }) { Label("Clear Chat", systemImage: "trash") }
                    Divider()
                    Button(action: { showSettings = true }) { Label("Settings", systemImage: "gearshape") }
                } label: { Image(systemName: "ellipsis.circle").accessibilityLabel("Chat menu") }
                .accessibilityLabel("Chat options")
            }
        }
        .sheet(isPresented: $showModelPicker) { ModelPickerView(viewModel: viewModel.modelPicker) }
        .sheet(isPresented: $showPermissionSheet) { PermissionApprovalSheet(viewModel: viewModel.permissionApproval) }
        .sheet(isPresented: $showSessions) { SessionsSheet(viewModel: viewModel) }
        .sheet(isPresented: $showSettings) { SettingsSheet(viewModel: viewModel) }
        .onChange(of: viewModel.permissionApproval.pendingPermission != nil) { _, h in showPermissionSheet = h }
    }
}

// MARK: - Sessions Sheet

struct SessionsSheet: View {
    let viewModel: ChatViewModel
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                if viewModel.conversationStore.conversations.isEmpty {
                    ContentUnavailableView("No Conversations", systemImage: "bubble.left")
                }
                ForEach(viewModel.conversationStore.conversations) { c in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.title).font(.headline)
                        Text(c.lastPreview).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        Text(c.updatedAt, style: .relative).font(.caption2).foregroundStyle(.tertiary)
                    }.contentShape(Rectangle()).onTapGesture { viewModel.restoreConversation(c)
                        dismiss()
                    }
                }
                .onDelete { i in
                    for idx in i {
                        viewModel.deleteConversation(viewModel.conversationStore.conversations[idx])
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }
}

// MARK: - Settings Sheet

struct SettingsSheet: View {
    let viewModel: ChatViewModel
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") { AppearancePicker(manager: viewModel.appearanceManager) }
                Section {
                    ForEach(viewModel.serverManager.servers) { s in
                        HStack {
                            VStack(alignment: .leading) { Text(s.displayName).font(.callout)
                                Text(s.url).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if viewModel.serverManager.activeServerID == s.id { Circle().fill(.green).frame(
                                width: 8,
                                height: 8
                            ) }
                        }
                    }
                } header: { Text("Servers") }
                Section("About") {
                    LabeledContent("Version", value: "0.2.0").font(.callout)
                    LabeledContent("Protocol", value: "ACP v1 + JSON-RPC 2.0").font(.caption)
                        .foregroundStyle(.secondary)
                    LabeledContent("Reference", value: "NullClawUI").font(.caption).foregroundStyle(.tertiary)
                }
            }.formStyle(.grouped)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

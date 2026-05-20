import SwiftUI

@main
struct ZeroControlApp: App {
    @State private var chatVM = ChatViewModel(client: ACPClient())

    var body: some Scene {
        WindowGroup {
            MainView(viewModel: chatVM)
                .onAppear {
                    chatVM.appearanceManager.apply()
                    chatVM.serverStatusVM.startPolling(interval: 30)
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
    @State private var selectedTab: AppTab = .chat
    @State private var showSettings = false

    enum AppTab: CaseIterable { case chat, servers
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
    @State private var serverToEdit: ServerConnection?
    @State private var discoveryModel = GatewayDiscoveryModel()

    var body: some View {
        // iOS already wraps each tab in a NavigationStack inside MainView's TabView.
        // Adding another NavigationStack here would produce a nested stack, which is
        // undefined behaviour (causes navigation hangs). On macOS, NavigationSplitView
        // does not supply a stack for its detail pane, so we need one here.
        #if os(macOS)
        NavigationStack {
            serversContent
        }
        #else
        serversContent
        #endif
    }

    @ViewBuilder
    private var serversContent: some View {
        List {
            if viewModel.serverManager.servers.isEmpty {
                ContentUnavailableView(
                    "No Servers",
                    systemImage: "network.slash",
                    description: Text("Add a ZeroClaw server to get started")
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            ForEach(viewModel.serverManager.servers) { server in
                ServerCard(
                    server: server,
                    viewModel: viewModel,
                    statusVM: viewModel.serverStatusVM,
                    onTap: { showDetail = server },
                    onEdit: { serverToEdit = server }
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button { serverToEdit = server } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .tint(.blue)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        viewModel.serverManager.remove(server)
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.plain)
        .accessibilityIdentifier("servers_list")
        .navigationDestination(item: $showDetail) { server in
            ServerDetailView(server: server, viewModel: viewModel)
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button(action: { showAddSheet = true }) { Image(systemName: "plus") }
                    .accessibilityLabel("Add Server")
                    .accessibilityIdentifier("add_server_button")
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
        .sheet(item: $serverToEdit) { server in
            EditServerSheet(server: server, viewModel: viewModel)
        }
    }

    @State private var newName = ""
    @State private var newURL = "http://localhost:42617"
}

// MARK: - Edit Server Sheet

struct EditServerSheet: View {
    let server: ServerConnection
    let viewModel: ChatViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var url: String

    init(server: ServerConnection, viewModel: ChatViewModel) {
        self.server = server
        self.viewModel = viewModel
        _name = State(initialValue: server.name)
        _url = State(initialValue: server.url)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (optional)", text: $name)
                        .accessibilityLabel("Server name")
                    TextField("URL", text: $url)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        #endif
                        .autocorrectionDisabled()
                        .accessibilityLabel("Server URL")
                } header: {
                    Text("Server")
                } footer: {
                    if url != server.url {
                        Text("URL changed — saved auth token will be cleared.")
                            .foregroundStyle(.orange)
                    }
                }
                if server.authToken != nil {
                    Section("Auth Token") {
                        Button(role: .destructive) {
                            var updated = server
                            updated.authToken = nil
                            UserDefaults.standard.removeObject(forKey: "authToken_\(server.url)")
                            viewModel.serverManager.update(updated)
                            dismiss()
                        } label: {
                            Label("Clear Saved Token", systemImage: "key.slash")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Edit Server")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var updated = server
                        updated.name = name
                        if updated.url != url {
                            updated.url = url
                            updated.authToken = nil
                            UserDefaults.standard.removeObject(forKey: "authToken_\(server.url)")
                        }
                        viewModel.serverManager.update(updated)
                        dismiss()
                    }
                    .disabled(url.isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(width: 420, height: 260)
        #endif
    }
}

// MARK: - Add Server Sheet

struct AddServerSheet: View {
    let viewModel: ChatViewModel
    let discoveryModel: GatewayDiscoveryModel
    @Binding var showAddSheet: Bool
    @State private var name = ""
    @State private var url = "http://localhost:42617"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (optional)", text: $name)
                        .accessibilityLabel("Server name")
                    TextField("URL", text: $url)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        #endif
                        .autocorrectionDisabled()
                        .accessibilityLabel("Server URL")
                } header: {
                    Text("Server")
                } footer: {
                    Text("For Tailscale or remote hosts, enter the full URL manually (e.g. http://radxa:8080). Bonjour discovery only works on the local LAN.")
                }

                if discoveryModel.isScanning || !discoveryModel.discovered.isEmpty {
                    Section("Discovered on LAN") {
                        if discoveryModel.isScanning && discoveryModel.discovered.isEmpty {
                            HStack {
                                ProgressView().padding(.trailing, 8)
                                Text("Scanning…").foregroundStyle(.secondary)
                            }
                        }
                        ForEach(discoveryModel.discovered) { gw in
                            HStack {
                                Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.green)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(gw.name).font(.callout)
                                    Text(gw.url).font(.caption.monospaced()).foregroundStyle(.secondary)
                                }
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
                } else {
                    Section {
                        Label("No ZeroClaw instances found on LAN", systemImage: "antenna.radiowaves.left.and.right.slash")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Add Server")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showAddSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        viewModel.serverManager.add(ServerConnection(name: name, url: url))
                        showAddSheet = false
                    }
                    .disabled(url.isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(width: 420, height: 380)
        #endif
    }
}

struct ServerCard: View {
    let server: ServerConnection
    let viewModel: ChatViewModel
    let statusVM: ServerStatusViewModel
    let onTap: () -> Void
    let onEdit: () -> Void
    let isActive: Bool
    @State private var showDeleteConfirmation = false

    init(server: ServerConnection, viewModel: ChatViewModel, statusVM: ServerStatusViewModel, onTap: @escaping () -> Void, onEdit: @escaping () -> Void) {
        self.server = server
        self.viewModel = viewModel
        self.statusVM = statusVM
        self.onTap = onTap
        self.onEdit = onEdit
        isActive = viewModel.serverManager.activeServerID == server.id
    }

    /// Token for this server — canonical first, UserDefaults migration fallback.
    private var effectiveToken: String? {
        server.authToken ?? UserDefaults.standard.string(forKey: "authToken_\(server.url)")
    }

    var body: some View {
        Button(action: onTap) {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(server.displayName).font(.headline)
                            Text(server.url)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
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
                        HStack(spacing: 8) {
                            Text(viewModel.isReconnecting ? "Reconnecting…" :
                                 viewModel.isConnected ? "Connected" : "Offline")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(viewModel.isConnected ? .green : .secondary)
                            if viewModel.isConnected, !viewModel.displayModel.isEmpty {
                                Text("·").foregroundStyle(.tertiary).font(.caption)
                                Text(viewModel.displayModel)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    } else if let health = statusVM.statuses[server.id], health != .unknown {
                        Text(health.label)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(healthLabelColor(health))
                    }
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.card, style: .continuous)
                    .strokeBorder(
                        isActive ? Color.accentColor.opacity(0.4) : Color.primary.opacity(0.06),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(server.displayName) server")
        .accessibilityHint("Tap to view server details and management")
        .accessibilityAddTraits(.isButton)
        .contextMenu {
            Button { onEdit() } label: { Label("Edit", systemImage: "pencil") }
            Button { viewModel.selectServer(server) } label: { Label("Connect Chat", systemImage: "checkmark") }
            Divider()
            Button(role: .destructive) { showDeleteConfirmation = true } label: {
                Label("Remove", systemImage: "trash")
            }
        }
        .alert("Remove \(server.displayName)?", isPresented: $showDeleteConfirmation) {
            if server.createdByApp {
                Button("Stop & Remove", role: .destructive) { viewModel.serverManager.remove(server) }
                Button("Remove Only", role: .destructive) { viewModel.serverManager.remove(server) }
            } else {
                Button("Remove", role: .destructive) { viewModel.serverManager.remove(server) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if server.createdByApp {
                Text("Stop the ZeroClaw process and remove, or remove from ZeroControl only.")
            } else {
                Text("Removes this server from ZeroControl. The ZeroClaw process will continue running.")
            }
        }
    }

    private var statusColor: Color {
        if isActive, viewModel.isConnected { return .green }
        if isActive { return .yellow }
        switch statusVM.statuses[server.id] {
        case .healthy:              return .green
        case .degraded:             return .orange
        case .offline:              return .red
        case .unknown, .none:       return effectiveToken != nil ? .blue : .gray
        }
    }

    private func healthLabelColor(_ status: ServerHealthStatus) -> Color {
        switch status {
        case .healthy:  return .green
        case .degraded: return .orange
        case .offline:  return .secondary
        case .unknown:  return .secondary
        }
    }
}

// MARK: - Server Detail (NullClawUI GatewayDetailView pattern)

struct ServerDetailView: View {
    let server: ServerConnection
    let viewModel: ChatViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var pairCode = ""
    @State private var isPairing = false
    @State private var health: HealthResponse?
    @State private var status: StatusResponse?
    @State private var isLoadingInfo = false
    @State private var infoError: String?
    @State private var showDeleteConfirmation = false

    /// Resolves the auth token for this server: canonical `server.authToken` first,
    /// then UserDefaults fallback for users who paired before the token-persistence fix.
    private var effectiveToken: String? {
        server.authToken ?? UserDefaults.standard.string(forKey: "authToken_\(server.url)")
    }

    /// Token to use with ManagementClient. Non-nil when we can actually talk to the server:
    /// either we have a real auth token, or the server reports `require_pairing: false`.
    private var managementToken: String? {
        if let t = effectiveToken { return t }
        if health?.requirePairing == false { return "" }
        return nil
    }

    var body: some View {
        Form {
            // ── Server Header ─────────────────────────────────────
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(server.displayName)
                            .font(.title3)
                            .fontWeight(.semibold)
                        Text(server.url)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Circle()
                        .fill(statusColor)
                        .frame(width: 12, height: 12)
                }
                if viewModel.serverManager.activeServerID == server.id, viewModel.isConnected {
                    LabeledContent("Model", value: viewModel.displayModel).font(.callout)
                }
            }

            // ── Pairing ───────────────────────────────────────────
            if managementToken == nil {
                Section("Pairing") {
                    Text("Run: zeroclaw gateway get-paircode --new")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    Text("Leave blank to connect directly when pairing is disabled.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    HStack {
                        TextField("Code", text: $pairCode)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 140)
                            .accessibilityLabel("Pairing code")
                        Button(pairCode.isEmpty ? "Connect" : "Pair & Connect") {
                            isPairing = true
                            viewModel.selectServer(server)
                            Task {
                                await viewModel.pairAndConnect(code: pairCode)
                                isPairing = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isPairing)
                        .accessibilityHint("Pairs and connects to the ZeroClaw server")
                        if isPairing { ProgressView().scaleEffect(0.7) }
                    }
                }
            }

            // ── Server Info ───────────────────────────────────────
            if let token = managementToken {
                Section("Server Info") {
                    if isLoadingInfo {
                        HStack { Spacer(); ProgressView(); Spacer() }
                    } else if health != nil || status != nil {
                        if let version = status?.version {
                            LabeledContent("Version", value: version).font(.callout)
                        }
                        if let model = status?.model {
                            LabeledContent("Model", value: model).font(.callout)
                        }
                        if let provider = status?.provider, !provider.isEmpty {
                            LabeledContent("Provider", value: provider).font(.callout)
                        }
                        if let components = health?.runtime?.components {
                            ForEach(components.sorted(by: { $0.key < $1.key }), id: \.key) { name, comp in
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(comp.status == "ok" ? Color.green : Color.red)
                                        .frame(width: 7, height: 7)
                                    Text(name).font(.callout)
                                    Spacer()
                                    Text(comp.status ?? "unknown")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    } else {
                        if let err = infoError {
                            Label(err, systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.red)
                        } else {
                            Text("No data available").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            // ── Management ────────────────────────────────────────
            if let token = managementToken {
                Section("Management") {
                    NavigationLink(destination: AgentConfigView(server: server, authToken: token)) {
                        settingsRow("Agent Configuration", icon: "slider.horizontal.3", color: .blue)
                    }
                    .accessibilityIdentifier("nav_agent_config")
                    NavigationLink(destination: AutonomyView(server: server, authToken: token)) {
                        settingsRow("Autonomy & Safety", icon: "shield", color: .orange)
                    }
                    .accessibilityIdentifier("nav_autonomy")
                    NavigationLink(destination: CronJobListView(server: server, authToken: token)) {
                        settingsRow("Cron Jobs", icon: "clock.arrow.2.circlepath", color: .purple)
                    }
                    .accessibilityIdentifier("nav_cron_jobs")
                    NavigationLink(destination: ChannelStatusListView(server: server, authToken: token)) {
                        settingsRow("Channels", icon: "antenna.radiowaves.left.and.right", color: .green)
                    }
                    .accessibilityIdentifier("nav_channels")
                    NavigationLink(destination: MemoryListView(server: server, authToken: token)) {
                        settingsRow("Memory", icon: "brain", color: .pink)
                    }
                    .accessibilityIdentifier("nav_memory")
                    NavigationLink(destination: SessionListView(server: server, authToken: token)) {
                        settingsRow("Sessions", icon: "rectangle.3.group", color: .cyan)
                    }
                    .accessibilityIdentifier("nav_sessions")
                    NavigationLink(destination: ModelProviderListView(server: server, authToken: token)) {
                        settingsRow("Models", icon: "cpu", color: .teal)
                    }
                    .accessibilityIdentifier("nav_models")
                    NavigationLink(destination: SkillBundleListView(server: server, authToken: token)) {
                        settingsRow("Skills", icon: "book.closed", color: .brown)
                    }
                    .accessibilityIdentifier("nav_skills")
                }
                Section("System") {
                    NavigationLink(destination: CostSummaryView(server: server, authToken: token)) {
                        settingsRow("Cost & Usage", icon: "banknote", color: .mint)
                    }
                    .accessibilityIdentifier("nav_cost")
                    NavigationLink(destination: DoctorView(server: server, authToken: token)) {
                        settingsRow("Diagnostics", icon: "stethoscope", color: .red)
                    }
                    .accessibilityIdentifier("nav_doctor")
                    NavigationLink(destination: PersonalityListView(server: server, authToken: token)) {
                        settingsRow("Personality", icon: "person.text.rectangle", color: .indigo)
                    }
                    .accessibilityIdentifier("nav_personality")
                    NavigationLink(destination: DeviceListView(server: server, authToken: token)) {
                        settingsRow("Devices", icon: "ipad", color: .blue)
                    }
                    .accessibilityIdentifier("nav_devices")
                    NavigationLink(destination: LogListView(server: server, authToken: token)) {
                        settingsRow("Logs", icon: "text.alignleft", color: .gray)
                    }
                    .accessibilityIdentifier("nav_logs")
                }
            }

            // ── Actions ───────────────────────────────────────────
            Section {
                Button(action: {
                    viewModel.selectServer(server)
                    if !viewModel.isConnected { Task { await viewModel.connect() } }
                }) {
                    settingsRow(
                        viewModel.serverManager.activeServerID == server.id
                            ? "Chat Server" : "Connect Chat",
                        icon: viewModel.serverManager.activeServerID == server.id
                            ? "checkmark.circle.fill" : "circle",
                        color: .green
                    )
                }
                .buttonStyle(.plain)
                .disabled(viewModel.serverManager.activeServerID == server.id)
                .accessibilityLabel("Connect chat to this server")
                if viewModel.serverManager.activeServerID == server.id, viewModel.isConnected {
                    Button(role: .destructive) {
                        Task { await viewModel.disconnect() }
                    } label: {
                        settingsRow("Disconnect", icon: "xmark.circle", color: .red)
                    }
                    .buttonStyle(.plain)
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
                    settingsRow("New Chat Session", icon: "plus.bubble", color: .blue)
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.isConnected || viewModel.serverManager.activeServerID != server.id)
                .accessibilityLabel("Start new chat session")
                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    settingsRow("Remove Server", icon: "trash", color: .red)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove server from ZeroControl")
            }
        }
        .formStyle(.grouped)
        .navigationTitle(server.displayName)
        .task {
            guard health == nil, status == nil else { return }
            isLoadingInfo = true
            infoError = nil
            let probeToken = effectiveToken ?? ""
            let mgmt = ManagementClient(baseURL: server.url, token: probeToken)
            async let h = mgmt.fetchHealth()
            async let s = mgmt.getApiStatus()
            var firstError: Error?
            do { health = try await h } catch { firstError = error }
            do { status = try await s } catch { if firstError == nil { firstError = error } }
            if health == nil, status == nil, let err = firstError {
                infoError = err.localizedDescription
            }
            isLoadingInfo = false
        }
        .alert("Remove \(server.displayName)?", isPresented: $showDeleteConfirmation) {
            if server.createdByApp {
                Button("Stop & Remove", role: .destructive) {
                    viewModel.serverManager.remove(server)
                    dismiss()
                }
                Button("Remove Only", role: .destructive) {
                    viewModel.serverManager.remove(server)
                    dismiss()
                }
            } else {
                Button("Remove", role: .destructive) {
                    viewModel.serverManager.remove(server)
                    dismiss()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if server.createdByApp {
                Text("Stop the ZeroClaw process and remove, or remove from ZeroControl only (process keeps running).")
            } else {
                Text("Removes this server from ZeroControl. The ZeroClaw process will continue running.")
            }
        }
    }

    private func settingsRow(_ title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            SettingsIcon(systemImage: icon, color: color)
            Text(title)
        }
    }

    private var statusColor: Color {
        if viewModel.serverManager.activeServerID == server.id, viewModel.isConnected { return .green }
        if viewModel.serverManager.activeServerID == server.id { return .yellow }
        if effectiveToken != nil { return .blue }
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
            // Server selector — leading toolbar item matching NullClawUI's target indicator
            if !viewModel.serverManager.servers.isEmpty {
                ToolbarItem(placement: .navigation) {
                    Menu {
                        ForEach(viewModel.serverManager.servers) { server in
                            Button {
                                viewModel.selectServer(server)
                            } label: {
                                if viewModel.serverManager.activeServerID == server.id {
                                    Label(server.displayName, systemImage: "checkmark")
                                } else {
                                    Text(server.displayName)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text(
                                viewModel.serverManager.activeServer?.displayName ?? "No Server"
                            )
                            .font(.callout)
                            .foregroundStyle(
                                viewModel.serverManager.activeServer == nil
                                    ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary)
                            )
                            Image(systemName: "chevron.up.chevron.down")
                                .imageScale(.small)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityLabel("Select chat target server")
                }
            }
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

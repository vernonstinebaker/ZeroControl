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
                }
        }
        .defaultSize(width: 900, height: 600)
        #if os(macOS)
            .windowToolbarStyle(.unified(showsTitle: false))
        #endif
    }
}

// MARK: - Main

// MARK: - Sidebar / tab selection

/// Unified selection state — matches NullClawUI's SidebarSelection exactly.
enum SidebarSelection: Hashable {
    case chat
    case dashboard
    case server(String)
}

/// iPhone tab identifiers (Servers first, Chat second — NullClawUI order).
enum AppTab: Hashable {
    case servers
    case chat
}

struct MainView: View {
    let viewModel: ChatViewModel
    /// macOS NavigationSplitView sidebar selection.
    @State private var sidebarSelection: SidebarSelection = .chat
    /// iPhone TabView selection.
    @State private var selectedTab: AppTab = .servers
    @State private var showAddServerSheet = false
    @State private var serverToEdit: ServerConnection?

    var body: some View {
        Group {
            #if os(macOS)
                NavigationSplitView {
                    List(selection: $sidebarSelection) {
                        Section {
                            NavigationLink(value: SidebarSelection.chat) {
                                Label("Chat", systemImage: "bubble.left.and.bubble.right.fill")
                            }
                            NavigationLink(value: SidebarSelection.dashboard) {
                                Label("Dashboard", systemImage: "rectangle.grid.2x2.fill")
                            }
                        }
                        Section("Servers") {
                            ForEach(viewModel.serverManager.servers) { server in
                                NavigationLink(value: SidebarSelection.server(server.id)) {
                                    SidebarServerRow(
                                        server: server,
                                        health: viewModel.serverStatusVM.summary(for: server).health
                                    )
                                }
                                .contextMenu {
                                    Button {
                                        serverToEdit = server
                                    } label: {
                                        Label("Edit", systemImage: "pencil")
                                    }

                                    Button(role: .destructive) {
                                        if sidebarSelection == .server(server.id) {
                                            sidebarSelection = .chat
                                        }
                                        viewModel.removeServer(server)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                    .contextMenu {
                        Button {
                            showAddServerSheet = true
                        } label: {
                            Label("Add Server", systemImage: "plus")
                        }
                    }
                    .listStyle(.sidebar)
                    .navigationSplitViewColumnWidth(min: 180, ideal: 250, max: 280)
                } detail: {
                    switch sidebarSelection {
                    case .chat:
                        ChatTabView(viewModel: viewModel)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .dashboard:
                        NavigationStack {
                            DashboardView(
                                viewModel: viewModel,
                                onOpenServer: { server in
                                    sidebarSelection = .server(server.id)
                                },
                                onEditServer: { server in
                                    serverToEdit = server
                                },
                                onAddServer: {
                                    showAddServerSheet = true
                                }
                            )
                            #if os(macOS)
                            .toolbarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(placement: .principal) {
                                    Text("Dashboard")
                                        .font(.headline)
                                        .foregroundStyle(.secondary)
                                }
                                ToolbarItem(placement: .primaryAction) {
                                    Button(action: { showAddServerSheet = true }) {
                                        Image(systemName: "plus")
                                    }
                                    .accessibilityLabel("Add Server")
                                }
                            }
                            #endif
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case let .server(serverID):
                        if let server = viewModel.serverManager.servers.first(where: { $0.id == serverID }) {
                            NavigationStack {
                                ServerDetailView(server: server, viewModel: viewModel)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            ChatTabView(viewModel: viewModel)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .navigationSplitViewStyle(.balanced)
            #else
                // iPhone: Servers (1st), Chat (2nd) — matches NullClawUI iphoneBody order.
                TabView(selection: $selectedTab) {
                    Tab("Servers", systemImage: "server.rack", value: AppTab.servers) {
                        NavigationStack {
                            ServersView(viewModel: viewModel)
                                .navigationTitle("Servers")
                        }
                    }
                    Tab("Chat", systemImage: "bubble.left.and.bubble.right.fill", value: AppTab.chat) {
                        ChatTabView(viewModel: viewModel)
                    }
                }
            #endif
        }
        .task {
            viewModel.loadConversations()
            viewModel.restoreSelectedChatServerIfNeeded()
        }
        .sheet(isPresented: $showAddServerSheet) {
            AddServerSheet(
                viewModel: viewModel,
                showAddSheet: $showAddServerSheet
            )
        }
        .sheet(item: $serverToEdit) { server in
            EditServerSheet(server: server, viewModel: viewModel)
        }
    }
}

// MARK: - Servers (NullClawUI ServersView pattern)

struct ServersView: View {
    let viewModel: ChatViewModel
    @State private var showAddSheet = false
    @State private var showDetail: ServerConnection?
    @State private var serverToEdit: ServerConnection?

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

    private var serversContent: some View {
        Group {
            if viewModel.serverManager.servers.isEmpty {
                ContentUnavailableView(
                    "No Servers",
                    systemImage: "network.slash",
                    description: Text("Add a ZeroClaw server to get started")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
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
                                viewModel.removeServer(server)
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                showAddSheet: $showAddSheet
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: .zeroControlShowAddServerSheet)) { _ in
            showAddSheet = true
        }
        .sheet(item: $serverToEdit) { server in
            EditServerSheet(server: server, viewModel: viewModel)
        }
    }

    @State private var newName = ""
    @State private var newURL = "http://localhost:42617"
}

struct SidebarServerRow: View {
    let server: ServerConnection
    let health: ServerHealthStatus

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: "server.rack")
                .foregroundStyle(.secondary)
            Text(server.displayName)
                .lineLimit(1)
            Spacer(minLength: DesignTokens.Spacing.sm)
            Circle()
                .fill(healthTint)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
        }
    }

    private var healthTint: Color {
        switch health {
        case .healthy:
            .green
        case .degraded:
            .yellow
        case .offline:
            .red
        case .unknown:
            .secondary.opacity(0.45)
        }
    }
}

struct DashboardView: View {
    let viewModel: ChatViewModel
    let onOpenServer: (ServerConnection) -> Void
    let onEditServer: (ServerConnection) -> Void
    let onAddServer: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                dashboardHeader

                if viewModel.serverManager.servers.isEmpty {
                    ContentUnavailableView(
                        "No Servers",
                        systemImage: "server.rack",
                        description: Text("Add a ZeroClaw server to start monitoring and managing it.")
                    )
                    .frame(maxWidth: .infinity, minHeight: 320)
                } else {
                    fleetSummary
                    LazyVStack(spacing: DesignTokens.Spacing.md) {
                        ForEach(viewModel.serverManager.servers) { server in
                            DashboardServerCard(
                                server: server,
                                summary: viewModel.serverStatusVM.summary(for: server),
                                isSelectedForChat: viewModel.serverManager.selectedChatServerID == server.id,
                                onOpen: { onOpenServer(server) },
                                onEdit: { onEditServer(server) },
                                onSelectForChat: { viewModel.selectServer(server) }
                            )
                        }
                    }
                }
            }
            .padding(DesignTokens.Spacing.lg)
        }
        .background(.windowBackground)
        .navigationTitle("Dashboard")
        .refreshable {
            await viewModel.serverStatusVM.pollAll()
        }
    }

    private var dashboardHeader: some View {
        GlassCard {
            HStack(alignment: .top, spacing: DesignTokens.Spacing.lg) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Text("ZeroClaw Fleet")
                        .font(.title2.weight(.semibold))
                    Text("Live health, runtime, and management surface for every configured server.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: DesignTokens.Spacing.xs) {
                    Text("\(viewModel.serverManager.servers.count)")
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                    Text(viewModel.serverManager.servers.count == 1 ? "Configured Server" : "Configured Servers")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var fleetSummary: some View {
        let summaries = viewModel.serverManager.servers.compactMap { viewModel.serverStatusVM.summary(for: $0) }
        let totalChannels = summaries.compactMap(\.channelCount).reduce(0, +)
        let totalSessions = summaries.compactMap(\.sessionCount).reduce(0, +)
        let totalCron = summaries.compactMap(\.cronJobCount).reduce(0, +)
        let totalSkills = summaries.compactMap(\.skillBundleCount).reduce(0, +)
        let healthy = summaries.filter(\.health.isHealthy).count
        let degraded = summaries.count(where: { if case .degraded = $0.health { true } else { false } })
        let offline = summaries.count(where: { if case .offline = $0.health { true } else { false } })
        let versions = Set(summaries.compactMap(\.version)).sorted()

        return GlassCard {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                Text("Fleet Summary")
                    .font(.headline.weight(.semibold))
                HStack(spacing: DesignTokens.Spacing.sm) {
                    DashboardMetricTile(title: "Channels", value: "\(totalChannels)")
                    DashboardMetricTile(title: "Sessions", value: "\(totalSessions)")
                    DashboardMetricTile(title: "Cron Jobs", value: "\(totalCron)")
                    DashboardMetricTile(title: "Skills", value: "\(totalSkills)")
                }
                HStack(spacing: DesignTokens.Spacing.sm) {
                    HStack(spacing: 4) {
                        Circle().fill(.green).frame(width: 8, height: 8)
                        Text("\(healthy)").font(.callout.monospacedDigit().weight(.medium))
                        Text("Healthy").font(.caption).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 4) {
                        Circle().fill(.orange).frame(width: 8, height: 8)
                        Text("\(degraded)").font(.callout.monospacedDigit().weight(.medium))
                        Text("Degraded").font(.caption).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 4) {
                        Circle().fill(.red).frame(width: 8, height: 8)
                        Text("\(offline)").font(.callout.monospacedDigit().weight(.medium))
                        Text("Offline").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !versions.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "tag").font(.caption).foregroundStyle(.tertiary)
                        Text(versions.joined(separator: ", "))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct DashboardServerCard: View {
    let server: ServerConnection
    let summary: ServerDashboardSummary
    let isSelectedForChat: Bool
    let onOpen: () -> Void
    let onEdit: () -> Void
    let onSelectForChat: () -> Void

    var body: some View {
        Button(action: onOpen) {
            GlassCard {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
                    HStack(alignment: .top, spacing: DesignTokens.Spacing.md) {
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                            Text(server.displayName)
                                .font(.headline)
                            Text(server.url)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: DesignTokens.Spacing.xs) {
                            DashboardStoplight(health: summary.health)
                            if isSelectedForChat {
                                Text("Chat Target")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }

                    HStack(spacing: DesignTokens.Spacing.sm) {
                        DashboardKeyValue(label: "Version", value: summary.version ?? "Unavailable")
                        DashboardKeyValue(label: "Provider", value: summary.provider ?? "Unknown")
                        DashboardKeyValue(label: "Model", value: summary.model ?? "Unknown")
                    }

                    HStack(spacing: DesignTokens.Spacing.sm) {
                        DashboardMetricTile(title: "Channels", value: countLabel(summary.channelCount))
                        DashboardMetricTile(title: "Sessions", value: countLabel(summary.sessionCount))
                        DashboardMetricTile(title: "Cron", value: countLabel(summary.cronJobCount))
                        DashboardMetricTile(title: "Skills", value: countLabel(summary.skillBundleCount))
                    }

                    if !summary.components.isEmpty {
                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                            Text("Runtime")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 130), spacing: DesignTokens.Spacing.sm)],
                                alignment: .leading,
                                spacing: DesignTokens.Spacing.sm
                            ) {
                                ForEach(summary.components.prefix(6)) { component in
                                    DashboardComponentTile(component: component)
                                }
                            }
                        }
                    }

                    HStack {
                        Text(pairingText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let checked = summary.lastChecked {
                            Text("Updated \(checked.formatted(.relative(presentation: .named)))")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(action: onOpen) {
                Label("Open", systemImage: "arrow.right.circle")
            }
            Button(action: onSelectForChat) {
                Label("Chat Here", systemImage: "bubble.left.and.bubble.right")
            }
            Button(action: onEdit) {
                Label("Edit", systemImage: "pencil")
            }
        }
    }

    private var pairingText: String {
        if summary.requirePairing == false {
            return "Direct connect enabled"
        }
        if summary.paired == true {
            return "Paired"
        }
        if summary.requirePairing == true {
            return "Pairing required"
        }
        return "Pairing state unknown"
    }

    private func countLabel(_ count: Int?) -> String {
        if let count {
            return String(count)
        }
        return "-"
    }
}

struct DashboardStoplight: View {
    let health: ServerHealthStatus

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color.red.opacity(activeIndex == 0 ? 1 : 0.18))
                .frame(width: 8, height: 8)
            Circle()
                .fill(Color.yellow.opacity(activeIndex == 1 ? 1 : 0.18))
                .frame(width: 8, height: 8)
            Circle()
                .fill(Color.green.opacity(activeIndex == 2 ? 1 : 0.18))
                .frame(width: 8, height: 8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.04), in: Capsule())
    }

    private var activeIndex: Int {
        switch health {
        case .healthy:
            2
        case .degraded:
            1
        case .offline:
            0
        case .unknown:
            -1
        }
    }
}

struct DashboardKeyValue: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DashboardMetricTile: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.sm)
        .background(Color.black.opacity(0.04), in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.button))
    }
}

struct DashboardComponentTile: View {
    let component: ServerRuntimeComponentSummary

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(component.name)
                .font(.caption.weight(.medium))
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
        .padding(.horizontal, DesignTokens.Spacing.sm)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.04), in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.button))
    }

    private var color: Color {
        component.status == "ok" ? .green : .yellow
    }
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
                    Text(
                        "Enter the full ZeroClaw URL manually (for example, http://radxa:8080 or your Tailscale address)."
                    )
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
                            let server = ServerConnection(name: name, url: url)
                            viewModel.addServer(server)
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
    let isSelectedForChat: Bool
    @State private var showDeleteConfirmation = false

    init(
        server: ServerConnection,
        viewModel: ChatViewModel,
        statusVM: ServerStatusViewModel,
        onTap: @escaping () -> Void,
        onEdit: @escaping () -> Void
    ) {
        self.server = server
        self.viewModel = viewModel
        self.statusVM = statusVM
        self.onTap = onTap
        self.onEdit = onEdit
        isSelectedForChat = viewModel.serverManager.selectedChatServerID == server.id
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
                                isActive: isSelectedForChat && viewModel.isConnected
                            )
                    }
                    if isSelectedForChat {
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
                        isSelectedForChat ? Color.accentColor.opacity(0.4) : Color.primary.opacity(0.06),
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
            Button { viewModel.selectServer(server) } label: { Label("Chat Here", systemImage: "checkmark") }
            Divider()
            Button(role: .destructive) { showDeleteConfirmation = true } label: {
                Label("Remove", systemImage: "trash")
            }
        }
        .alert("Remove \(server.displayName)?", isPresented: $showDeleteConfirmation) {
            if server.createdByApp {
                Button("Stop & Remove", role: .destructive) { viewModel.removeServer(server) }
                Button("Remove Only", role: .destructive) { viewModel.removeServer(server) }
            } else {
                Button("Remove", role: .destructive) { viewModel.removeServer(server) }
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
        if isSelectedForChat, viewModel.isConnected { return .green }
        if isSelectedForChat { return .yellow }
        switch statusVM.statuses[server.id] {
        case .healthy: return .green
        case .degraded: return .orange
        case .offline: return .red
        case .unknown, .none: return effectiveToken != nil ? .blue : .gray
        }
    }

    private func healthLabelColor(_ status: ServerHealthStatus) -> Color {
        switch status {
        case .healthy: .green
        case .degraded: .orange
        case .offline: .secondary
        case .unknown: .secondary
        }
    }
}

// MARK: - Server Detail (NullClawUI GatewayDetailView pattern)

struct ServerDetailView: View {
    let server: ServerConnection
    let viewModel: ChatViewModel

    /// Value type used for modern NavigationLink(value:) + .navigationDestination
    /// in the Management and System sections. Keeps the legacy destination:
    /// pattern from polluting the view while still supporting the existing
    /// accessibility identifiers used by UI tests.
    private enum ServerManagementDestination: Hashable {
        case agentConfig
        case autonomy
        case cronJobs
        case channels
        case memory
        case sessions
        case models
        case skills
        case cost
        case doctor
        case personality
        case devices
        case logs
        case tools
        case configExplorer
    }

    @Environment(\.dismiss) private var dismiss
    @State private var pairCode = ""
    @State private var isPairing = false
    @State private var health: HealthResponse?
    @State private var status: StatusResponse?
    @State private var isLoadingInfo = false
    @State private var infoError: String?
    @State private var showDeleteConfirmation = false
    @State private var adminError: String?
    @State private var adminResult: String?

    /// ManagementClient for this server.
    private var client: ManagementClient {
        ManagementClient(baseURL: server.url, token: managementToken ?? "")
    }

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
                if viewModel.serverManager.selectedChatServerID == server.id, viewModel.isConnected {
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
                            viewModel.prepareServer(server)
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
            if managementToken != nil {
                Section("Server Info") {
                    if isLoadingInfo {
                        HStack { Spacer()
                            ProgressView()
                            Spacer()
                        }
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
                    NavigationLink(value: ServerManagementDestination.agentConfig) {
                        settingsRow("Agent Configuration", icon: "slider.horizontal.3", color: .blue)
                    }
                    .accessibilityIdentifier("nav_agent_config")
                    NavigationLink(value: ServerManagementDestination.autonomy) {
                        settingsRow("Autonomy & Safety", icon: "shield", color: .orange)
                    }
                    .accessibilityIdentifier("nav_autonomy")
                    NavigationLink(value: ServerManagementDestination.cronJobs) {
                        settingsRow("Cron Jobs", icon: "clock.arrow.2.circlepath", color: .purple)
                    }
                    .accessibilityIdentifier("nav_cron_jobs")
                    NavigationLink(value: ServerManagementDestination.channels) {
                        settingsRow("Channels", icon: "antenna.radiowaves.left.and.right", color: .green)
                    }
                    .accessibilityIdentifier("nav_channels")
                    NavigationLink(value: ServerManagementDestination.memory) {
                        settingsRow("Memory", icon: "brain", color: .pink)
                    }
                    .accessibilityIdentifier("nav_memory")
                    NavigationLink(value: ServerManagementDestination.sessions) {
                        settingsRow("Sessions", icon: "rectangle.3.group", color: .cyan)
                    }
                    .accessibilityIdentifier("nav_sessions")
                    NavigationLink(value: ServerManagementDestination.models) {
                        settingsRow("Models", icon: "cpu", color: .teal)
                    }
                    .accessibilityIdentifier("nav_models")
                    NavigationLink(value: ServerManagementDestination.skills) {
                        settingsRow("Skills", icon: "book.closed", color: .brown)
                    }
                    .accessibilityIdentifier("nav_skills")
                    NavigationLink(value: ServerManagementDestination.tools) {
                        settingsRow("Tool Catalog", icon: "wrench.adjustable", color: .gray)
                    }
                    .accessibilityIdentifier("nav_tools")
                }
                Section("System") {
                    NavigationLink(value: ServerManagementDestination.cost) {
                        settingsRow("Cost & Usage", icon: "banknote", color: .mint)
                    }
                    .accessibilityIdentifier("nav_cost")
                    NavigationLink(value: ServerManagementDestination.doctor) {
                        settingsRow("Diagnostics", icon: "stethoscope", color: .red)
                    }
                    .accessibilityIdentifier("nav_doctor")
                    NavigationLink(value: ServerManagementDestination.personality) {
                        settingsRow("Personality", icon: "person.text.rectangle", color: .indigo)
                    }
                    .accessibilityIdentifier("nav_personality")
                    NavigationLink(value: ServerManagementDestination.devices) {
                        settingsRow("Devices", icon: "ipad", color: .blue)
                    }
                    .accessibilityIdentifier("nav_devices")
                    NavigationLink(value: ServerManagementDestination.logs) {
                        settingsRow("Logs", icon: "text.alignleft", color: .gray)
                    }
                    .accessibilityIdentifier("nav_logs")
                    NavigationLink(value: ServerManagementDestination.configExplorer) {
                        settingsRow("Config Explorer", icon: "list.bullet.rectangle", color: .gray)
                    }
                    .accessibilityIdentifier("nav_config_explorer")
                }
            }

            // ── Actions ───────────────────────────────────────────
            // NOTE: Chat server selection lives in the Chat tab's server picker (toolbar menu).
            // "Chat Server" and "New Chat Session" rows are intentionally absent — matches NullClawUI.
            if managementToken != nil {
                Section("Admin") {
                    Button {
                        Task { await performAdmin("Restart Daemon", action: { try await client.restartDaemon() }) }
                    } label: {
                        settingsRow("Restart Daemon", icon: "restart.circle", color: .orange)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("nav_admin_restart")
                    Button {
                        Task { await performAdmin("Shutdown Daemon", action: { try await client.shutdownDaemon() }) }
                    } label: {
                        settingsRow("Shutdown Daemon", icon: "power.circle", color: .red)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("nav_admin_shutdown")
                }
                if let err = adminError {
                    Section {
                        Label(err, systemImage: "exclamationmark.triangle").foregroundStyle(.red).font(.caption)
                    }
                }
                if let result = adminResult {
                    Section {
                        Label(result, systemImage: "checkmark.circle").foregroundStyle(.green).font(.caption)
                    }
                }
            }
            Section {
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
        .navigationDestination(for: ServerManagementDestination.self) { destination in
            switch destination {
            // Management
            case .agentConfig:
                if let t = managementToken {
                    AgentConfigView(server: server, authToken: t)
                }
            case .autonomy:
                if let t = managementToken {
                    AutonomyView(server: server, authToken: t)
                }
            case .cronJobs:
                if let t = managementToken {
                    CronJobListView(server: server, authToken: t)
                }
            case .channels:
                if let t = managementToken {
                    ChannelStatusListView(server: server, authToken: t)
                }
            case .memory:
                if let t = managementToken {
                    MemoryListView(server: server, authToken: t)
                }
            case .sessions:
                if let t = managementToken {
                    SessionListView(server: server, authToken: t)
                }
            case .models:
                if let t = managementToken {
                    ModelProviderListView(server: server, authToken: t)
                }
            case .skills:
                if let t = managementToken {
                    SkillBundleListView(server: server, authToken: t)
                }
            case .tools:
                if let t = managementToken {
                    ToolCatalogView(server: server, authToken: t)
                }
            // System
            case .cost:
                if let t = managementToken {
                    CostSummaryView(server: server, authToken: t)
                }
            case .doctor:
                if let t = managementToken {
                    DoctorView(server: server, authToken: t)
                }
            case .personality:
                if let t = managementToken {
                    PersonalityListView(server: server, authToken: t)
                }
            case .devices:
                if let t = managementToken {
                    DeviceListView(server: server, authToken: t)
                }
            case .logs:
                if let t = managementToken {
                    LogListView(server: server, authToken: t)
                }
            case .configExplorer:
                if let t = managementToken {
                    ConfigExplorerView(server: server, authToken: t)
                }
            }
        }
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
                    viewModel.removeServer(server)
                    dismiss()
                }
                Button("Remove Only", role: .destructive) {
                    viewModel.removeServer(server)
                    dismiss()
                }
            } else {
                Button("Remove", role: .destructive) {
                    viewModel.removeServer(server)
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
        if viewModel.serverManager.selectedChatServerID == server.id, viewModel.isConnected { return .green }
        if viewModel.serverManager.selectedChatServerID == server.id { return .yellow }
        if effectiveToken != nil { return .blue }
        return .gray
    }

    private func performAdmin(_ label: String, action: () async throws -> AdminReloadResponse) async {
        adminError = nil
        adminResult = nil
        do {
            let resp = try await action()
            adminResult = resp.message
        } catch {
            adminError = error.localizedDescription
        }
    }
}

// MARK: - Chat

struct ChatTabView: View {
    let viewModel: ChatViewModel
    @State private var showModelPicker = false
    @State private var showPermissionSheet = false
    @State private var showSessions = false

    var body: some View {
        NavigationStack {
            ChatView(viewModel: viewModel, showModelPicker: $showModelPicker)
                .navigationTitle("")
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: chatLeadingToolbarPlacement) {
                        Button {
                            showSessions = true
                        } label: {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .fontWeight(.medium)
                        }
                        .accessibilityLabel("Previous conversations")
                    }
                    ToolbarItem(placement: .principal) {
                        Menu {
                            ForEach(viewModel.serverManager.servers) { server in
                                Button {
                                    viewModel.selectServer(server)
                                } label: {
                                    if viewModel.serverManager.selectedChatServerID == server.id {
                                        Label(server.displayName, systemImage: "checkmark")
                                    } else {
                                        Text(server.displayName)
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(viewModel.chatTargetTitle)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                            }
                        }
                        .disabled(viewModel.serverManager.servers.isEmpty || !viewModel.hasMultipleServers)
                        .accessibilityLabel("Select chat target server")
                    }
                    ToolbarItem(placement: chatTrailingToolbarPlacement) {
                        Button {
                            viewModel.startNewConversation()
                        } label: {
                            Image(systemName: "square.and.pencil")
                                .fontWeight(.medium)
                        }
                        .accessibilityLabel("New conversation")
                    }
                }
        }
        .sheet(isPresented: $showModelPicker) { ModelPickerView(viewModel: viewModel.modelPicker) }
        .sheet(isPresented: $showPermissionSheet) { PermissionApprovalSheet(viewModel: viewModel.permissionApproval) }
        .sheet(isPresented: $showSessions) { SessionsSheet(viewModel: viewModel) }
        .onChange(of: viewModel.permissionApproval.pendingPermission != nil) { _, h in showPermissionSheet = h }
    }

    private var chatLeadingToolbarPlacement: ToolbarItemPlacement {
        #if os(macOS)
            .navigation
        #else
            .topBarLeading
        #endif
    }

    private var chatTrailingToolbarPlacement: ToolbarItemPlacement {
        #if os(macOS)
            .primaryAction
        #else
            .topBarTrailing
        #endif
    }
}

extension Notification.Name {
    static let zeroControlShowAddServerSheet = Notification.Name("zeroControlShowAddServerSheet")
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
            .navigationTitle("Conversations")
        }
        #if os(macOS)
        .frame(width: 480, height: 360)
        #endif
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
                            if viewModel.serverManager.selectedChatServerID == s.id { Circle().fill(.green).frame(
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

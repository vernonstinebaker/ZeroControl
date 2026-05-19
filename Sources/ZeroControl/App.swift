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
        case dashboard, chat, sessions, tools, settings
        var label: String {
            rawValue.capitalized
        }

        var icon: String {
            switch self {
            case .dashboard: "rectangle.grid.1x2"
            case .chat: "bubble.left.and.bubble.right"
            case .sessions: "list.bullet.rectangle"
            case .tools: "hammer"
            case .settings: "gearshape"
            }
        }
    }

    var body: some View {
        #if os(macOS)
            NavigationSplitView {
                List(selection: $selectedTab) {
                    Section {
                        ForEach(AppTab.allCases, id: \.rawValue) { tab in
                            Label(tab.label, systemImage: tab.icon).tag(tab)
                        }
                    }
                }
                .listStyle(.sidebar)
                .frame(minWidth: 180)
                .background(.ultraThinMaterial)
            } detail: {
                tabContent(for: selectedTab)
                    .frame(minWidth: 500, minHeight: 400)
            }
            .task { viewModel.loadConversations() }
            .alert("Error", isPresented: $showError) {
                Button("OK") { showError = false }
            } message: {
                Text(errorMessage)
            }
        #else
            TabView(selection: $selectedTab) {
                ForEach(AppTab.allCases, id: \.rawValue) { tab in
                    NavigationStack {
                        tabContent(for: tab)
                            .navigationTitle(tab.label)
                            .navigationBarTitleDisplayMode(.inline)
                    }
                    .tabItem { Label(tab.label, systemImage: tab.icon) }
                    .tag(tab)
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            .alert("Error", isPresented: $showError) {
                Button("OK") { showError = false }
            } message: {
                Text(errorMessage)
            }
        #endif
    }

    @ViewBuilder
    private func tabContent(for tab: AppTab) -> some View {
        switch tab {
        case .dashboard:
            DashboardView(viewModel: viewModel)
        case .chat:
            ChatTabView(viewModel: viewModel)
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

// MARK: - Chat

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

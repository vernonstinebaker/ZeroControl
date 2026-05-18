import SwiftData
import SwiftUI

@main
struct ZeroControlApp: App {
    @State private var chatVM: ChatViewModel

    init() {
        let vm = ChatViewModel(client: ACPClient())
        _chatVM = State(initialValue: vm)

        let schema = Schema([ConversationRecord.self, MessageRecord.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        if let container = try? ModelContainer(for: schema, configurations: config) {
            Task { @MainActor in
                vm.conversationStore.configure(container: container)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: chatVM)
        }
        .windowResizability(.contentSize)
        .modelContainer(for: ConversationRecord.self)

        #if os(macOS)
            Settings {
                SettingsView(viewModel: chatVM)
            }
        #endif
    }
}

struct ContentView: View {
    let viewModel: ChatViewModel
    @State private var showModelPicker = false
    @State private var showPermissionSheet = false
    @State private var showSettings = false

    var body: some View {
        NavigationSplitView {
            SidebarView(
                viewModel: viewModel,
                showModelPicker: $showModelPicker,
                showSettings: $showSettings
            )
        } detail: {
            ChatView(viewModel: viewModel, showModelPicker: $showModelPicker)
        }
        .sheet(isPresented: $showModelPicker) {
            ModelPickerView(viewModel: viewModel.modelPicker)
        }
        .sheet(isPresented: $showPermissionSheet) {
            PermissionApprovalSheet(viewModel: viewModel.permissionApproval)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(viewModel: viewModel)
        }
        .onAppear {
            if
                let savedURL = UserDefaults.standard.string(forKey: "serverURL"),
                !savedURL.isEmpty
            {
                viewModel.serverURL = savedURL
            } else {
                showSettings = true
            }
        }
        .onChange(of: viewModel.permissionApproval.pendingPermission != nil) { _, hasPermission in
            showPermissionSheet = hasPermission
        }
    }
}

struct SidebarView: View {
    let viewModel: ChatViewModel
    @Binding var showModelPicker: Bool
    @Binding var showSettings: Bool
    @State private var searchText = ""

    var body: some View {
        List {
            Section("Server") {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                    StatusBadge(status: connectionBadge)
                    if !viewModel.serverURL.isEmpty {
                        Text(viewModel.serverURL)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if viewModel.isConnected {
                        HStack {
                            Text("Model:")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            Text(viewModel.displayModel)
                                .font(.caption2)
                                .fontWeight(.medium)
                        }
                        Button("Change Model") {
                            showModelPicker = true
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }

                    if !viewModel.isConnected {
                        Button(
                            action: { showSettings = true },
                            label: {
                                Label(
                                    viewModel.serverURL.isEmpty
                                        ? "Connect to Server"
                                        : "Settings",
                                    systemImage: "gearshape"
                                )
                            }
                        )
                    } else {
                        Button(
                            action: { showSettings = true },
                            label: { Label("Settings", systemImage: "gearshape") }
                        )
                    }
                }
                .padding(.vertical, DesignTokens.Spacing.xs)
            }

            Section("Actions") {
                Button(
                    action: { Task { await viewModel.startSession() } },
                    label: { Label("New Session", systemImage: "plus.bubble") }
                )
                .disabled(!viewModel.isConnected)

                Button(
                    action: { viewModel.clearMessages() },
                    label: { Label("Clear Chat", systemImage: "trash") }
                )
                .disabled(viewModel.messages.isEmpty)

                Button(
                    action: { viewModel.endSession() },
                    label: { Label("End Session", systemImage: "xmark.bubble") }
                )
                .disabled(!viewModel.isConnected)
            }

            Section("Conversations") {
                if viewModel.conversationStore.conversations.isEmpty {
                    Text("No saved conversations")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                ForEach(filteredConversations) { conversation in
                    ConversationRow(
                        conversation: conversation,
                        isActive: viewModel.conversationStore.activeConversation?.id == conversation.id,
                        onSelect: { viewModel.restoreConversation(conversation) },
                        onDelete: { viewModel.deleteConversation(conversation) }
                    )
                }
            }
        }
        .listStyle(.sidebar)
        .searchable(text: $searchText, prompt: "Search conversations")
    }

    private var filteredConversations: [ConversationRecord] {
        let convs = viewModel.conversationStore.conversations
        guard !searchText.isEmpty else { return convs }
        return convs.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
                $0.lastPreview.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var connectionBadge: StatusBadge.Status {
        switch viewModel.connectionStatus {
        case .connecting: .connecting
        case .connected: .connected
        case let .error(msg): .error(msg)
        case .disconnected: .disconnected
        }
    }
}

struct ConversationRow: View {
    let conversation: ConversationRecord
    let isActive: Bool
    let onSelect: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(conversation.title)
                    .font(.body)
                    .fontWeight(isActive ? .semibold : .regular)
                    .lineLimit(1)
                if !conversation.lastPreview.isEmpty {
                    Text(conversation.lastPreview)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(conversation.updatedAt, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            if isActive {
                Circle()
                    .fill(.blue)
                    .frame(width: 6, height: 6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
        .contextMenu {
            Button("Delete", role: .destructive, action: onDelete)
        }
    }
}

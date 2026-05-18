import SwiftUI

@main
struct ZeroControlApp: App {
    @State private var chatVM = ChatViewModel(client: ACPClient())

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: chatVM)
        }
        .windowResizability(.contentSize)

        #if os(macOS)
            Settings {
                SettingsView(viewModel: chatVM)
            }
        #endif
    }
}

struct ContentView: View {
    let viewModel: ChatViewModel

    var body: some View {
        NavigationSplitView {
            SidebarView(viewModel: viewModel)
        } detail: {
            ChatView(viewModel: viewModel)
        }
        .onAppear {
            if
                let savedURL = UserDefaults.standard.string(forKey: "serverURL"),
                !savedURL.isEmpty
            {
                viewModel.serverURL = savedURL
            }
        }
    }
}

struct SidebarView: View {
    let viewModel: ChatViewModel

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
                        Text("Model: \(viewModel.displayModel)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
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
        }
        .listStyle(.sidebar)
    }

    private var connectionBadge: StatusBadge.Status {
        switch viewModel.connectionStatus {
        case .connecting: .connecting
        case .connected: .connected
        case .error: .error
        case .disconnected: .disconnected
        }
    }
}

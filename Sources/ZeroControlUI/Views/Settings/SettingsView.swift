import SwiftUI

struct SettingsView: View {
    let viewModel: ChatViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            List {
                Section {
                    ForEach(viewModel.serverManager.servers) { server in
                        ServerRow(
                            server: server,
                            isActive: viewModel.serverManager.activeServerID == server.id,
                            isConnected: viewModel.isConnected,
                            onSelect: { selectServer(server) },
                            onDelete: { viewModel.serverManager.remove(server) }
                        )
                    }
                    .onDelete { idx in
                        for i in idx {
                            let server = viewModel.serverManager.servers[i]
                            viewModel.serverManager.remove(server)
                        }
                    }
                } header: {
                    HStack {
                        Text("Servers")
                        Spacer()
                        Button(
                            action: { showAddSheet = true },
                            label: { Image(systemName: "plus") }
                        )
                        .buttonStyle(.borderless)
                    }
                }

                if !viewModel.serverManager.servers.isEmpty, let active = viewModel.serverManager.activeServer {
                    Section("Current Connection") {
                        ConnectionDetailView(
                            viewModel: viewModel,
                            server: active
                        )
                    }
                }
            }
            .listStyle(.inset)

            Divider()

            HStack {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.return)
                Spacer()
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.md)
        }
        .frame(minWidth: 480, minHeight: 400)
        .sheet(isPresented: $showAddSheet) {
            AddServerSheet(viewModel: viewModel)
        }
    }

    @State private var showAddSheet = false

    private func selectServer(_ server: ServerConnection) {
        viewModel.serverManager.selectServer(server.id)
        viewModel.serverURL = server.url
        viewModel.authToken = server.authToken
        if viewModel.isConnected {
            Task { await viewModel.disconnect() }
        }
    }
}

private struct ServerRow: View {
    let server: ServerConnection
    let isActive: Bool
    let isConnected: Bool
    let onSelect: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: "network")
                .foregroundStyle(isActive ? .blue : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(server.displayName)
                    .font(.body)
                    .fontWeight(isActive ? .semibold : .regular)
                Text(server.url)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if isActive, isConnected {
                Circle()
                    .fill(.green)
                    .frame(width: 8, height: 8)
            } else if isActive {
                Circle()
                    .fill(.orange)
                    .frame(width: 8, height: 8)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
        .contextMenu {
            if !isActive {
                Button("Select", action: onSelect)
            }
            Divider()
            Button("Delete", role: .destructive, action: onDelete)
        }
    }
}

private struct ConnectionDetailView: View {
    let viewModel: ChatViewModel
    let server: ServerConnection
    @State private var pairCode: String = ""
    @State private var directToken: String = ""
    @State private var isPairing = false
    @State private var useDirectToken = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
            HStack {
                StatusBadge(status: connectionBadge)
                Spacer()
                if viewModel.isConnected {
                    Button("Disconnect", role: .destructive) {
                        Task { await viewModel.disconnect() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            if !viewModel.isConnected {
                Picker("Auth Method", selection: $useDirectToken) {
                    Text("Pairing Code").tag(false)
                    Text("Bearer Token").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if useDirectToken {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        Text("Bearer Token")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("zc_...", text: $directToken)
                            .textFieldStyle(.roundedBorder)
                            .font(.body.monospaced())

                        Button("Connect with Token") {
                            viewModel.serverURL = server.url
                            viewModel.authToken = directToken
                            let updated = ServerConnection(
                                id: server.id, name: server.name,
                                url: server.url, authToken: directToken
                            )
                            viewModel.serverManager.update(updated)
                            Task {
                                await viewModel.connect()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(directToken.isEmpty)
                    }
                } else {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
                        Text("Pairing Code")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("Run: docker exec zeroclaw zeroclaw gateway get-paircode --new")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.tertiary)

                        HStack {
                            TextField("6-digit code", text: $pairCode)
                                .textFieldStyle(.roundedBorder)
                                .font(.body.monospaced())
                                .frame(width: 120)

                            Button("Pair & Connect") {
                                isPairing = true
                                viewModel.serverURL = server.url
                                Task {
                                    await viewModel.pairAndConnect(code: pairCode)
                                    isPairing = false
                                    if viewModel.isConnected, let token = viewModel.authToken {
                                        let updated = ServerConnection(
                                            id: server.id, name: server.name,
                                            url: server.url, authToken: token
                                        )
                                        viewModel.serverManager.update(updated)
                                    }
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(pairCode.isEmpty || isPairing)

                            if isPairing {
                                ProgressView()
                                    .scaleEffect(0.7)
                            }
                        }
                    }
                }
            }

            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if viewModel.isConnected {
                LabeledContent("Model", value: viewModel.displayModel)
                    .font(.caption)
            }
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

private struct AddServerSheet: View {
    let viewModel: ChatViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var url = "http://localhost:42617"

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Text("Add Server")
                .font(.title2)
                .padding(.top)

            TextField("Display Name (optional)", text: $name)
                .textFieldStyle(.roundedBorder)
            TextField("URL (e.g. http://localhost:42617)", text: $url)
                .textFieldStyle(.roundedBorder)

            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)
                Button("Add") {
                    let server = ServerConnection(name: name, url: url)
                    viewModel.serverManager.add(server)
                    viewModel.serverURL = url
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(url.isEmpty)
            }
        }
        .padding()
        .frame(width: 360)
    }
}

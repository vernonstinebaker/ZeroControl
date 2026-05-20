import SwiftUI

struct ChannelStatusListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var channels: [ChannelInfo] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var pendingReload = false

    var body: some View {
        List {
            if pendingReload {
                Section {
                    Label(
                        "Channel configuration changes require a gateway restart to take effect.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(.orange)
                    .font(.caption)
                }
            }
            if isLoading {
                Section { HStack { Spacer(); ProgressView(); Spacer() } }
            }
            ForEach(channels) { channel in
                HStack(spacing: 12) {
                    channelIcon(for: channel.type)
                        .foregroundStyle(channel.enabled == true ? .green : .secondary)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(channel.name).font(.headline)
                        if let agent = channel.owningAgent {
                            Text("Agent: \(agent)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    statusBadge(channel)
                }
                .padding(.vertical, 4)
            }
        }
        .overlay {
            if !isLoading && channels.isEmpty {
                ContentUnavailableView(
                    "No Channels",
                    systemImage: "antenna.radiowaves.left.and.right",
                    description: Text("No channels are configured on this server")
                )
            }
        }
        .navigationTitle("Channels")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            let client = ManagementClient(baseURL: server.url, token: authToken)
            async let channelResult = client.listChannels()
            async let reloadResult = client.checkReloadStatus()
            channels = try await channelResult
            pendingReload = (try? await reloadResult) ?? false
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func channelIcon(for type: String) -> Image {
        switch type.lowercased() {
        case "discord": Image(systemName: "bubble.left.and.bubble.right.fill")
        case "telegram": Image(systemName: "paperplane.fill")
        case "slack": Image(systemName: "number.square.fill")
        case "matrix": Image(systemName: "square.grid.3x3.square")
        case "irc": Image(systemName: "terminal.fill")
        case "whatsapp": Image(systemName: "message.fill")
        case "signal": Image(systemName: "lock.shield.fill")
        default: Image(systemName: "antenna.radiowaves.left.and.right")
        }
    }

    @ViewBuilder
    private func statusBadge(_ channel: ChannelInfo) -> some View {
        let status = channel.status ?? "unknown"
        let color: Color = status == "active" || status == "healthy" ? .green : .secondary
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(status).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

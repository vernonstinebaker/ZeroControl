import SwiftUI

struct StatusPanelView: View {
    let viewModel: MenuBarViewModel
    let actions: MenuBarActionPerforming

    var body: some View {
        VStack(spacing: 0) {
            headerSection
            Divider().padding(.horizontal)
            actionBar
        }
        .frame(width: 300)
        .background(.ultraThinMaterial)
    }

    private var headerSection: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "server.rack")
                    .font(.title2)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("ZeroControl")
                        .font(.headline)
                    Text("v0.2.0")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Circle()
                    .fill(viewModel.endpointReachable ? Color.green : Color.secondary)
                    .frame(width: 8, height: 8)
            }

            if !viewModel.serverURL.isEmpty {
                HStack {
                    Text(viewModel.serverURL)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button(
                        action: { copyToClipboard(viewModel.serverURL) },
                        label: { Image(systemName: "doc.on.doc").font(.caption) }
                    )
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }

            if let error = viewModel.chatViewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }
        }
        .padding()
    }

    private var actionBar: some View {
        HStack(spacing: 4) {
            Button(action: actions.toggleConnection) {
                Label(
                    viewModel.chatViewModel.isConnected ? "Disconnect" : "Connect",
                    systemImage: viewModel.chatViewModel.isConnected ? "stop.circle" : "play.circle"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(viewModel.chatViewModel.isConnected ? .red : .green)

            Divider().frame(height: 20)

            Button(action: actions.showSettings) {
                Image(systemName: "gearshape")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderless)

            Button(action: actions.quitApp) {
                Image(systemName: "power")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderless)
        }
        .padding()
    }

    private func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

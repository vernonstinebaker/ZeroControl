import SwiftUI

struct SettingsView: View {
    let viewModel: ChatViewModel
    @State private var urlText: String = ""
    @State private var pairCode: String = ""
    @State private var isPairing = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section("Server Connection") {
                TextField("Server URL (e.g. http://localhost:42617)", text: $urlText)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                #endif
            }

            Section("Pairing") {
                Text("Get a code from the daemon:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("zeroclaw gateway get-paircode --new")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)

                TextField("Pairing Code", text: $pairCode)
                    .textFieldStyle(.roundedBorder)
                    .font(.body.monospaced())

                HStack {
                    Button("Pair & Connect") {
                        viewModel.serverURL = urlText
                        UserDefaults.standard.set(urlText, forKey: "serverURL")
                        isPairing = true
                        Task {
                            await viewModel.pairAndConnect(code: pairCode)
                            isPairing = false
                            if viewModel.isConnected {
                                dismiss()
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(pairCode.isEmpty || isPairing || urlText.isEmpty)

                    if viewModel.isConnected {
                        Button("Disconnect", role: .destructive) {
                            Task { await viewModel.disconnect() }
                        }
                        .buttonStyle(.bordered)
                    }

                    if isPairing {
                        ProgressView()
                            .scaleEffect(0.8)
                    }
                }
            }

            Section("About") {
                LabeledContent("Version", value: "0.1.0")
                LabeledContent("Protocol", value: "ACP v1 (WebSocket)")
                LabeledContent("Target", value: "ZeroClaw daemon /acp")
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 400, minHeight: 300)
        .onAppear {
            urlText = viewModel.serverURL.isEmpty ? "http://localhost:42617" : viewModel.serverURL
        }
    }
}

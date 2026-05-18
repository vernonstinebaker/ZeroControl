import SwiftUI

struct SettingsView: View {
    let viewModel: ChatViewModel
    @State private var urlText: String = ""
    @State private var tokenText: String = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section("Server Connection") {
                TextField("Server URL (e.g. http://orangepi:42617)", text: $urlText)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                #endif

                SecureField("Auth Token (optional)", text: $tokenText)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button("Connect") {
                        viewModel.serverURL = urlText
                        viewModel.authToken = tokenText.isEmpty ? nil : tokenText
                        UserDefaults.standard.set(urlText, forKey: "serverURL")
                        Task {
                            await viewModel.connect()
                            if viewModel.isConnected {
                                dismiss()
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)

                    if viewModel.isConnected {
                        Button("Disconnect", role: .destructive) {
                            Task { await viewModel.disconnect() }
                        }
                        .buttonStyle(.bordered)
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
            urlText = viewModel.serverURL
            tokenText = viewModel.authToken ?? ""
        }
    }
}

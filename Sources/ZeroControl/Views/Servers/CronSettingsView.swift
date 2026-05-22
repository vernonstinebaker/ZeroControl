import SwiftUI

struct CronSettingsView: View {
    let server: ServerConnection
    let authToken: String
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showSaved = false

    @State private var enabled = true
    @State private var catchUpOnStartup = true
    @State private var maxRunHistory = 50

    var body: some View {
        NavigationStack {
            Form {
                if isLoading {
                    HStack { Spacer()
                        ProgressView()
                        Spacer()
                    }
                }
                if let err = errorMessage {
                    Section {
                        Label(err, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                    }
                }
                Section("Scheduler") {
                    Toggle("Enabled", isOn: $enabled)
                    Toggle("Catch up on startup", isOn: $catchUpOnStartup)
                }
                Section("Retention") {
                    Stepper("Max run history: \(maxRunHistory)", value: $maxRunHistory, in: 10 ... 500, step: 10)
                }
                Section {
                    Button("Save Changes") {
                        Task { await save() }
                    }
                    .disabled(isLoading)
                }
                if showSaved {
                    Section {
                        HStack {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            Text("Settings saved").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Cron Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task { await load() }
        }
        #if os(macOS)
        .frame(width: 420, height: 360)
        #endif
    }

    private var client: ManagementClient {
        ManagementClient(baseURL: server.url, token: authToken)
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let s = try await client.getCronSettings()
            enabled = s.enabled ?? true
            catchUpOnStartup = s.catchUpOnStartup ?? true
            maxRunHistory = s.maxRunHistory ?? 50
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() async {
        isLoading = true
        errorMessage = nil
        showSaved = false
        defer { isLoading = false }
        do {
            let update = CronSettings(
                enabled: enabled,
                catchUpOnStartup: catchUpOnStartup,
                maxRunHistory: maxRunHistory
            )
            _ = try await client.patchCronSettings(update)
            showSaved = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

import SwiftUI

struct DoctorView: View {
    let server: ServerConnection
    let authToken: String
    @State private var report: DoctorReport?
    @State private var isLoading = false

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            } else if let r = report {
                if let s = r.summary {
                    Section("Summary") {
                        HStack {
                            Label("\(s.ok)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            Spacer()
                            Label("\(s.warnings)", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.yellow)
                            Spacer()
                            Label("\(s.errors)", systemImage: "xmark.circle.fill").foregroundStyle(.red)
                        }
                    }
                }
                if let results = r.results {
                    Section("Diagnostics (\(results.count))") {
                        ForEach(results) { diag in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: iconFor(diag.severity))
                                    .foregroundStyle(colorFor(diag.severity))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(diag.category).font(.caption).foregroundStyle(.secondary)
                                    Text(diag.message).font(.body)
                                }
                            }
                        }
                    }
                }
            } else {
                Section {
                    ContentUnavailableView(
                        "No Diagnostics",
                        systemImage: "stethoscope",
                        description: Text("Run diagnostics to check system health")
                    )
                }
            }
        }
        .navigationTitle("Doctor")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        let client = ManagementClient(baseURL: server.url, token: authToken)
        report = try? await client.runDiagnostics()
        isLoading = false
    }

    private func colorFor(_ s: String) -> Color {
        switch s { case "ok": .green
        case "warn", "warning": .yellow
        default: .red }
    }

    private func iconFor(_ s: String) -> String {
        switch s { case "ok": "checkmark.circle"
        case "warn", "warning": "exclamationmark.triangle"
        default: "xmark.circle" }
    }
}

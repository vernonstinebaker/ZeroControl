import SwiftUI

struct LogListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var events: [[String: Any]] = []
    @State private var isLoading = false
    @State private var filterAction: String = ""
    @State private var filterCategory: String = ""
    @State private var showingFilter = false
    @State private var showInternal = false
    @State private var errorMessage: String?
    @State private var daemonStartedAt: String?
    @State private var isAtEnd: Bool?
    private let formatter = ISO8601DateFormatter()

    var body: some View {
        List {
            if isLoading, events.isEmpty {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            }
            if let err = errorMessage {
                Section {
                    Label(err, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }
            ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: iconFor(event)).foregroundStyle(colorFor(event))
                        Text(event["action"] as? String ?? "?").font(.caption.monospaced())
                        Spacer()
                        Text(timestampFor(event)).font(.caption2).foregroundStyle(.tertiary)
                    }
                    if let msg = event["message"] as? String ?? event["detail"] as? String {
                        Text(msg).font(.body).lineLimit(3)
                    }
                    if let cat = event["category"] as? String {
                        Text(cat).font(.caption2).foregroundStyle(.secondary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.secondary.opacity(0.1), in: Capsule())
                    }
                }
            }
        }
        .overlay {
            if !isLoading, events.isEmpty, errorMessage == nil {
                ContentUnavailableView(
                    "No Logs",
                    systemImage: "text.alignleft",
                    description: emptyDescription
                )
            }
        }
        .navigationTitle("Logs")
        .refreshable { await load() }
        .task { await load() }
        .toolbar {
            ToolbarItem { Button("Filter", systemImage: "line.3.horizontal.decrease") { showingFilter = true } }
        }
        .sheet(isPresented: $showingFilter) {
            NavigationStack {
                Form {
                    Section("Filters") {
                        TextField("Action", text: $filterAction)
                            .autocorrectionDisabled()
                        TextField("Category", text: $filterCategory)
                            .autocorrectionDisabled()
                    }
                    Section {
                        Toggle("Show internal events", isOn: $showInternal)
                    } footer: {
                        Text("Internal events are usually low-level daemon noise. Enable this to see everything.")
                            .font(.caption)
                    }
                }
                .formStyle(.grouped)
                .navigationTitle("Filter Logs")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Apply") {
                            showingFilter = false
                            Task { await load() }
                        }
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingFilter = false }
                    }
                }
            }
            #if os(macOS)
            .frame(width: 380, height: 260)
            #else
            .presentationDetents([.medium, .large])
            #endif
        }
    }

    private var emptyDescription: Text {
        var components: [String] = []

        if let started = daemonStartedAt {
            // Show a shortened version of the timestamp
            let short = started.prefix(19) // YYYY-MM-DDTHH:MM:SS
            components.append("Daemon started \(short)")
        }

        if let end = isAtEnd {
            components.append(end ? "reached end of log" : "more logs may exist")
        }

        let filterDesc = showInternal ? "internal events included" : "internal events hidden"
        components.append("no events returned (\(filterDesc))")

        if components.isEmpty {
            return Text("Daemon event log is empty (or filtered)")
        } else {
            return Text(components.joined(separator: " • "))
        }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        daemonStartedAt = nil
        isAtEnd = nil

        let client = ManagementClient(baseURL: server.url, token: authToken)
        do {
            let resp = try await client.fetchLogs(
                action: filterAction.isEmpty ? nil : filterAction,
                category: filterCategory.isEmpty ? nil : filterCategory,
                hideInternal: showInternal ? false : true
            )
            events = resp.events ?? []
            daemonStartedAt = resp.daemonStartedAt
            isAtEnd = resp.atEnd
        } catch {
            errorMessage = error.localizedDescription
            events = []
        }
        isLoading = false
    }

    private func timestampFor(_ event: [String: Any]) -> String {
        if let ts = event["timestamp"] as? String {
            if let d = formatter.date(from: ts) ?? ISO8601DateFormatter().date(from: ts) {
                let f = DateFormatter()
                f.timeStyle = .medium
                return f.string(from: d)
            }
            return String(ts.suffix(12))
        }
        return ""
    }

    private func iconFor(_ event: [String: Any]) -> String {
        switch event["outcome"] as? String {
        case "ok", "success": "checkmark.circle"
        case "error", "fail": "xmark.circle"
        default: "circle"
        }
    }

    private func colorFor(_ event: [String: Any]) -> Color {
        switch event["outcome"] as? String {
        case "ok", "success": .green
        case "error", "fail": .red
        default: .secondary
        }
    }
}

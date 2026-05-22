import SwiftUI

struct SessionListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var sessions: [SessionInfo] = []
    @State private var isLoading = false
    @State private var searchQuery = ""

    private var filteredSessions: [SessionInfo] {
        if searchQuery.isEmpty { return sessions }
        let q = searchQuery.lowercased()
        return sessions.filter { session in
            (session.name?.lowercased().contains(q) ?? false) ||
                session.sessionId.lowercased().contains(q) ||
                (session.agentAlias?.lowercased().contains(q) ?? false) ||
                (session.channelId?.lowercased().contains(q) ?? false)
        }
    }

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            }
            ForEach(filteredSessions) { session in
                NavigationLink(destination: SessionTranscriptView(
                    session: session,
                    server: server,
                    authToken: authToken
                )) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(session.name ?? session.sessionId)
                                .font(.headline).lineLimit(1)
                            if let activity = session.lastActivity, isRecent(activity) {
                                HStack(spacing: 3) {
                                    Circle().fill(.green).frame(width: 6, height: 6)
                                    Text("Active").font(.caption2).foregroundStyle(.green)
                                }
                            }
                        }
                        HStack(spacing: 8) {
                            if let agent = session.agentAlias {
                                Text(agent).font(.caption2).foregroundStyle(.secondary)
                            }
                            if let count = session.messageCount {
                                Text("\(count) msgs").font(.caption2).foregroundStyle(.tertiary)
                            }
                        }
                        if let activity = session.lastActivity {
                            Text(activity).font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        Task { await delete(session) }
                    } label: { Label("Delete", systemImage: "trash") }
                }
                .swipeActions(edge: .leading) {
                    Button {
                        Task { await abort(session) }
                    } label: { Label("Abort", systemImage: "stop") }
                        .tint(.orange)
                }
            }
        }
        .overlay {
            if !isLoading, filteredSessions.isEmpty {
                ContentUnavailableView(
                    searchQuery.isEmpty ? "No Sessions" : "No Results",
                    systemImage: searchQuery.isEmpty ? "rectangle.3.group" : "magnifyingglass",
                    description: Text(searchQuery.isEmpty
                        ? "No active or stored sessions found"
                        : "No sessions match \"\(searchQuery)\"")
                )
            }
        }
        .navigationTitle("Sessions")
        .searchable(text: $searchQuery, placement: .automatic, prompt: "Search sessions…")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        do {
            let client = ManagementClient(baseURL: server.url, token: authToken)
            sessions = try await client.listSessions(query: searchQuery.isEmpty ? nil : searchQuery)
        } catch { /* ignore */ }
        isLoading = false
    }

    private func delete(_ session: SessionInfo) async {
        let client = ManagementClient(baseURL: server.url, token: authToken)
        try? await client.deleteSession(id: session.sessionKey ?? session.sessionId)
        sessions.removeAll { $0.id == session.id }
    }

    private func abort(_ session: SessionInfo) async {
        let client = ManagementClient(baseURL: server.url, token: authToken)
        try? await client.abortSession(id: session.sessionKey ?? session.sessionId)
    }

    private func isRecent(_ isoString: String) -> Bool {
        guard let date = ISO8601DateFormatter().date(from: isoString) else { return false }
        return date.timeIntervalSinceNow > -1800
    }
}

// MARK: - Transcript View

struct SessionTranscriptView: View {
    let session: SessionInfo
    let server: ServerConnection
    let authToken: String
    @State private var messages: [SessionMessage] = []
    @State private var isLoading = false

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            } else if messages.isEmpty {
                Section {
                    ContentUnavailableView(
                        "No Messages",
                        systemImage: "bubble.left",
                        description: Text("This session has no messages")
                    )
                }
            }
            ForEach(messages) { msg in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(msg.role ?? "unknown").font(.caption.weight(.semibold))
                            .foregroundStyle(msg.role == "user" ? .blue : .green)
                        Spacer()
                        if let ts = msg.timestamp {
                            Text(ts).font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    if let content = msg.content {
                        Text(content).font(.caption).textSelection(.enabled)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .overlay {
            if !isLoading, messages.isEmpty {
                ContentUnavailableView(
                    "No Messages",
                    systemImage: "bubble.left",
                    description: Text("This session has no messages")
                )
            }
        }
        .navigationTitle(session.name ?? "Transcript")
        .task {
            isLoading = true
            let client = ManagementClient(baseURL: server.url, token: authToken)
            messages = await (try? client.getSessionMessages(id: session.sessionKey ?? session.sessionId)) ?? []
            isLoading = false
        }
    }
}

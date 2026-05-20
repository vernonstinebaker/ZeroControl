import SwiftUI

struct SessionListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var sessions: [SessionInfo] = []
    @State private var isLoading = false

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer(); ProgressView(); Spacer() } }
            }
            ForEach(sessions) { session in
                NavigationLink(destination: SessionTranscriptView(session: session, server: server, authToken: authToken)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.name ?? session.sessionId).font(.headline).lineLimit(1)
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
            if !isLoading && sessions.isEmpty {
                ContentUnavailableView(
                    "No Sessions",
                    systemImage: "rectangle.3.group",
                    description: Text("No active or stored sessions found")
                )
            }
        }
        .navigationTitle("Sessions")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        do {
            let client = ManagementClient(baseURL: server.url, token: authToken)
            sessions = try await client.listSessions()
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
                Section { HStack { Spacer(); ProgressView(); Spacer() } }
            } else if messages.isEmpty {
                Section {
                    ContentUnavailableView("No Messages", systemImage: "bubble.left", description: Text("This session has no messages"))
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
            if !isLoading && messages.isEmpty {
                ContentUnavailableView("No Messages", systemImage: "bubble.left", description: Text("This session has no messages"))
            }
        }
        .navigationTitle(session.name ?? "Transcript")
        .task {
            isLoading = true
            let client = ManagementClient(baseURL: server.url, token: authToken)
            messages = (try? await client.getSessionMessages(id: session.sessionKey ?? session.sessionId)) ?? []
            isLoading = false
        }
    }
}

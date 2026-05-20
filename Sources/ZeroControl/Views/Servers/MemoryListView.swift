import SwiftUI

struct MemoryListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var entries: [MemoryEntry] = []
    @State private var isLoading = false
    @State private var searchText = ""
    @State private var errorMessage: String?
    @State private var showAddSheet = false

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer(); ProgressView(); Spacer() } }
            }
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(entry.key).font(.headline).lineLimit(1)
                        Spacer()
                        if let cat = entry.category {
                            Text(cat).font(.caption2).foregroundStyle(.secondary)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.quaternary, in: Capsule())
                        }
                    }
                    Text(entry.content).font(.caption).lineLimit(3).foregroundStyle(.secondary)
                    if let ts = entry.timestamp {
                        Text(ts).font(.caption2).foregroundStyle(.tertiary)
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        Task { await delete(entry) }
                    } label: { Label("Delete", systemImage: "trash") }
                }
            }
        }
        .overlay {
            if !isLoading && entries.isEmpty {
                ContentUnavailableView(
                    "No Memory Entries",
                    systemImage: "brain",
                    description: Text("The agent has no stored memories")
                )
            }
        }
        .navigationTitle("Memory")
        .searchable(text: $searchText, prompt: "Search memories")
        .onSubmit(of: .search) { Task { await load() } }
        .refreshable { await load() }
        .task { await load() }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button { showAddSheet = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AddMemorySheet { key, content, category in
                Task {
                    let client = ManagementClient(baseURL: server.url, token: authToken)
                    try? await client.storeMemory(key: key, content: content, category: category.isEmpty ? nil : category, agent: nil)
                    showAddSheet = false
                    await load()
                }
            }
        }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            let client = ManagementClient(baseURL: server.url, token: authToken)
            entries = try await client.listMemory(query: searchText.isEmpty ? nil : searchText)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func delete(_ entry: MemoryEntry) async {
        let client = ManagementClient(baseURL: server.url, token: authToken)
        try? await client.deleteMemory(key: entry.key)
        entries.removeAll { $0.id == entry.id }
    }
}

// MARK: - Add Memory Sheet

struct AddMemorySheet: View {
    @Environment(\.dismiss) var dismiss
    let onSave: (String, String, String) -> Void

    @State private var key = ""
    @State private var content = ""
    @State private var category = ""

    var canSave: Bool { !key.trimmingCharacters(in: .whitespaces).isEmpty && !content.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section("Key") {
                    TextField("Unique key", text: $key)
                        .autocorrectionDisabled()
                }
                Section("Content") {
                    TextEditor(text: $content)
                        .frame(minHeight: 80)
                }
                Section("Category (optional)") {
                    TextField("e.g. fact, preference", text: $category)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("Add Memory")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(key.trimmingCharacters(in: .whitespaces), content, category) }
                        .disabled(!canSave)
                }
            }
        }
    }
}

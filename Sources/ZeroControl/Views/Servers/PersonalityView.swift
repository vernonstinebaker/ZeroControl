import SwiftUI

struct PersonalityListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var index: PersonalityIndex?
    @State private var isLoading = false
    @State private var editingFile: String?
    @State private var editContent = ""

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer(); ProgressView(); Spacer() } }
            } else if let idx = index {
                if let mc = idx.maxChars {
                    Section("Limit") {
                        Text("Max \(mc) characters").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Files (\(idx.files.count))") {
                    ForEach(idx.files, id: \.filename) { file in
                        NavigationLink(destination: PersonalityFileView(filename: file.filename, server: server, authToken: authToken)) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(file.filename).font(.headline)
                                    HStack(spacing: 8) {
                                        if file.exists {
                                            Text("\(file.size ?? 0) B").font(.caption).foregroundStyle(.secondary)
                                        } else {
                                            Text("Not created").font(.caption).foregroundStyle(.tertiary)
                                        }
                                    }
                                }
                                Spacer()
                                if file.exists {
                                    Image(systemName: "doc.text").foregroundStyle(.secondary)
                                } else {
                                    Image(systemName: "plus.circle").foregroundStyle(.tertiary)
                                }
                            }
                        }
                    }
                }
            } else {
                Section {
                    ContentUnavailableView("No Personality", systemImage: "person", description: Text("No personality files available"))
                }
            }
        }
        .navigationTitle("Personality")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        let client = ManagementClient(baseURL: server.url, token: authToken)
        index = try? await client.listPersonalityFiles()
        isLoading = false
    }
}

struct PersonalityFileView: View {
    let filename: String
    let server: ServerConnection
    let authToken: String
    @State private var file: PersonalityFileResponse?
    @State private var isLoading = false
    @State private var editing = false
    @State private var editText = ""

    var body: some View {
        ScrollView {
            if isLoading {
                ProgressView()
            } else if let f = file {
                VStack(alignment: .leading, spacing: 12) {
                    if f.truncated == true {
                        Label("File was truncated for display", systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.yellow)
                    }
                    Text(f.content).font(.body.monospaced()).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding()
            }
        }
        .navigationTitle(filename)
        .toolbar {
            ToolbarItem {
                Button(editing ? "Done" : "Edit") {
                    if editing {
                        Task { await save() }
                    } else {
                        editText = file?.content ?? ""
                        editing = true
                    }
                }
            }
        }
        .sheet(isPresented: $editing) {
            NavigationStack {
                TextEditor(text: $editText).font(.body.monospaced()).padding()
                    .navigationTitle("Edit \(filename)")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") { Task { await save(); editing = false } }
                        }
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { editing = false }
                        }
                    }
            }
            .frame(minWidth: 400, minHeight: 300)
        }
        .task {
            isLoading = true
            let client = ManagementClient(baseURL: server.url, token: authToken)
            file = try? await client.readPersonalityFile(filename: filename)
            isLoading = false
        }
    }

    private func save() async {
        let client = ManagementClient(baseURL: server.url, token: authToken)
        if let updated = try? await client.writePersonalityFile(filename: filename, content: editText, expectedMtimeMs: file?.mtimeMs) {
            file?.content = editText
            file?.mtimeMs = updated.mtimeMs
        }
    }
}

import SwiftUI

// MARK: - PersonalityListView

struct PersonalityListView: View {
    let server: ServerConnection
    let authToken: String

    @State private var aliases: [String] = []
    @State private var selectedAlias: String = ""
    @State private var index: PersonalityIndex?
    @State private var isLoadingAliases = true
    @State private var isLoadingFiles = false
    @State private var aliasError: String?

    private var client: ManagementClient {
        ManagementClient(baseURL: server.url, token: authToken)
    }

    var body: some View {
        List {
            // Agent picker — only shown when there are multiple configured agents.
            if aliases.count > 1 {
                Section {
                    Picker("Agent", selection: $selectedAlias) {
                        ForEach(aliases, id: \.self) { alias in
                            Text(alias).tag(alias)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }

            if isLoadingAliases || isLoadingFiles {
                Section {
                    HStack { Spacer()
                        ProgressView()
                        Spacer()
                    }
                }
            } else if let err = aliasError {
                Section {
                    Label(err, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            } else if let idx = index {
                if let mc = idx.maxChars {
                    Section("Limit") {
                        Text("Max \(mc) characters per file")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Files (\(idx.files.count))") {
                    ForEach(idx.files, id: \.filename) { file in
                        NavigationLink(destination: PersonalityFileView(
                            filename: file.filename,
                            agent: selectedAlias,
                            server: server,
                            authToken: authToken
                        )) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(file.filename).font(.headline)
                                    if file.exists {
                                        Text(formatSize(file.size ?? 0))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Text("Not created — tap to create")
                                            .font(.caption)
                                            .foregroundStyle(.orange)
                                    }
                                }
                                Spacer()
                                Circle()
                                    .fill(file.exists ? Color.green : Color.secondary.opacity(0.35))
                                    .frame(width: 8, height: 8)
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            if !isLoadingAliases, !isLoadingFiles, index == nil, aliasError == nil {
                ContentUnavailableView(
                    "No Personality Files",
                    systemImage: "person.text.rectangle",
                    description: Text("Could not load personality files from the server.")
                )
            }
        }
        .navigationTitle("Personality")
        .refreshable { await loadFiles() }
        .task {
            await loadAliases()
        }
        .onChange(of: selectedAlias) { _, _ in
            Task { await loadFiles() }
        }
    }

    // MARK: - Helpers

    private func formatSize(_ bytes: UInt64) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 { return String(format: "%.1f KB", Double(bytes) / 1024) }
        return String(format: "%.1f MB", Double(bytes) / (1024 * 1024))
    }

    private func loadAliases() async {
        isLoadingAliases = true
        aliasError = nil
        do {
            aliases = try await client.listAgentAliases()
        } catch {
            aliasError = "Could not load agent list: \(error.localizedDescription)"
            isLoadingAliases = false
            return
        }
        // Select the first alias (usually "default") — triggers onChange → loadFiles.
        if !aliases.isEmpty, selectedAlias.isEmpty {
            selectedAlias = aliases[0]
            // onChange fires after selectedAlias is set, which calls loadFiles.
            // When the task fires synchronously we call loadFiles directly below.
        }
        isLoadingAliases = false
        if !selectedAlias.isEmpty {
            await loadFiles()
        }
    }

    private func loadFiles() async {
        guard !selectedAlias.isEmpty else { return }
        isLoadingFiles = true
        index = try? await client.listPersonalityFiles(agent: selectedAlias)
        isLoadingFiles = false
    }
}

// MARK: - PersonalityFileView

struct PersonalityFileView: View {
    let filename: String
    let agent: String
    let server: ServerConnection
    let authToken: String

    @State private var file: PersonalityFileResponse?
    @State private var isLoading = false
    @State private var editing = false
    @State private var editText = ""
    @State private var isSaving = false
    @State private var saveError: String?

    private let maxChars = 20000

    private var client: ManagementClient {
        ManagementClient(baseURL: server.url, token: authToken)
    }

    var body: some View {
        ScrollView {
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
            } else if let f = file {
                if f.exists {
                    VStack(alignment: .leading, spacing: 12) {
                        if f.truncated == true {
                            Label("File was truncated for display", systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        Text(f.content)
                            .font(.body.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding()
                } else {
                    ContentUnavailableView(
                        "Not Created",
                        systemImage: "doc.badge.plus",
                        description: Text("Tap Edit to create this personality file.")
                    )
                    .padding(.top, 40)
                }
            }
        }
        .navigationTitle(filename)
        .toolbar {
            ToolbarItem {
                Button("Edit") {
                    editText = file?.content ?? ""
                    editing = true
                }
                .disabled(isLoading)
            }
        }
        .sheet(isPresented: $editing) {
            editorSheet
        }
        .task {
            isLoading = true
            file = try? await client.readPersonalityFile(filename: filename, agent: agent)
            // Auto-open editor for files that don't exist yet.
            if file?.exists == false {
                editText = file?.content ?? ""
                editing = true
            }
            isLoading = false
        }
    }

    private var editorSheet: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextEditor(text: $editText)
                    .font(.body.monospaced())
                    .padding()

                if let err = saveError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .padding(.horizontal)
                        .padding(.bottom, 4)
                }

                Divider()

                HStack {
                    Spacer()
                    Text("\(editText.count) / \(maxChars)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(editText.count > maxChars ? .red : .secondary)
                        .padding(.horizontal)
                        .padding(.vertical, 6)
                }
            }
            .navigationTitle("Edit \(filename)")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save") {
                        Task { await save() }
                    }
                    .disabled(isSaving || editText.count > maxChars)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        saveError = nil
                        editing = false
                    }
                    .disabled(isSaving)
                }
            }
        }
        .frame(minWidth: 400, minHeight: 300)
    }

    private func save() async {
        isSaving = true
        saveError = nil
        do {
            let updated = try await client.writePersonalityFile(
                filename: filename,
                content: editText,
                agent: agent,
                expectedMtimeMs: file?.mtimeMs
            )
            file = PersonalityFileResponse(
                filename: filename,
                content: editText,
                exists: true,
                truncated: nil,
                mtimeMs: updated.mtimeMs
            )
            editing = false
        } catch {
            saveError = error.localizedDescription
        }
        isSaving = false
    }
}

import SwiftUI

struct AutonomyView: View {
    let server: ServerConnection
    let authToken: String
    @State private var viewModel: AutonomyViewModel
    @State private var maxActionsDraft: Int = 20
    @State private var showingCommandEditor = false
    @State private var commandEditorText = ""

    init(server: ServerConnection, authToken: String) {
        self.server = server
        self.authToken = authToken
        let client = ManagementClient(baseURL: server.url, token: authToken)
        _viewModel = State(wrappedValue: AutonomyViewModel(client: client))
    }

    var body: some View {
        List {
            if viewModel.isLoading, !viewModel.isLoaded {
                Section {
                    HStack {
                        ProgressView().padding(.trailing, 8)
                        Text("Loading configuration…").foregroundStyle(.secondary)
                    }
                }
            } else if viewModel.isLoaded {
                if viewModel.profilesMissing {
                    Section {
                        Label(
                            "Risk and runtime profiles are not configured on this server. Shown values are defaults. Saving may fail until profiles are added to the server's config.",
                            systemImage: "exclamationmark.triangle"
                        )
                        .foregroundStyle(.orange)
                        .font(.footnote)
                    }
                }
                autonomyLevelSection
                limitsSection
                safetySection
                allowedCommandsSection
            }

            if viewModel.pendingReload {
                Section {
                    Label(
                        "Some changes require a daemon reload to take effect.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(.orange).font(.caption2)
                    Button("Reload Daemon") {
                        Task { await viewModel.reload() }
                    }
                    .disabled(viewModel.isSaving)
                }
            }

            if let msg = viewModel.confirmationMessage {
                Section {
                    Label(msg, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }

            if let err = viewModel.errorMessage {
                Section {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Autonomy & Safety")
        .refreshable { await viewModel.load() }
        .toolbar {
            if viewModel.isLoading || viewModel.isSaving {
                ToolbarItem(placement: .automatic) { ProgressView() }
            }
        }
        .task {
            if !viewModel.isLoaded {
                await viewModel.load()
                syncDrafts()
            }
        }
        .onChange(of: viewModel.config) { _, new in
            maxActionsDraft = new.maxActionsPerHour
        }
        .sheet(isPresented: $showingCommandEditor) {
            CommandEditorSheet(
                initialText: commandEditorText,
                onSave: { newText in
                    let commands = newText
                        .components(separatedBy: "\n")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    Task { await viewModel.setAllowedCommands(commands) }
                }
            )
        }
    }

    // MARK: - Sections

    private var autonomyLevelSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Autonomy Level", systemImage: "dial.medium")
                    Spacer()
                    riskBadge(for: viewModel.config.level)
                }
                Picker("Autonomy Level", selection: Binding(
                    get: { viewModel.config.level },
                    set: { newLevel in Task { await viewModel.setLevel(newLevel) } }
                )) {
                    Text("Low").tag("readonly")
                    Text("Medium").tag("supervised")
                    Text("High").tag("full")
                }
                .pickerStyle(.segmented)
            }
            .padding(.vertical, 4)
        } header: {
            Text("Autonomy Level")
        } footer: {
            Text(levelFooter(for: viewModel.config.level))
        }
    }

    private var limitsSection: some View {
        Section {
            Stepper(
                value: $maxActionsDraft,
                in: 1 ... 1000,
                step: 10,
                onEditingChanged: { finished in
                    if finished { Task { await viewModel.setMaxActionsPerHour(maxActionsDraft) } }
                }
            ) {
                HStack {
                    Label("Max actions / hour", systemImage: "gauge.with.dots.needle.bottom.50percent")
                    Spacer()
                    Text("\(maxActionsDraft)").monospacedDigit().foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Limits")
        }
    }

    private var safetySection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { viewModel.config.blockHighRiskCommands },
                set: { newVal in Task { await viewModel.setBlockHighRiskCommands(newVal) } }
            )) {
                Label("Block high-risk commands", systemImage: "hand.raised.fill")
            }

            Toggle(isOn: Binding(
                get: { viewModel.config.requireApprovalForMediumRisk },
                set: { newVal in Task { await viewModel.setRequireApprovalForMediumRisk(newVal) } }
            )) {
                Label("Require approval for medium-risk", systemImage: "checkmark.shield")
            }
        } header: {
            Text("Safety")
        }
    }

    private var allowedCommandsSection: some View {
        Section {
            if viewModel.config.allowedCommands.isEmpty {
                HStack {
                    Text("No commands restricted").foregroundStyle(.secondary).font(.subheadline)
                    Spacer()
                    editCommandsButton
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(viewModel.config.allowedCommands, id: \.self) { cmd in
                            Text(cmd)
                                .font(.caption.monospaced())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    .padding(.vertical, 2)
                }
                HStack {
                    Spacer()
                    editCommandsButton
                }
            }
        } header: {
            Text("Allowed Commands")
        } footer: {
            Text("Commands explicitly permitted regardless of risk level. One entry per line.")
        }
    }

    // MARK: - Helpers

    private var editCommandsButton: some View {
        Button("Edit") {
            commandEditorText = viewModel.config.allowedCommands.joined(separator: "\n")
            showingCommandEditor = true
        }
        .buttonStyle(.borderless).font(.callout)
    }

    private func riskBadge(for level: String) -> some View {
        Text(riskLabel(for: level))
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(riskColor(for: level).opacity(0.15), in: Capsule())
            .foregroundStyle(riskColor(for: level))
    }

    private func riskColor(for level: String) -> Color {
        switch level {
        case "readonly": .green
        case "full": .red
        default: .yellow
        }
    }

    private func riskLabel(for level: String) -> String {
        switch level {
        case "readonly": "Low Risk"
        case "full": "High Risk"
        default: "Medium Risk"
        }
    }

    private func levelFooter(for level: String) -> String {
        switch level {
        case "readonly":
            "The agent requires explicit approval before most actions. Safest setting."
        case "full":
            "The agent operates with broad autonomy. Use with care on trusted gateways."
        default:
            "The agent can act independently for routine tasks. Approval required for risky operations."
        }
    }

    private func syncDrafts() {
        maxActionsDraft = viewModel.config.maxActionsPerHour
    }
}

// MARK: - CommandEditorSheet

private struct CommandEditorSheet: View {
    let initialText: String
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""

    init(initialText: String, onSave: @escaping (String) -> Void) {
        self.initialText = initialText
        self.onSave = onSave
        _text = State(wrappedValue: initialText)
    }

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .font(.body.monospaced())
                .padding(.horizontal, 12)
                .navigationTitle("Allowed Commands")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            onSave(text)
                            dismiss()
                        }
                    }
                }
        }
        .presentationDetents([.medium, .large])
    }
}

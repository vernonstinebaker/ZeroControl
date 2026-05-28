import SwiftUI

struct AgentConfigView: View {
    let server: ServerConnection
    let authToken: String
    @State private var viewModel: AgentConfigViewModel
    @State private var modelDraft: String = ""
    @State private var tempDraft: Double = 1.0
    @State private var iterDraft: Int = 25
    @State private var timeoutDraft: Int = 300
    @FocusState private var modelFieldFocused: Bool

    init(server: ServerConnection, authToken: String) {
        self.server = server
        self.authToken = authToken
        let client = ManagementClient(baseURL: server.url, token: authToken)
        _viewModel = State(wrappedValue: AgentConfigViewModel(client: client))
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
                modelSection
                samplingSection
                limitsSection
                memorySection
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
        .navigationTitle("Agent Configuration")
        .refreshable { await viewModel.load() }
        .toolbar {
            if viewModel.isLoading || viewModel.isSaving {
                ToolbarItem(placement: .automatic) {
                    ProgressView()
                }
            }
        }
        .task {
            if !viewModel.isLoaded {
                await viewModel.load()
                syncDrafts()
            }
        }
        .onChange(of: viewModel.config) { _, new in
            // Only sync drafts from config changes *after* the initial load has completed.
            // Mutating @State during the very first layout/appearance of the List
            // (triggered by the .task + config assignment) can cause AppKit layout
            // engine exceptions on macOS inside NavigationSplitView + Form/NavigationStack.
            guard viewModel.isLoaded else { return }
            if !modelFieldFocused { modelDraft = new.primaryModel }
            tempDraft = new.temperature
            iterDraft = new.maxToolIterations
            timeoutDraft = new.messageTimeoutSecs
        }
    }

    // MARK: - Sections

    private var modelSection: some View {
        Section {
            if !viewModel.config.provider.isEmpty {
                LabeledContent("Provider") {
                    Text(viewModel.config.provider)
                        .foregroundStyle(.secondary)
                }
            }
            TextField("Primary model", text: $modelDraft)
                .focused($modelFieldFocused)
                .autocorrectionDisabled()
            #if os(iOS)
                .textInputAutocapitalization(.never)
            #endif
                .onSubmit {
                    Task { await viewModel.setPrimaryModel(modelDraft) }
                }
        } header: {
            Text("Model")
        }
    }

    private var samplingSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Temperature", systemImage: "thermometer.medium")
                    Spacer()
                    Text(String(format: "%.2f", tempDraft))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                Slider(value: $tempDraft, in: 0.0 ... 2.0, step: 0.05) {
                    Text("Temperature")
                } minimumValueLabel: {
                    Text("0").font(.caption)
                } maximumValueLabel: {
                    Text("2").font(.caption)
                }
                Button("Apply") {
                    Task { await viewModel.setTemperature(tempDraft) }
                }
                .buttonStyle(.bordered).font(.callout)
            }
        } header: {
            Text("Sampling")
        }
    }

    private var limitsSection: some View {
        Section {
            Stepper(
                value: $iterDraft,
                in: 1 ... 100,
                step: 1,
                onEditingChanged: { finished in
                    if finished { Task { await viewModel.setMaxToolIterations(iterDraft) } }
                }
            ) {
                HStack {
                    Label("Max tool iterations", systemImage: "arrow.trianglehead.2.clockwise")
                    Spacer()
                    Text("\(iterDraft)").monospacedDigit().foregroundStyle(.secondary)
                }
            }

            Stepper(
                value: $timeoutDraft,
                in: 30 ... 3600,
                step: 30,
                onEditingChanged: { finished in
                    if finished { Task { await viewModel.setMessageTimeout(timeoutDraft) } }
                }
            ) {
                HStack {
                    Label("Message timeout", systemImage: "timer")
                    Spacer()
                    Text("\(timeoutDraft)s").monospacedDigit().foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Limits")
        }
    }

    private var memorySection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { viewModel.config.compactContext },
                set: { newVal in Task { await viewModel.setCompactContext(newVal) } }
            )) {
                Label("Auto-compact conversation", systemImage: "arrow.down.left.and.arrow.up.right")
            }

            Stepper(
                value: Binding(
                    get: { viewModel.config.compactionThreshold },
                    set: { newVal in Task { await viewModel.setCompactionThreshold(newVal) } }
                ),
                in: 1000 ... 128_000,
                step: 1000
            ) {
                HStack {
                    Label("Compaction threshold", systemImage: "chart.bar.fill")
                    Spacer()
                    Text("\(viewModel.config.compactionThreshold) tokens")
                        .monospacedDigit().foregroundStyle(.secondary).font(.caption)
                }
            }
            .disabled(!viewModel.config.compactContext)
        } header: {
            Text("Memory / Compaction")
        }
    }

    private func syncDrafts() {
        modelDraft = viewModel.config.primaryModel
        tempDraft = viewModel.config.temperature
        iterDraft = viewModel.config.maxToolIterations
        timeoutDraft = viewModel.config.messageTimeoutSecs
    }
}

import SwiftUI

struct CronJobListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var viewModel: CronJobViewModel
    @State private var showAddSheet = false

    init(server: ServerConnection, authToken: String) {
        self.server = server
        self.authToken = authToken
        let client = ManagementClient(baseURL: server.url, token: authToken)
        _viewModel = State(wrappedValue: CronJobViewModel(client: client))
    }

    var body: some View {
        List {
            if viewModel.jobs.isEmpty, !viewModel.isLoading {
                Section {
                    ContentUnavailableView(
                        "No Cron Jobs",
                        systemImage: "clock.badge.questionmark",
                        description: Text("Tap + to schedule a recurring task")
                    )
                }
            }
            ForEach(viewModel.jobs) { job in
                NavigationLink(destination: CronJobDetailView(job: job, viewModel: viewModel)) {
                    CronJobRow(job: job)
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        Task { await viewModel.delete(id: job.id) }
                    } label: { Label("Delete", systemImage: "trash") }
                }
                .swipeActions(edge: .leading) {
                    Button {
                        Task { await viewModel.runNow(id: job.id) }
                    } label: { Label("Run Now", systemImage: "play") }
                    .tint(.green)
                }
            }
        }
        .navigationTitle("Cron Jobs")
        .refreshable { await viewModel.load() }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button { showAddSheet = true } label: { Image(systemName: "plus") }
            }
            if viewModel.isLoading || viewModel.isSaving {
                ToolbarItem(placement: .automatic) { ProgressView() }
            }
        }
        .task { await viewModel.load() }
        .sheet(isPresented: $showAddSheet) {
            AddCronJobSheet { name, schedule, prompt, command, jobType, model in
                Task {
                    await viewModel.create(
                        name: name, schedule: schedule,
                        command: command, prompt: prompt,
                        agent: "default", model: model, jobType: jobType
                    )
                    showAddSheet = false
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let msg = viewModel.confirmationMessage {
                Label(msg, systemImage: "checkmark.circle.fill")
                    .font(.caption).padding(8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onAppear {
                        Task { try? await Task.sleep(for: .seconds(3))
                            viewModel.confirmationMessage = nil }
                    }
            }
        }
    }
}

// MARK: - Row

struct CronJobRow: View {
    let job: CronJob

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(job.enabled ? Color.green : Color.secondary)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(job.name ?? job.id).font(.headline)
                Text(job.expression).font(.caption.monospaced()).foregroundStyle(.secondary)
                if let lastRun = job.lastRun {
                    Text("Last: \(lastRun)")
                        .font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer()
            Text(job.jobType).font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Add Sheet

struct AddCronJobSheet: View {
    @Environment(\.dismiss) var dismiss
    let onSave: (String?, String, String?, String?, String?, String?) -> Void

    @State private var name = ""
    @State private var schedule = "0 * * * *"
    @State private var prompt = ""
    @State private var command = ""
    @State private var jobType = "agent"
    @State private var model = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Schedule") {
                    TextField("Name (optional)", text: $name)
                    TextField("Cron expression", text: $schedule)
                        .font(.caption.monospaced())
                }
                Section("Job Type") {
                    Picker("Type", selection: $jobType) {
                        Text("Agent Prompt").tag("agent")
                        Text("Shell Command").tag("shell")
                    }
                }
                Section(jobType == "agent" ? "Prompt" : "Command") {
                    if jobType == "agent" {
                        TextEditor(text: $prompt).frame(minHeight: 80)
                    } else {
                        TextField("Shell command", text: $command)
                    }
                }
                Section("Advanced") {
                    TextField("Model override (optional)", text: $model)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Add Cron Job")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onSave(
                            name.isEmpty ? nil : name,
                            schedule,
                            jobType == "agent" ? prompt : nil,
                            jobType == "shell" ? command : nil,
                            jobType,
                            model.isEmpty ? nil : model
                        )
                    }
                    .disabled(schedule.isEmpty || (jobType == "agent" && prompt.isEmpty) || (jobType == "shell" && command.isEmpty))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Detail View

struct CronJobDetailView: View {
    let job: CronJob
    let viewModel: CronJobViewModel
    @State private var runs: [CronRun] = []
    @State private var isLoadingRuns = false

    var body: some View {
        List {
            Section("Info") {
                LabeledContent("Name", value: job.name ?? job.id)
                LabeledContent("Schedule", value: job.expression).font(.caption.monospaced())
                LabeledContent("Type", value: job.jobType)
                LabeledContent("Agent", value: job.agentAlias)
                if let model = job.model { LabeledContent("Model", value: model) }
                LabeledContent("Enabled", value: job.enabled ? "Yes" : "No")
            }
            if let prompt = job.prompt, !prompt.isEmpty {
                Section("Prompt") {
                    Text(prompt).font(.caption)
                }
            }
            Section("Last Run") {
                if let status = job.lastStatus {
                    LabeledContent("Status", value: status)
                }
                if let output = job.lastOutput {
                    Text(output).font(.caption.monospaced()).lineLimit(5)
                }
                if let lastRun = job.lastRun {
                    LabeledContent("At", value: lastRun)
                } else {
                    Text("No runs yet").foregroundStyle(.secondary)
                }
            }
            Section("Recent Runs") {
                if isLoadingRuns {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if runs.isEmpty {
                    Text("No runs recorded").foregroundStyle(.secondary)
                } else {
                    ForEach(runs) { run in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(run.status).font(.caption.weight(.medium))
                                Spacer()
                                if let ms = run.durationMs {
                                    Text("\(ms)ms").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            if let output = run.output {
                                Text(output).font(.caption2.monospaced()).lineLimit(2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Job Detail")
        .task {
            isLoadingRuns = true
            do {
                runs = try await viewModel.client.listCronRuns(id: job.id, limit: 10)
            } catch { /* ignore */ }
            isLoadingRuns = false
        }
    }
}

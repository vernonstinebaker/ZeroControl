import SwiftUI

struct CronJobListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var jobs: [CronJob] = []
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmationMessage: String?
    @State private var showAddSheet = false
    @State private var showSettings = false
    @State private var editingJob: CronJob?

    var body: some View {
        List {
            ForEach(jobs) { job in
                NavigationLink(destination: CronJobDetailView(server: server, authToken: authToken, job: job)) {
                    CronJobRow(job: job)
                }
                #if os(iOS)
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        Task { await delete(id: job.id) }
                    } label: { Label("Delete", systemImage: "trash") }
                }
                .swipeActions(edge: .leading) {
                    Button { editingJob = job } label: {
                        Label("Edit", systemImage: "pencil")
                    }.tint(.blue)
                    Button {
                        Task { await runNow(id: job.id) }
                    } label: { Label("Run Now", systemImage: "play") }
                        .tint(.green)
                }
                #else
                .contextMenu {
                            Button { editingJob = job } label: { Label("Edit", systemImage: "pencil") }
                            Button { Task { await runNow(id: job.id) } } label: { Label("Run Now", systemImage: "play")
                            }
                            Divider()
                            Button(role: .destructive) { Task { await delete(id: job.id) } } label: { Label(
                                "Delete",
                                systemImage: "trash"
                            ) }
                        }
                #endif
            }
        }
        .navigationTitle("Cron Jobs")
        .refreshable { await load() }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button { showAddSheet = true } label: { Image(systemName: "plus") }
                    .accessibilityIdentifier("add_cron_button")
            }
            ToolbarItem(placement: .automatic) {
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityIdentifier("cron_settings_button")
            }
            if isLoading || isSaving {
                ToolbarItem(placement: .automatic) { ProgressView() }
            }
        }
        .task { await load() }
        .sheet(isPresented: $showSettings) {
            CronSettingsView(server: server, authToken: authToken)
        }
        .sheet(isPresented: $showAddSheet) {
            AddCronJobSheet { name, schedule, prompt, command, jobType, model, deleteAfterRun, delivery in
                Task {
                    await create(
                        name: name, schedule: schedule,
                        command: command, prompt: prompt,
                        agent: "default", model: model, jobType: jobType,
                        deleteAfterRun: deleteAfterRun, delivery: delivery
                    )
                    showAddSheet = false
                }
            }
        }
        .sheet(item: $editingJob) { job in
            EditCronJobSheet(job: job) { name, schedule, commandOrPrompt in
                Task {
                    await update(
                        id: job.id, agent: job.agentAlias,
                        name: name.isEmpty ? nil : name,
                        schedule: schedule.isEmpty ? nil : schedule,
                        command: job.jobType != "agent" ? (commandOrPrompt.isEmpty ? nil : commandOrPrompt) : nil,
                        prompt: job.jobType == "agent" ? (commandOrPrompt.isEmpty ? nil : commandOrPrompt) : nil
                    )
                    editingJob = nil
                }
            }
        }
        .overlay {
            if !isLoading, jobs.isEmpty {
                ContentUnavailableView(
                    "No Cron Jobs",
                    systemImage: "clock.badge.questionmark",
                    description: Text("Tap + to schedule a recurring task")
                )
            }
        }
        .overlay(alignment: .bottom) {
            if let msg = confirmationMessage {
                Label(msg, systemImage: "checkmark.circle.fill")
                    .font(.caption).padding(8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onAppear {
                        Task { try? await Task.sleep(for: .seconds(3))
                            confirmationMessage = nil
                        }
                    }
            }
        }
    }

    private var client: ManagementClient {
        ManagementClient(baseURL: server.url, token: authToken)
    }

    // MARK: - CRUD

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        confirmationMessage = nil
        defer { isLoading = false }
        do {
            jobs = try await client.listCronJobs()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func create(
        name: String?,
        schedule: String,
        command: String?,
        prompt: String?,
        agent: String,
        model: String?,
        jobType: String?,
        deleteAfterRun: Bool? = nil,
        delivery: DeliveryConfig? = nil
    ) async {
        isSaving = true
        errorMessage = nil
        confirmationMessage = nil
        defer { isSaving = false }
        do {
            let body = CronJobCreateBody(
                agent: agent, name: name, schedule: schedule,
                command: command, jobType: jobType, prompt: prompt,
                delivery: delivery, sessionTarget: nil, model: model,
                allowedTools: nil, deleteAfterRun: deleteAfterRun
            )
            let job = try await client.createCronJob(body: body)
            jobs.append(job)
            confirmationMessage = "Cron job \"\(job.name ?? job.id)\" created."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func update(
        id: String,
        agent: String,
        name: String?,
        schedule: String?,
        command: String?,
        prompt: String?
    ) async {
        isSaving = true
        errorMessage = nil
        confirmationMessage = nil
        defer { isSaving = false }
        do {
            let body = CronJobPatchBody(
                agent: agent,
                name: name,
                schedule: schedule,
                command: command,
                prompt: prompt
            )
            let updated = try await client.updateCronJob(id: id, body: body)
            if let idx = jobs.firstIndex(where: { $0.id == id }) {
                jobs[idx] = updated
            }
            confirmationMessage = "Cron job updated."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(id: String) async {
        isSaving = true
        errorMessage = nil
        confirmationMessage = nil
        defer { isSaving = false }
        do {
            try await client.deleteCronJob(id: id)
            jobs.removeAll { $0.id == id }
            confirmationMessage = "Cron job deleted."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func runNow(id: String) async {
        isSaving = true
        errorMessage = nil
        confirmationMessage = nil
        defer { isSaving = false }
        do {
            let result = try await client.runCronJob(id: id)
            confirmationMessage = result.success == true
                ? "Job executed successfully."
                : "Job finished with status: \(result.status ?? "unknown")"
        } catch {
            errorMessage = error.localizedDescription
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
            VStack(alignment: .trailing, spacing: 4) {
                Text(job.jobType).font(.caption2).foregroundStyle(.secondary)
                if let status = job.lastStatus {
                    Image(systemName: statusIcon(status))
                        .font(.caption2)
                        .foregroundStyle(statusColor(status))
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func statusIcon(_ status: String) -> String {
        switch status.lowercased() {
        case "success", "ok": "checkmark.circle.fill"
        case "failed", "error", "failure": "xmark.circle.fill"
        case "running": "arrow.trianglehead.2.clockwise"
        default: "circle"
        }
    }

    private func statusColor(_ status: String) -> Color {
        switch status.lowercased() {
        case "success", "ok": .green
        case "failed", "error", "failure": .red
        case "running": .blue
        default: .secondary
        }
    }
}

// MARK: - Add Sheet

struct AddCronJobSheet: View {
    @Environment(\.dismiss) var dismiss
    let onSave: (String?, String, String?, String?, String?, String?, Bool?, DeliveryConfig?) -> Void

    @State private var name = ""
    @State private var schedule = "0 * * * *"
    @State private var prompt = ""
    @State private var command = ""
    @State private var jobType = "agent"
    @State private var model = ""
    @State private var deleteAfterRun = false
    @State private var deliveryChannel = ""
    @State private var deliveryTo = ""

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
                Section("Delivery (optional)") {
                    TextField("Channel (e.g. telegram)", text: $deliveryChannel)
                        .autocorrectionDisabled()
                    #if os(iOS)
                        .textInputAutocapitalization(.never)
                    #endif
                    TextField("Recipient / chat ID", text: $deliveryTo)
                        .autocorrectionDisabled()
                    #if os(iOS)
                        .textInputAutocapitalization(.never)
                    #endif
                }
                Section("Options") {
                    Toggle("Delete job after run", isOn: $deleteAfterRun)
                    TextField("Model override (optional)", text: $model)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Add Cron Job")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let delivery: DeliveryConfig? = deliveryChannel.isEmpty ? nil :
                            DeliveryConfig(
                                mode: nil,
                                channel: deliveryChannel,
                                to: deliveryTo.isEmpty ? nil : deliveryTo,
                                threadId: nil,
                                bestEffort: nil
                            )
                        onSave(
                            name.isEmpty ? nil : name,
                            schedule,
                            jobType == "agent" ? prompt : nil,
                            jobType == "shell" ? command : nil,
                            jobType,
                            model.isEmpty ? nil : model,
                            deleteAfterRun ? true : nil,
                            delivery
                        )
                    }
                    .disabled(schedule
                        .isEmpty || (jobType == "agent" && prompt.isEmpty) || (jobType == "shell" && command.isEmpty))
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #endif
    }
}

// MARK: - Edit Sheet

struct EditCronJobSheet: View {
    @Environment(\.dismiss) var dismiss
    let job: CronJob
    let onSave: (String, String, String) -> Void

    @State private var name: String
    @State private var schedule: String
    @State private var commandOrPrompt: String

    init(job: CronJob, onSave: @escaping (String, String, String) -> Void) {
        self.job = job
        self.onSave = onSave
        _name = State(initialValue: job.name ?? "")
        _schedule = State(initialValue: job.expression)
        _commandOrPrompt = State(initialValue: job.prompt ?? job.command)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Identity") {
                    TextField("Name (optional)", text: $name)
                    TextField("Cron expression", text: $schedule)
                        .font(.caption.monospaced())
                }
                Section(job.jobType == "agent" ? "Prompt" : "Command") {
                    if job.jobType == "agent" {
                        TextEditor(text: $commandOrPrompt).frame(minHeight: 80)
                    } else {
                        TextField("Shell command", text: $commandOrPrompt)
                            .autocorrectionDisabled()
                        #if os(iOS)
                            .textInputAutocapitalization(.never)
                        #endif
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Edit Cron Job")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(name, schedule, commandOrPrompt) }
                        .disabled(schedule.isEmpty || commandOrPrompt.isEmpty)
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #endif
    }
}

// MARK: - Detail View

struct CronJobDetailView: View {
    let server: ServerConnection
    let authToken: String
    let job: CronJob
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
                    HStack { Spacer()
                        ProgressView()
                        Spacer()
                    }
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
                let client = ManagementClient(baseURL: server.url, token: authToken)
                runs = try await client.listCronRuns(id: job.id, limit: 10)
            } catch { /* ignore */ }
            isLoadingRuns = false
        }
    }
}

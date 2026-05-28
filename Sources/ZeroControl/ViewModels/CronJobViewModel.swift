import Foundation
import Observation

@Observable
@MainActor
final class CronJobViewModel {
    var jobs: [CronJob] = []
    private(set) var isLoading = false
    private(set) var isSaving = false
    var errorMessage: String?
    var confirmationMessage: String?

    let client: ManagementClient

    init(client: ManagementClient) {
        self.client = client
    }

    // MARK: - Load

    func load() async {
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

    // MARK: - CRUD

    func create(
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
                agent: agent,
                name: name,
                schedule: schedule,
                command: command,
                jobType: jobType,
                prompt: prompt,
                delivery: delivery,
                sessionTarget: nil,
                model: model,
                allowedTools: nil,
                deleteAfterRun: deleteAfterRun
            )
            let job = try await client.createCronJob(body: body)
            jobs.append(job)
            confirmationMessage = "Cron job \"\(job.name ?? job.id)\" created."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func update(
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

    func delete(id: String) async {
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

    func runNow(id: String) async {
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

    func toggleEnabled(job: CronJob) async {
        await update(
            id: job.id,
            agent: job.agentAlias,
            name: job.name,
            schedule: job.expression,
            command: job.prompt?.isEmpty == false ? nil : job.command,
            prompt: job.prompt?.isEmpty == false ? job.prompt : nil
        )
    }
}

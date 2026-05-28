import SwiftUI

struct SkillBundleListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var bundles: [SkillBundle] = []
    @State private var isLoading = false

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            }
            ForEach(bundles) { bundle in
                NavigationLink(destination: SkillListView(bundle: bundle, server: server, authToken: authToken)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(bundle.alias).font(.headline)
                        Text(bundle.directory).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .overlay {
            if !isLoading, bundles.isEmpty {
                ContentUnavailableView("No Skills", systemImage: "book", description: Text("No skill bundles found"))
            }
        }
        .navigationTitle("Skill Bundles")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        do {
            let client = ManagementClient(baseURL: server.url, token: authToken)
            bundles = try await client.listSkillBundles()
        } catch {}
        isLoading = false
    }
}

struct SkillListView: View {
    let bundle: SkillBundle
    let server: ServerConnection
    let authToken: String
    @State private var skills: [SkillSummary] = []
    @State private var isLoading = false

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            }
            ForEach(skills) { skill in
                NavigationLink(destination: SkillDetailView(
                    bundle: bundle.alias,
                    skill: skill,
                    server: server,
                    authToken: authToken
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(skill.name).font(.headline)
                        if let fm = skill.frontmatter, !fm.description.isEmpty {
                            Text(fm.description).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        Task { await deleteSkill(skill) }
                    } label: { Label("Delete", systemImage: "trash") }
                }
            }
        }
        .overlay {
            if !isLoading, skills.isEmpty {
                ContentUnavailableView("No Skills", systemImage: "book", description: Text("No skills in this bundle"))
            }
        }
        .navigationTitle(bundle.alias)
        .refreshable { await loadSkills() }
        .task { await loadSkills() }
    }

    private func loadSkills() async {
        isLoading = true
        let client = ManagementClient(baseURL: server.url, token: authToken)
        skills = await (try? client.listSkills(bundle: bundle.alias)) ?? []
        isLoading = false
    }

    private func deleteSkill(_ skill: SkillSummary) async {
        let client = ManagementClient(baseURL: server.url, token: authToken)
        try? await client.deleteSkill(bundle: bundle.alias, name: skill.name)
        skills.removeAll { $0.id == skill.id }
    }
}

struct SkillDetailView: View {
    let bundle: String
    let skill: SkillSummary
    let server: ServerConnection
    let authToken: String
    @State private var detail: SkillDetail?
    @State private var isLoading = false

    var body: some View {
        ScrollView {
            if isLoading {
                ProgressView()
            } else if let d = detail {
                VStack(alignment: .leading, spacing: 12) {
                    if let fm = d.frontmatter {
                        GroupBox("Frontmatter") {
                            VStack(alignment: .leading, spacing: 4) {
                                LabeledContent("Description", value: fm.description)
                                if let l = fm.license { LabeledContent("License", value: l) }
                                if let a = fm.author { LabeledContent("Author", value: a) }
                                if let v = fm.version { LabeledContent("Version", value: v) }
                                if let c = fm.category { LabeledContent("Category", value: c) }
                            }
                        }
                    }
                    if let body = d.body, !body.isEmpty {
                        GroupBox("Body") {
                            Text(body).font(.body.monospaced()).textSelection(.enabled)
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle(skill.name)
        .task {
            isLoading = true
            let client = ManagementClient(baseURL: server.url, token: authToken)
            detail = try? await client.readSkill(bundle: bundle, name: skill.name)
            isLoading = false
        }
    }
}

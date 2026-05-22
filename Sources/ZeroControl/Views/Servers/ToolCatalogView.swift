import SwiftUI

struct ToolCatalogView: View {
    let server: ServerConnection
    let authToken: String
    @State private var tools: [ToolDefinition] = []
    @State private var isLoading = false

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            }
            ForEach(tools) { tool in
                NavigationLink(destination: ToolDetailView(tool: tool)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tool.name).font(.headline).monospaced()
                        Text(firstSentence(tool.description))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
        }
        .overlay {
            if !isLoading, tools.isEmpty {
                ContentUnavailableView(
                    "No Tools",
                    systemImage: "wrench.adjustable",
                    description: Text("No tools reported by this server.")
                )
            }
        }
        .navigationTitle("Tool Catalog")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        let client = ManagementClient(baseURL: server.url, token: authToken)
        tools = await (try? client.fetchToolCatalog()) ?? []
        isLoading = false
    }

    private func firstSentence(_ s: String) -> String {
        String(s.prefix(while: { $0 != "." })) + (s.contains(".") ? "." : "")
    }
}

struct ToolDetailView: View {
    let tool: ToolDefinition
    @State private var showParams = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent("Name", value: tool.name)
                        if !tool.description.isEmpty {
                            Text(tool.description)
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let params = tool.parameters.properties, !params.isEmpty {
                    GroupBox {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Parameters").font(.headline)
                            let sortedKeys = params.keys.sorted()
                            ForEach(sortedKeys, id: \.self) { key in
                                if let prop = params[key] {
                                    parameterRow(key: key, prop: prop)
                                    if key != sortedKeys.last {
                                        Divider()
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle(tool.name)
    }

    private func parameterRow(key: String, prop: ToolParameterProperty) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(key).font(.callout.monospaced().weight(.medium))
                if let t = prop.type {
                    Text(t).font(.caption.monospaced()).foregroundStyle(.tertiary)
                }
                if let required = tool.parameters.required, required.contains(key) {
                    Text("required").font(.caption2).foregroundStyle(.red)
                }
                Spacer()
                if let def = prop.defaultValue {
                    Text("default: \(def.description)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.tertiary)
                }
            }
            if let desc = prop.description, !desc.isEmpty {
                Text(desc).font(.caption).foregroundStyle(.secondary)
            }
            if let enums = prop.enumValues, !enums.isEmpty {
                Text("enum: \(enums.map { "\"\($0)\"" }.joined(separator: ", "))")
                    .font(.caption.monospaced())
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

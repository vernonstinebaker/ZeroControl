import SwiftUI

struct ConfigExplorerView: View {
    let server: ServerConnection
    let authToken: String
    @State private var tree: ConfigNode?
    @State private var isLoading = false
    @State private var searchText = ""
    @State private var errorMessage: String?
    @State private var hasLoaded = false

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            }
            if let err = errorMessage {
                Section {
                    Label(err, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
            }
            if let tree {
                let children = searchText.isEmpty ? tree.children : tree.filtered(by: searchText)
                ForEach(children) { node in
                    ConfigRowView(node: node, searchText: searchText)
                }
            }
        }
        .overlay {
            if !isLoading, tree == nil, errorMessage == nil {
                ContentUnavailableView(
                    "No Config",
                    systemImage: "gearshape.2",
                    description: Text("Unable to load configuration.")
                )
            }
        }
        .navigationTitle("Config Explorer")
        .searchable(text: $searchText, placement: .automatic, prompt: "Search keys…")
        .refreshable { await load() }
        .task {
            if !hasLoaded {
                hasLoaded = true
                await load()
            }
        }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let client = ManagementClient(baseURL: server.url, token: authToken)
            let raw = try await client.fetchFullConfig()
            tree = ConfigNode(key: "root", value: raw)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Tree data model

struct ConfigNode: Identifiable {
    let id: String
    let key: String
    let value: Any
    let children: [ConfigNode]

    init(key: String, value: Any, path: String = "") {
        self.key = key
        self.value = value
        let resolved = path.isEmpty ? key : "\(path).\(key)"
        id = resolved
        if let dict = value as? [String: Any] {
            children = dict.keys.sorted().map { ConfigNode(key: $0, value: dict[$0]!, path: resolved) }
        } else if let arr = value as? [Any] {
            children = arr.enumerated().map { i, v in ConfigNode(key: "[\(i)]", value: v, path: resolved) }
        } else {
            children = []
        }
    }

    func filtered(by search: String) -> [ConfigNode] {
        let lower = search.lowercased()
        return children.filter { node in
            node.key.lowercased().contains(lower) || node.matchesRecursive(search: lower)
        }
    }

    private func matchesRecursive(search: String) -> Bool {
        children.contains { $0.key.lowercased().contains(search) || $0.matchesRecursive(search: search) }
    }
}

// MARK: - Row view

struct ConfigRowView: View {
    let node: ConfigNode
    let searchText: String

    var body: some View {
        Group {
            if !node.children.isEmpty {
                DisclosureGroup(isExpanded: .constant(!searchText.isEmpty && matchesSearch)) {
                    ForEach(node.children) { child in
                        ConfigRowView(node: child, searchText: searchText)
                    }
                } label: {
                    rowLabel
                }
            } else {
                rowLabel
            }
        }
        .id(node.id)
    }

    private var matchesSearch: Bool {
        guard !searchText.isEmpty else { return false }
        return node.key.lowercased().contains(searchText.lowercased())
    }

    private var rowLabel: some View {
        HStack(spacing: 8) {
            Text(node.key)
                .font(.callout.monospaced())
                .foregroundStyle(node.children.isEmpty ? .primary : .secondary)
            Spacer()
            if !node.children.isEmpty {
                Text("\(node.children.count)")
                    .font(.caption2).foregroundStyle(.tertiary)
            } else {
                Text(displayValue)
                    .font(.caption.monospaced())
                    .foregroundStyle(displayColor)
                    .lineLimit(1)
            }
        }
    }

    private var displayValue: String {
        switch node.value {
        case let s as String: "\"\(s)\""
        case let b as Bool: b ? "true" : "false"
        case is NSNull: "null"
        default: "\(node.value)"
        }
    }

    private var displayColor: Color {
        switch node.value {
        case is String: .orange
        case is Bool: .blue
        case is NSNumber: .purple
        case is NSNull: .secondary
        default: .primary
        }
    }
}

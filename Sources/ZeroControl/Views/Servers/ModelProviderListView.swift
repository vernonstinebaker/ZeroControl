import SwiftUI

struct ModelProviderListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var providers: [CatalogProvider] = []
    @State private var isLoading = false

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            }
            ForEach(providers) { provider in
                NavigationLink(destination: ProviderModelsView(
                    provider: provider,
                    server: server,
                    authToken: authToken
                )) {
                    HStack {
                        Image(systemName: "server.rack").foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(provider.displayName).font(.headline)
                            Text(provider.name).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if provider.local {
                            Text("Local").font(.caption2).foregroundStyle(.green)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.green.opacity(0.1), in: Capsule())
                        }
                    }
                }
            }
        }
        .overlay {
            if !isLoading, providers.isEmpty {
                ContentUnavailableView(
                    "No Providers",
                    systemImage: "cpu",
                    description: Text("No model providers available in the catalog")
                )
            }
        }
        .navigationTitle("Model Providers")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        do {
            let client = ManagementClient(baseURL: server.url, token: authToken)
            providers = try await client.listModelProviders()
        } catch { /* ignore */ }
        isLoading = false
    }
}

struct ProviderModelsView: View {
    let provider: CatalogProvider
    let server: ServerConnection
    let authToken: String
    @State private var models: [String] = []
    @State private var isLoading = false

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            }
            ForEach(models, id: \.self) { model in
                Label(model, systemImage: "cpu").font(.caption.monospaced())
            }
        }
        .overlay {
            if !isLoading, models.isEmpty {
                ContentUnavailableView(
                    "No Models",
                    systemImage: "cpu",
                    description: Text("No models available for this provider")
                )
            }
        }
        .navigationTitle(provider.displayName)
        .task {
            isLoading = true
            let client = ManagementClient(baseURL: server.url, token: authToken)
            let result = try? await client.listModels(provider: provider.name)
            models = result?.models ?? []
            isLoading = false
        }
    }
}

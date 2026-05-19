import Foundation

@MainActor
@Observable
final class MCPServerManager {
    private(set) var servers: [MCPServerConfig] = []
    private(set) var clients: [String: MCPClient] = [:]
    private(set) var tools: [MCPToolDefinition] = []

    init() {
        load()
    }

    func add(_ server: MCPServerConfig) {
        servers.append(server)
        clients[server.id] = MCPClient(config: server)
        save()
    }

    func remove(_ server: MCPServerConfig) {
        servers.removeAll { $0.id == server.id }
        clients.removeValue(forKey: server.id)
        save()
    }

    func connectAll() async {
        for (id, client) in clients {
            do {
                try await client.ensureInitialized()
                let clientTools = await client.toolList
                tools.append(contentsOf: clientTools)
            } catch {
                print("[ZeroControl] MCP init failed for \(id): \(error)")
            }
        }
    }

    func callTool(named name: String, arguments: [String: String]) async throws -> MCPToolCallResult {
        for (_, client) in clients {
            let clientTools = await client.toolList
            if clientTools.contains(where: { $0.name == name }) {
                return try await client.callTool(name: name, arguments: arguments)
            }
        }
        throw MCPClientError.toolCallFailed("Tool '\(name)' not found in any MCP server")
    }

    private let storageKey = "mcpServers_v1"

    private func load() {
        guard
            let data = UserDefaults.standard.data(forKey: storageKey),
            let decoded = try? JSONDecoder().decode([MCPServerConfig].self, from: data) else { return }
        servers = decoded
        for server in servers {
            clients[server.id] = MCPClient(config: server)
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}

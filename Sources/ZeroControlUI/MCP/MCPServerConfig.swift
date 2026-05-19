import Foundation

struct MCPServerConfig: Codable, Identifiable, Equatable {
    var id: String
    var label: String
    var transport: MCPTransportKind
    var url: String
    var command: String
    var args: [String]
    var environment: [String: String]

    init(
        id: String = UUID().uuidString,
        label: String = "",
        transport: MCPTransportKind = .http,
        url: String = "",
        command: String = "",
        args: [String] = [],
        environment: [String: String] = [:]
    ) {
        self.id = id
        self.label = label
        self.transport = transport
        self.url = url
        self.command = command
        self.args = args
        self.environment = environment
    }
}

enum MCPTransportKind: String, Codable, CaseIterable {
    case http
    case stdio
}

struct MCPToolDefinition: Codable, Identifiable, Equatable {
    let name: String
    let description: String
    let inputSchema: MCPJSONSchema

    var id: String {
        name
    }
}

struct MCPJSONSchema: Codable, Equatable {
    let type: String
    let properties: [String: MCPPropertySchema]?
    let required: [String]?
}

struct MCPPropertySchema: Codable, Equatable {
    let type: String
    let description: String?
}

struct MCPToolCallResult: Codable, Equatable {
    let content: [MCPContentItem]
    let isError: Bool?
}

struct MCPContentItem: Codable, Equatable {
    let type: String
    let text: String?
    let data: String?
    let mimeType: String?
}

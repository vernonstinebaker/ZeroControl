import Foundation

struct ACPConnectionConfig: Codable {
    var url: String
    var authToken: String?

    var displayHost: String {
        URL(string: url)?.host ?? url
    }

    var websocketURL: URL? {
        guard var components = URLComponents(string: url) else { return nil }
        if components.scheme == "https" {
            components.scheme = "wss"
        } else {
            components.scheme = "ws"
        }
        components.path = components.path.hasSuffix("/") ? components.path + "acp" : components.path + "/acp"
        if let token = authToken {
            var queryItems = components.queryItems ?? []
            queryItems.append(URLQueryItem(name: "token", value: token))
            components.queryItems = queryItems
        }
        return components.url
    }

    var isValid: Bool {
        guard !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return websocketURL != nil
    }
}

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
        components.path += "/acp"
        return components.url
    }

    var isValid: Bool {
        websocketURL != nil
    }
}

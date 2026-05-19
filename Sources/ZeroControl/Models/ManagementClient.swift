import Foundation

@MainActor
final class ManagementClient {
    private let baseURL: String
    private let token: String
    private let session: URLSession

    init(baseURL: String, token: String, session: URLSession = .shared) {
        self.baseURL = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        self.token = token
        self.session = session
    }

    func fetchHealth() async throws -> HealthResponse {
        try await get("/health")
    }

    func fetchStatus() async throws -> [String: Any] {
        let data = try await getData("/api/config/list")
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ManagementError.invalidResponse
        }
        return json
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        let data = try await getData(path)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func getData(_ path: String) async throws -> Data {
        guard let url = URL(string: "\(baseURL)\(path)") else {
            throw ManagementError.invalidURL
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw ManagementError.httpError((response as? HTTPURLResponse)?.statusCode ?? 0, body)
        }
        return data
    }
}

enum ManagementError: Error, LocalizedError, Equatable {
    case invalidURL
    case invalidResponse
    case httpError(Int, String)
    case notConnected

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid management URL"
        case .invalidResponse: "Invalid response from server"
        case let .httpError(code, body): "HTTP \(code): \(body)"
        case .notConnected: "Not connected to a server"
        }
    }
}

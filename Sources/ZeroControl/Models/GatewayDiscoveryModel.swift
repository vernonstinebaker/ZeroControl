import Foundation
import Network
import Observation

struct DiscoveredGateway: Identifiable, Equatable {
    let id: String
    let name: String
    let url: String

    static func == (lhs: DiscoveredGateway, rhs: DiscoveredGateway) -> Bool {
        lhs.id == rhs.id && lhs.url == rhs.url
    }
}

@Observable
@MainActor
final class GatewayDiscoveryModel {
    var discovered: [DiscoveredGateway] = []
    var isScanning: Bool = false

    private var browser: NWBrowser?

    func start() {
        stop()
        discovered = []

        let params = NWParameters()
        params.includePeerToPeer = false

        let b = NWBrowser(for: .bonjourWithTXTRecord(type: "_zeroclaw._tcp", domain: nil), using: params)
        b.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                self?.isScanning = state == .ready
            }
        }
        b.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                discovered = results.compactMap { Self.gateway(from: $0) }
                    .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
            }
        }
        b.start(queue: .global(qos: .utility))
        browser = b
        isScanning = true
    }

    func stop() {
        browser?.cancel()
        browser = nil
        isScanning = false
    }

    nonisolated static func gateway(from result: NWBrowser.Result, defaultPort: Int = 42617) -> DiscoveredGateway? {
        switch result.endpoint {
        case let .service(serviceName, _, _, _):
            var port = defaultPort
            if case let .bonjour(txt) = result.metadata,
               let portValue = txt.dictionary["port"],
               let parsedPort = Int(portValue) {
                port = parsedPort
            }
            let host = "\(serviceName).local"
            let url = "http://\(host):\(port)"
            return DiscoveredGateway(id: serviceName, name: serviceName, url: url)
        default:
            return nil
        }
    }

    nonisolated static func makeGateway(id: String, name: String, host: String, port: Int) -> DiscoveredGateway {
        DiscoveredGateway(id: id, name: name, url: "http://\(host):\(port)")
    }

    nonisolated static func validatedURL(_ string: String) -> String? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme,
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return nil }
        return trimmed
    }
}

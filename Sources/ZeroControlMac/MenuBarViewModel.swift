import SwiftUI

@MainActor
@Observable
final class MenuBarViewModel {
    let chatViewModel = ChatViewModel(client: ACPClient())

    var connectionStatus: ConnectionBadge {
        if chatViewModel.isConnected { return .connected }
        if chatViewModel.connectionStatus == .connecting { return .connecting }
        return .disconnected
    }

    var endpointReachable: Bool {
        chatViewModel.isConnected
    }

    var displayHost: String {
        chatViewModel.serverURL.isEmpty ? "Not configured" : chatViewModel.displayModel
    }

    var serverURL: String {
        chatViewModel.serverURL
    }

    enum ConnectionBadge {
        case connected, connecting, disconnected
    }
}

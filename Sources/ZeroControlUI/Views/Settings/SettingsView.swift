import SwiftUI

struct SettingsView: View {
    let viewModel: ChatViewModel

    var body: some View {
        SidebarSettingsView(viewModel: viewModel)
    }
}

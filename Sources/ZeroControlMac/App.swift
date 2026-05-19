import SwiftUI
import ZeroControlUI

@main
struct ZeroControlMacApp: App {
    @NSApplicationDelegateAdaptor(MenuBarController.self) var controller

    var body: some Scene {
        MenuBarExtra {
            StatusPanelView(viewModel: controller.viewModel, actions: controller)
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: "server.rack")
                Circle()
                    .fill(controller.viewModel.connectionStatus == .connected ? Color.green : Color.red)
                    .frame(width: 6, height: 6)
                    .offset(x: 3, y: 3)
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(viewModel: controller.viewModel.chatViewModel)
        }
    }

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        controller.viewModel.chatViewModel.appearanceManager.apply()
    }
}

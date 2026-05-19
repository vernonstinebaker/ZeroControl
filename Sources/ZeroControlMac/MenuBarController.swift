import AppKit
import SwiftUI

@MainActor
final class MenuBarController: NSObject, NSApplicationDelegate, MenuBarActionPerforming {
    let viewModel = MenuBarViewModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if
            let savedURL = UserDefaults.standard.string(forKey: "serverURL"),
            !savedURL.isEmpty
        {
            viewModel.chatViewModel.serverURL = savedURL
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        Task { await viewModel.chatViewModel.disconnect() }
    }

    func toggleConnection() {
        if viewModel.chatViewModel.isConnected {
            Task { await viewModel.chatViewModel.disconnect() }
        } else if !viewModel.chatViewModel.serverURL.isEmpty {
            Task { await viewModel.chatViewModel.connect() }
        }
    }

    func showSettings() {
        WindowManager.shared.showSettings(viewModel: viewModel.chatViewModel)
    }

    func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

@MainActor
protocol MenuBarActionPerforming: AnyObject {
    func toggleConnection()
    func showSettings()
    func quitApp()
}

import AppKit
import SwiftUI
import ZeroControlUI

@MainActor
final class WindowManager {
    static let shared = WindowManager()
    private var settingsWindow: NSWindow?

    func showSettings(viewModel: ChatViewModel) {
        if let existing = settingsWindow, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 500),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "ZeroControl Settings"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.center()

        let settingsView = SettingsView(viewModel: viewModel)
        window.contentView = NSHostingView(rootView: settingsView)
        settingsWindow = window
        window.makeKeyAndOrderFront(nil)
    }
}

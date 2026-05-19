import SwiftUI

enum AppAppearance: String, CaseIterable, Codable {
    case system
    case light
    case dark

    var displayName: String {
        switch self {
        case .system: "Follow System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

@MainActor
@Observable
final class AppearanceManager {
    private var needsApply = false

    var appearance: AppAppearance = .system {
        didSet { needsApply = true; save() }
    }

    init() {
        if let raw = UserDefaults.standard.string(forKey: "appAppearance"),
           let mode = AppAppearance(rawValue: raw)
        {
            appearance = mode
        }
    }

    func apply() {
        #if os(macOS)
        guard needsApply else { return }
        needsApply = false
        switch appearance {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        #endif
    }
    }

    init() {
        if
            let raw = UserDefaults.standard.string(forKey: "appAppearance"),
            let mode = AppAppearance(rawValue: raw)
        {
            appearance = mode
        }
    }

    func apply() {
        #if os(macOS)
            switch appearance {
            case .system:
                NSApp.appearance = nil
            case .light:
                NSApp.appearance = NSAppearance(named: .aqua)
            case .dark:
                NSApp.appearance = NSAppearance(named: .darkAqua)
            }
        #endif
    }

    private func save() {
        UserDefaults.standard.set(appearance.rawValue, forKey: "appAppearance")
    }
}

struct AppearancePicker: View {
    @Bindable var manager: AppearanceManager

    var body: some View {
        Picker("Appearance", selection: $manager.appearance) {
            ForEach(AppAppearance.allCases, id: \.rawValue) { mode in
                Text(mode.displayName).tag(mode)
            }
        }
        .pickerStyle(.segmented)
    }
}

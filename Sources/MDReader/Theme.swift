import AppKit

/// The page colours: Dark (the original), Light, and Paper (warm newsprint yellow).
/// Chosen in View ▸ Theme, remembered in UserDefaults, applied to every window at once.
enum Theme: String, CaseIterable {
    case dark, light, paper

    static let changed = Notification.Name("MDReaderThemeChanged")
    private static let key = "theme"

    static var current: Theme {
        get { Theme(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .dark }
        set {
            guard newValue != current else { return }
            UserDefaults.standard.set(newValue.rawValue, forKey: key)
            NSApp.appearance = newValue.appearance
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    var title: String {
        switch self {
        case .dark: "Dark"
        case .light: "Light"
        case .paper: "Paper"
        }
    }

    /// Title bar, menus and dialogs follow the page: dark for Dark, light for the other two.
    var appearance: NSAppearance? { NSAppearance(named: self == .dark ? .darkAqua : .aqua) }

    /// Same as --bg in viewer.css, shown before the page paints and past its edges.
    var background: NSColor {
        switch self {
        case .dark: NSColor(srgbRed: 0x15 / 255.0, green: 0x17 / 255.0, blue: 0x1c / 255.0, alpha: 1)
        case .light: .white
        case .paper: NSColor(srgbRed: 0xf4 / 255.0, green: 0xec / 255.0, blue: 0xd8 / 255.0, alpha: 1)
        }
    }

    /// Runs in the page before viewer.css applies, so the first paint is already in this theme.
    var documentStartScript: String {
        "document.documentElement.dataset.theme = '\(rawValue)';"
    }
}

/// Target of the View ▸ Theme items. App-wide, so the menu works (and shows its
/// checkmark) even with no window open.
final class ThemeMenu: NSObject, NSMenuItemValidation {
    static let shared = ThemeMenu()

    static func items() -> [NSMenuItem] {
        Theme.allCases.map { theme in
            let item = NSMenuItem(title: theme.title, action: #selector(choose(_:)), keyEquivalent: "")
            item.representedObject = theme.rawValue
            item.target = shared
            return item
        }
    }

    @objc func choose(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let theme = Theme(rawValue: raw) {
            Theme.current = theme
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(choose(_:)) {
            item.state = (item.representedObject as? String) == Theme.current.rawValue ? .on : .off
        }
        return true
    }
}

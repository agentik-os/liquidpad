import AppKit

/// Rail icon size, user-selectable in Settings.
enum IconSize: String, CaseIterable {
    case superSmall, small, medium, large

    static var current: IconSize {
        IconSize(rawValue: UserDefaults.standard.string(forKey: "liquidpad.iconsize") ?? "") ?? .medium
    }
    static func save(_ size: IconSize) {
        UserDefaults.standard.set(size.rawValue, forKey: "liquidpad.iconsize")
    }

    // railWidth − tile = the icon side-padding (and the content card's inset).
    // Widened so the icons (and selection glass) breathe and never crowd the divider.
    var railWidth: CGFloat {
        switch self { case .superSmall: return 50; case .small: return 62; case .large: return 94; case .medium: return 76 }
    }
    var tile: CGFloat {
        switch self { case .superSmall: return 22; case .small: return 30; case .large: return 52; case .medium: return 40 }
    }
    var itemHeight: CGFloat {
        switch self { case .superSmall: return 34; case .small: return 42; case .large: return 66; case .medium: return 52 }
    }

    var label: String { self == .superSmall ? "Super small" : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

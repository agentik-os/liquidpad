import AppKit

/// Built-in native tools that live in the rail next to web apps. They use no web
/// view, so they are very light on memory and energy.
enum NativeKind: String, CaseIterable {
    case terminal, ssh, pomodoro, habits

    var title: String {
        switch self {
        case .terminal: return "Terminal"
        case .ssh:      return "SSH session"
        case .pomodoro: return "Focus"
        case .habits:   return "Habits"
        }
    }

    var symbol: String {
        switch self {
        case .terminal: return "terminal"
        case .ssh:      return "network"
        case .pomodoro: return "timer"
        case .habits:   return "flame"
        }
    }

    private var tint: NSColor {
        switch self {
        // Monochrome: distinguishable by shade alone, no colour. White glyphs read
        // on all four. [[liquidpad-project]]
        case .terminal: return NSColor(white: 0.13, alpha: 1)
        case .ssh:      return NSColor(white: 0.27, alpha: 1)
        case .pomodoro: return NSColor(white: 0.40, alpha: 1)
        case .habits:   return NSColor(white: 0.52, alpha: 1)
        }
    }

    /// A rounded, tinted icon with a white SF Symbol.
    var icon: NSImage {
        let size = NSSize(width: 128, height: 128)
        let image = NSImage(size: size)
        image.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        NSBezierPath(roundedRect: rect, xRadius: 30, yRadius: 30).addClip()
        tint.setFill()
        rect.fill()
        let cfg = NSImage.SymbolConfiguration(pointSize: 66, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        if let sym = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg) {
            let s = sym.size
            let r = NSRect(x: (size.width - s.width) / 2, y: (size.height - s.height) / 2,
                           width: s.width, height: s.height)
            sym.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
        }
        image.unlockFocus()
        image.isTemplate = false
        return image
    }

    func makeView(for app: WebApp) -> NSView {
        switch self {
        case .terminal: return TerminalApp(sshTarget: nil, appID: app.id)
        case .ssh:      return TerminalApp(sshTarget: app.url, appID: app.id)
        case .pomodoro: return PomodoroApp()
        case .habits:   return HabitsApp(storeKey: "liquidpad.habits.\(app.id.uuidString)")
        }
    }
}

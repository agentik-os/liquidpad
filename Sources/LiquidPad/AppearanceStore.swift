import AppKit

/// Central appearance / customization store. Every visual preference reads from
/// UserDefaults through here so one place defines the keys, defaults and mapping,
/// and `SlideOverController.applyAppearance()` applies them live. The accent feeds
/// `NSColor.brand` (Theme.swift) so it retints the whole UI for free.
enum Appr {
    private static let d = UserDefaults.standard

    // MARK: Glass material
    enum Material: Int, CaseIterable {
        // Order is persisted by rawValue — only APPEND new cases.
        case frosted = 0, soft, sidebar, hud, crystal, ultra
        var label: String { ["Frosted", "Soft", "Sidebar", "HUD", "Crystal", "Ultra"][rawValue] }
        var nsMaterial: NSVisualEffectView.Material {
            switch self {
            case .frosted: return .menu
            case .soft: return .popover
            case .sidebar: return .sidebar
            case .hud: return .hudWindow
            // The deep, very-translucent materials macOS uses for Notification
            // Center / the widgets popover — the "beautiful glass" look.
            case .crystal: return .underWindowBackground
            case .ultra: return .fullScreenUI
            }
        }
    }
    static var material: Material { Material(rawValue: d.integer(forKey: "lp.appr.material")) ?? .frosted }
    static func setMaterial(_ m: Material) { d.set(m.rawValue, forKey: "lp.appr.material") }

    // MARK: Blur intensity (extra Gaussian blur layered over the glass, 0 = off)
    /// NSVisualEffectView's own blur is fixed per material, so for an adjustable
    /// "more glass" feel we overlay a public CIGaussianBlur (backgroundFilters) on
    /// top of the glass. 0 disables it (no overhead).
    static var blur: Double {
        let v = d.object(forKey: "lp.appr.blur") as? Double ?? 0
        return min(40, max(0, v))
    }
    static func setBlur(_ v: Double) { d.set(v, forKey: "lp.appr.blur") }

    // MARK: Active-app selection styles

    /// The small left-edge marker on the selected app icon.
    enum SelMarker: Int, CaseIterable {
        case none = 0, bar, dot, pill, caret
        var label: String { ["None", "Bar", "Dot", "Pill", "Caret"][rawValue] }
    }
    static var selMarker: SelMarker { SelMarker(rawValue: d.integer(forKey: "lp.appr.selmarker")) ?? .bar }
    static func setSelMarker(_ m: SelMarker) { d.set(m.rawValue, forKey: "lp.appr.selmarker") }

    /// The highlight drawn behind the selected app icon.
    enum SelBackground: Int, CaseIterable {
        case none = 0, halo, frosted, solid, outline
        var label: String { ["None", "Halo", "Frosted", "Solid", "Outline"][rawValue] }
    }
    static var selBackground: SelBackground { SelBackground(rawValue: d.integer(forKey: "lp.appr.selbg")) ?? .halo }
    static func setSelBackground(_ b: SelBackground) { d.set(b.rawValue, forKey: "lp.appr.selbg") }

    // MARK: Accent
    enum Accent: Int, CaseIterable {
        case monochrome = 0, indigo, blue, teal, green, orange, pink, purple, custom
        var label: String {
            ["Mono", "Indigo", "Blue", "Teal", "Green", "Orange", "Pink", "Purple", "Custom"][rawValue]
        }
        /// nil = monochrome (dynamic black/white); otherwise a fixed color.
        var color: NSColor? {
            switch self {
            case .monochrome: return nil
            case .indigo: return NSColor(srgbRed: 0.40, green: 0.36, blue: 0.95, alpha: 1)
            case .blue:   return NSColor(srgbRed: 0.20, green: 0.52, blue: 1.00, alpha: 1)
            case .teal:   return NSColor(srgbRed: 0.13, green: 0.70, blue: 0.74, alpha: 1)
            case .green:  return NSColor(srgbRed: 0.18, green: 0.72, blue: 0.40, alpha: 1)
            case .orange: return NSColor(srgbRed: 1.00, green: 0.52, blue: 0.13, alpha: 1)
            case .pink:   return NSColor(srgbRed: 0.95, green: 0.30, blue: 0.55, alpha: 1)
            case .purple: return NSColor(srgbRed: 0.66, green: 0.34, blue: 0.92, alpha: 1)
            case .custom: return Appr.customAccentColor
            }
        }
    }
    static var accent: Accent { Accent(rawValue: d.integer(forKey: "lp.appr.accent")) ?? .monochrome }
    static func setAccent(_ a: Accent) { d.set(a.rawValue, forKey: "lp.appr.accent") }

    static var customAccentColor: NSColor {
        guard let hex = d.string(forKey: "lp.appr.accenthex"), let c = NSColor(lpHex: hex) else {
            return NSColor(srgbRed: 0.40, green: 0.36, blue: 0.95, alpha: 1)
        }
        return c
    }
    static func setCustomAccent(_ c: NSColor) {
        d.set(c.lpHexString, forKey: "lp.appr.accenthex"); setAccent(.custom)
    }

    /// The brand fill for the current appearance (drives NSColor.brand).
    static func resolvedBrand(for appearance: NSAppearance) -> NSColor {
        if let c = accent.color { return c }
        return appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .white : .black
    }
    static func resolvedOnBrand(for appearance: NSAppearance) -> NSColor {
        if accent.color != nil { return .white }
        return appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .black : .white
    }

    // MARK: Color mode
    enum ColorMode: Int, CaseIterable {
        case auto = 0, light, dark
        var label: String { ["Auto", "Light", "Dark"][rawValue] }
        var nsAppearance: NSAppearance? {
            switch self { case .auto: return nil
            case .light: return NSAppearance(named: .aqua)
            case .dark: return NSAppearance(named: .darkAqua) }
        }
        /// Rail toggle icon + tooltip.
        var railSymbol: String {
            switch self { case .auto: return "circle.lefthalf.filled"
            case .light: return "sun.max.fill"; case .dark: return "moon.fill" }
        }
        var railTip: String { "Appearance: \(label) — click to change (Auto / Light / Dark)" }
    }
    static var colorMode: ColorMode { ColorMode(rawValue: d.integer(forKey: "lp.appr.colormode")) ?? .auto }
    static func setColorMode(_ m: ColorMode) { d.set(m.rawValue, forKey: "lp.appr.colormode") }

    // MARK: Corner radius
    static var cornerRadius: CGFloat {
        let v = d.object(forKey: "lp.appr.corner") as? Double ?? 20
        return CGFloat(min(28, max(2, v)))
    }
    static func setCornerRadius(_ v: Double) { d.set(v, forKey: "lp.appr.corner") }

    // MARK: Shadow
    static var hasShadow: Bool { d.object(forKey: "lp.appr.shadow") as? Bool ?? true }
    static func setShadow(_ on: Bool) { d.set(on, forKey: "lp.appr.shadow") }

    // MARK: Reduce motion (user override OR the system accessibility setting)
    static var reduceMotion: Bool {
        if d.object(forKey: "lp.appr.reducemotion") as? Bool == true { return true }
        return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
    static func setReduceMotion(_ on: Bool) { d.set(on, forKey: "lp.appr.reducemotion") }

    // MARK: Presets — one click sets a whole coherent look.
    enum Preset: String, CaseIterable {
        case frosted = "Frosted", crystal = "Crystal", midnight = "Midnight", minimal = "Minimal", vibrant = "Vibrant"
        func apply() {
            switch self {
            case .frosted:
                setMaterial(.frosted); setAccent(.monochrome); setColorMode(.auto)
                setCornerRadius(20); setShadow(true); setBlur(0); d.set(0.92, forKey: "liquidpad.glass")
            case .crystal:
                // The deep Notification-Center / widgets glass, with extra blur.
                setMaterial(.crystal); setAccent(.indigo); setColorMode(.auto)
                setCornerRadius(22); setShadow(true); setBlur(18); d.set(0.78, forKey: "liquidpad.glass")
            case .midnight:
                setMaterial(.ultra); setAccent(.indigo); setColorMode(.dark)
                setCornerRadius(18); setShadow(true); setBlur(12); d.set(0.9, forKey: "liquidpad.glass")
            case .minimal:
                setMaterial(.soft); setAccent(.monochrome); setColorMode(.light)
                setCornerRadius(10); setShadow(false); setBlur(0); d.set(1.0, forKey: "liquidpad.glass")
            case .vibrant:
                setMaterial(.sidebar); setAccent(.purple); setColorMode(.auto)
                setCornerRadius(24); setShadow(true); setBlur(8); d.set(0.85, forKey: "liquidpad.glass")
            }
        }
    }
}

// MARK: - Hex <-> NSColor (sRGB)
extension NSColor {
    convenience init?(lpHex hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
                  blue: CGFloat(v & 0xff) / 255, alpha: 1)
    }
    var lpHexString: String {
        guard let c = usingColorSpace(.sRGB) else { return "5b5bd6" }
        return String(format: "%02x%02x%02x", Int(round(c.redComponent * 255)),
                      Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
    }
}

/// An adjustable-blur glass layer. NSVisualEffectView's blur is fixed per material,
/// so for a "more glass / Notification-Center" feel we back this view with a
/// `CABackdropLayer` (the same private layer macOS uses for its own glass) and apply
/// a `CAFilter` gaussian blur whose radius the user controls. Everything is guarded:
/// if those private classes aren't available on this OS, it degrades to a harmless
/// transparent view (no blur, no crash).
final class GlassBlurView: NSView {
    var blurRadius: Double = 0 { didSet { applyBlur() } }
    /// Gate the live backdrop capture. A CABackdropLayer re-samples whatever is behind the
    /// window every frame even with no filter, so over a full-screen video call it's a
    /// per-frame WindowServer cost. When inactive (panel hidden / occluded / unfocused) we
    /// hide the view entirely so the backdrop layer stops capturing.
    var active: Bool = true { didSet { applyBlur() } }

    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true }
    required init?(coder: NSCoder) { fatalError() }

    override func makeBackingLayer() -> CALayer {
        if let cls = NSClassFromString("CABackdropLayer") as? CALayer.Type { return cls.init() }
        return super.makeBackingLayer()
    }

    private func applyBlur() {
        guard let layer else { return }
        let on = active && blurRadius > 0.5
        isHidden = !on
        guard on,
              let filterClass = NSClassFromString("CAFilter") as? NSObject.Type else {
            layer.setValue(nil, forKey: "filters"); return
        }
        let sel = NSSelectorFromString("filterWithType:")
        guard filterClass.responds(to: sel),
              let f = filterClass.perform(sel, with: "gaussianBlur")?.takeUnretainedValue() as? NSObject else {
            layer.setValue(nil, forKey: "filters"); return
        }
        f.setValue(blurRadius, forKey: "inputRadius")
        f.setValue(true, forKey: "inputNormalizeEdges")
        layer.setValue([f], forKey: "filters")
    }
}

/// A small circular accent swatch for the Settings accent picker. Monochrome is
/// drawn as a black/white split so it reads as "no color".
final class AccentSwatch: NSView {
    private let accent: Appr.Accent
    private let selected: Bool
    private let onClick: () -> Void
    init(accent: Appr.Accent, selected: Bool, onClick: @escaping () -> Void) {
        self.accent = accent; self.selected = selected; self.onClick = onClick
        super.init(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 24).isActive = true
        heightAnchor.constraint(equalToConstant: 24).isActive = true
        toolTip = accent.label
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        let d: CGFloat = 18
        let rect = NSRect(x: (bounds.width - d) / 2, y: (bounds.height - d) / 2, width: d, height: d)
        let circle = NSBezierPath(ovalIn: rect)
        if let c = accent.color {
            c.setFill(); circle.fill()
        } else {
            // Monochrome: left half black, right half white, hairline ring.
            circle.addClip()
            NSColor.black.setFill(); NSBezierPath(rect: NSRect(x: rect.minX, y: rect.minY, width: d / 2, height: d)).fill()
            NSColor.white.setFill(); NSBezierPath(rect: NSRect(x: rect.midX, y: rect.minY, width: d / 2, height: d)).fill()
            NSGraphicsContext.current?.saveGraphicsState()
            NSGraphicsContext.current?.restoreGraphicsState()
        }
        NSColor.separatorColor.setStroke(); circle.lineWidth = 0.5; circle.stroke()
        if selected {
            let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
            ring.lineWidth = 2
            NSColor.labelColor.setStroke(); ring.stroke()
        }
    }
    override func mouseDown(with event: NSEvent) { onClick() }
}

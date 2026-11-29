import AppKit

extension NSImage {
    /// A reliably-tinted SF Symbol. IMPORTANT: drawing a TEMPLATE image manually in a
    /// custom `draw(_:)` does NOT apply the current fill color — symbols rendered that
    /// way come out near-black. Always build them with an explicit palette color so
    /// they match their labels (the cause of the dark group icon / sleep moon / DND).
    static func tinted(_ symbol: String, pointSize: CGFloat,
                       weight: NSFont.Weight = .regular, _ color: NSColor) -> NSImage? {
        let cfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
            .applying(.init(paletteColors: [color]))
        return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
    }
}

extension NSColor {
    /// Brand accent. Defaults to a clean monochrome (black in light, white in dark),
    /// but follows the user's chosen accent color (Settings → Appearance) when set,
    /// retinting the whole UI (tabs, toggles, buttons, nudges) for free.
    static let brand = NSColor(name: "brand") { appearance in
        Appr.resolvedBrand(for: appearance)
    }
    /// Foreground drawn on top of a `brand` fill — stays legible for any accent.
    static let onBrand = NSColor(name: "onBrand") { appearance in
        Appr.resolvedOnBrand(for: appearance)
    }
}

/// A reusable monochrome pill, matching the workspace tabs: solid black when
/// active (white text), subtle text + hover wash when not. Used for tabs,
/// filter chips, and action buttons so the whole app shares one button look.
final class PillButton: NSView {
    var onClick: (() -> Void)?
    /// Selected state (for tabs / toggle chips).
    var isOn = false { didSet { needsDisplay = true } }
    /// A standalone action button keeps a faint resting background so it always
    /// reads as tappable (vs. a toggle chip which is transparent when off).
    var isActionButton = false { didSet { needsDisplay = true } }

    var title: String { didSet { needsDisplay = true; invalidateIntrinsicContentSize() } }
    private var hover = false { didSet { needsDisplay = true } }

    init(_ title: String, isActionButton: Bool = false, target: AnyObject? = nil, action: Selector? = nil) {
        self.title = title
        self.isActionButton = isActionButton
        super.init(frame: .zero)
        wantsLayer = true
        if let target, let action {
            onClick = { [weak target] in _ = target?.perform(action, with: self) }
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    private var font: NSFont { .systemFont(ofSize: 12.5, weight: isOn ? .semibold : .medium) }

    override var intrinsicContentSize: NSSize {
        let w = (title as NSString).size(withAttributes: [.font: font]).width
        return NSSize(width: ceil(w) + 26, height: 28)
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.height / 2
        let path = NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r)
        if isOn {
            NSColor.brand.setFill(); path.fill()
        } else if hover {
            NSColor.labelColor.withAlphaComponent(0.10).setFill(); path.fill()
        } else if isActionButton {
            NSColor.labelColor.withAlphaComponent(0.05).setFill(); path.fill()
        }
        let p = NSMutableParagraphStyle(); p.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: isOn ? NSColor.onBrand : (isActionButton ? NSColor.labelColor : NSColor.secondaryLabelColor),
            .paragraphStyle: p,
        ]
        let s = (title as NSString).size(withAttributes: attrs)
        (title as NSString).draw(in: NSRect(x: 0, y: (bounds.height - s.height) / 2,
                                            width: bounds.width, height: s.height), withAttributes: attrs)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hover = true }
    override func mouseExited(with event: NSEvent) { hover = false }
    override func mouseDown(with event: NSEvent) { onClick?() }
}

/// A minimal black/white toggle (replaces NSSwitch, whose on-state is the system
/// blue accent we can't override). Exposes `state` so existing handlers keep
/// reading `sender.state`.
final class MonoToggle: NSControl {
    private(set) var on: Bool
    var state: NSControl.StateValue {
        get { on ? .on : .off }
        set { on = (newValue == .on); needsDisplay = true }
    }

    init(on: Bool, target: AnyObject?, action: Selector?) {
        self.on = on
        super.init(frame: NSRect(x: 0, y: 0, width: 38, height: 22))
        self.target = target
        self.action = action
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { NSSize(width: 38, height: 22) }

    override func draw(_ dirtyRect: NSRect) {
        let track = bounds.insetBy(dx: 1, dy: 1)
        let r = track.height / 2
        let path = NSBezierPath(roundedRect: track, xRadius: r, yRadius: r)
        (on ? NSColor.brand : NSColor.tertiaryLabelColor.withAlphaComponent(0.35)).setFill()
        path.fill()
        let d = track.height - 4
        let kx = on ? track.maxX - d - 2 : track.minX + 2
        let knob = NSBezierPath(ovalIn: NSRect(x: kx, y: track.minY + 2, width: d, height: d))
        NSColor.white.setFill()
        knob.fill()
    }

    override func mouseDown(with event: NSEvent) {
        on.toggle()
        needsDisplay = true
        sendAction(action, to: target)
    }
}

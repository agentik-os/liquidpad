import AppKit

/// A small status dot at the bottom-left of the panel that toggles whether the
/// panel auto-closes when it loses focus. Green = auto-close on; grey = stays
/// open (pinned). Click to toggle.
final class AutoCloseDot: NSView {
    var isOn: Bool { didSet { needsDisplay = true; updateTip() } }
    var onToggle: () -> Void = {}
    private var hovering = false { didSet { needsDisplay = true } }

    init(isOn: Bool) {
        self.isOn = isOn
        super.init(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
        wantsLayer = true
        updateTip()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func updateTip() {
        toolTip = isOn ? "Auto-close: on — panel hides when it loses focus" : "Auto-close: off — panel stays open"
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseUp(with event: NSEvent) { onToggle() }

    override func draw(_ dirtyRect: NSRect) {
        let d: CGFloat = 10
        let rect = NSRect(x: (bounds.width - d) / 2, y: (bounds.height - d) / 2, width: d, height: d)
        let fill: NSColor = isOn ? .labelColor : NSColor.tertiaryLabelColor
        if isOn {
            // soft monochrome halo
            NSColor.labelColor.withAlphaComponent(hovering ? 0.22 : 0.14).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: -4, dy: -4)).fill()
        } else if hovering {
            NSColor.white.withAlphaComponent(0.10).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: -4, dy: -4)).fill()
        }
        fill.setFill()
        NSBezierPath(ovalIn: rect).fill()
    }
}

import AppKit

/// A capsule button in the Liquid Glass spirit: pill shape, soft specular border,
/// an accent ("prominent") fill or a translucent glass fill, with hover + press
/// feedback. Used for primary actions across the in-panel overlays.
final class GlassCapsuleButton: NSButton {
    private let accent: Bool
    private var hovering = false { didSet { refresh() } }

    init(title: String, accent: Bool) {
        self.accent = accent
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        wantsLayer = true
        bezelStyle = .regularSquare
        font = .systemFont(ofSize: 13, weight: .semibold)
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        // .onBrand, not .white: with the default monochrome accent the brand fill is
        // WHITE in dark mode, so a hard-coded white label disappeared into the pill.
        contentTintColor = accent ? .onBrand : .labelColor
        setTitle(title)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    func setTitle(_ s: String) {
        let color: NSColor = accent ? .onBrand : .labelColor
        attributedTitle = NSAttributedString(string: s, attributes: [
            .foregroundColor: color,
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
        ])
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = min(bounds.height / 2, 18)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override var isEnabled: Bool { didSet { refresh() } }

    /// Layer colors must re-resolve when the appearance changes: the panel can FORCE
    /// light/dark away from the system theme, and a plain `.cgColor` taken at init
    /// resolves with the SYSTEM appearance — which painted a black brand pill under
    /// a black (panel-resolved) label in a forced-dark panel.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }

    private func refresh() {
        guard let layer else { return }
        let on = isEnabled
        effectiveAppearance.performAsCurrentDrawingAppearance {
            if accent {
                let base = NSColor.brand
                layer.backgroundColor = base.withAlphaComponent(on ? (hovering ? 1.0 : 0.92) : 0.4).cgColor
                layer.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
                layer.shadowColor = base.cgColor
                layer.shadowOpacity = on ? 0.35 : 0
                layer.shadowRadius = 8
                layer.shadowOffset = CGSize(width: 0, height: 2)
            } else {
                layer.backgroundColor = NSColor.white.withAlphaComponent(hovering ? 0.16 : 0.10).cgColor
                layer.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
            }
        }
        alphaValue = on ? 1 : 0.7
    }
}

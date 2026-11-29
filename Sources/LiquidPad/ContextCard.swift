import AppKit

struct ContextAction {
    let title: String
    let symbol: String
    let destructive: Bool
    let handler: () -> Void
}

/// One clickable row in the context card (icon + label, hover highlight).
private final class ContextRow: NSView {
    private let action: ContextAction
    private var hovering = false { didSet { needsDisplay = true } }

    init(_ action: ContextAction) {
        self.action = action
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 34).isActive = true

        let tint: NSColor = action.destructive ? .systemRed : .labelColor
        let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        let icon = NSImageView(image: NSImage(systemSymbolName: action.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg) ?? NSImage())
        icon.contentTintColor = tint
        let label = NSTextField(labelWithString: action.title)
        label.font = .systemFont(ofSize: 13)
        label.textColor = tint
        let row = NSStackView(views: [icon, label])
        row.orientation = .horizontal; row.alignment = .centerY; row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 18),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseUp(with event: NSEvent) { action.handler() }

    override func draw(_ dirtyRect: NSRect) {
        guard hovering else { return }
        (action.destructive ? NSColor.systemRed : NSColor.brand).withAlphaComponent(0.14).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 6, dy: 2), xRadius: 7, yRadius: 7).fill()
    }
}

/// A clean card shown on right-click: app icon + name + host, then actions.
final class ContextCardView: NSView {
    private let iconView = NSImageView()
    func setIcon(_ image: NSImage?) { if let image { iconView.image = image } }

    init(app: WebApp, iconImage: NSImage?, subtitle: String, actions: [ContextAction]) {
        super.init(frame: .zero)
        wantsLayer = true

        let glass = NSVisualEffectView()
        glass.material = .menu; glass.blendingMode = .behindWindow; glass.state = .active
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

        iconView.wantsLayer = true
        iconView.layer?.cornerRadius = 9
        iconView.layer?.masksToBounds = true
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.image = iconImage
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let name = NSTextField(labelWithString: app.name)
        name.font = .systemFont(ofSize: 14, weight: .semibold)
        name.lineBreakMode = .byTruncatingTail
        let host = NSTextField(labelWithString: subtitle)
        host.font = .systemFont(ofSize: 11)
        host.textColor = .secondaryLabelColor
        host.lineBreakMode = .byTruncatingMiddle
        let text = NSStackView(views: [name, host])
        text.orientation = .vertical; text.alignment = .leading; text.spacing = 1

        let head = NSStackView(views: [iconView, text])
        head.orientation = .horizontal; head.alignment = .centerY; head.spacing = 12
        head.translatesAutoresizingMaskIntoConstraints = false

        let rows = NSStackView(views: actions.map { ContextRow($0) })
        rows.orientation = .vertical; rows.alignment = .leading; rows.spacing = 1
        rows.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [head, rows])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 12, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor), glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor), glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 38), iconView.heightAnchor.constraint(equalToConstant: 38),
            stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor), stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            widthAnchor.constraint(equalToConstant: 260),
            head.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28),
            rows.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

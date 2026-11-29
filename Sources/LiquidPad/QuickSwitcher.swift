import AppKit

/// A ⌘Tab-style heads-up switcher for apps. Held-modifier UX: while ⌥ is down,
/// each Tab advances the highlight through recently-used apps; releasing ⌥ opens
/// the highlighted app. Purely visual — the controller drives selection and owns
/// the key/flags monitoring.
final class QuickSwitchView: NSView {
    private let items: [(app: WebApp, icon: NSImage?)]
    private var index: Int
    private var tiles: [NSView] = []
    private let label = NSTextField(labelWithString: "")
    private let tileSize: CGFloat = 56

    init(items: [(app: WebApp, icon: NSImage?)], index: Int) {
        self.items = items
        self.index = index
        super.init(frame: .zero)
        wantsLayer = true
        build()
        highlight()
    }
    required init?(coder: NSCoder) { fatalError() }

    var selectedApp: WebApp? { items.indices.contains(index) ? items[index].app : nil }

    func advance(by delta: Int) {
        guard !items.isEmpty else { return }
        index = ((index + delta) % items.count + items.count) % items.count
        highlight()
    }

    private func build() {
        let glass = NSVisualEffectView()
        glass.material = .hudWindow; glass.blendingMode = .behindWindow; glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 22; glass.layer?.cornerCurve = .continuous; glass.layer?.masksToBounds = true
        glass.layer?.borderWidth = 1
        glass.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        glass.addSubview(row)

        for (app, icon) in items {
            let tile = NSView()
            tile.wantsLayer = true
            tile.layer?.cornerRadius = 14; tile.layer?.cornerCurve = .continuous
            tile.translatesAutoresizingMaskIntoConstraints = false
            let iv = NSImageView()
            iv.image = icon ?? NSImage(systemSymbolName: app.nativeKind?.symbol ?? "globe", accessibilityDescription: nil)
            iv.imageScaling = .scaleProportionallyUpOrDown
            iv.wantsLayer = true
            iv.layer?.cornerRadius = 10; iv.layer?.masksToBounds = true
            iv.translatesAutoresizingMaskIntoConstraints = false
            tile.addSubview(iv)
            NSLayoutConstraint.activate([
                tile.widthAnchor.constraint(equalToConstant: tileSize),
                tile.heightAnchor.constraint(equalToConstant: tileSize),
                iv.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
                iv.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
                iv.widthAnchor.constraint(equalToConstant: tileSize - 14),
                iv.heightAnchor.constraint(equalToConstant: tileSize - 14),
            ])
            tiles.append(tile)
            row.addArrangedSubview(tile)
        }

        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        glass.addSubview(label)

        NSLayoutConstraint.activate([
            glass.centerXAnchor.constraint(equalTo: centerXAnchor),
            glass.centerYAnchor.constraint(equalTo: centerYAnchor),
            glass.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 16),
            glass.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),

            row.topAnchor.constraint(equalTo: glass.topAnchor, constant: 18),
            row.leadingAnchor.constraint(equalTo: glass.leadingAnchor, constant: 18),
            row.trailingAnchor.constraint(equalTo: glass.trailingAnchor, constant: -18),

            label.topAnchor.constraint(equalTo: row.bottomAnchor, constant: 12),
            label.leadingAnchor.constraint(equalTo: glass.leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: glass.trailingAnchor, constant: -14),
            label.bottomAnchor.constraint(equalTo: glass.bottomAnchor, constant: -16),
        ])
    }

    private func highlight() {
        for (i, tile) in tiles.enumerated() {
            let on = (i == index)
            tile.layer?.backgroundColor = on ? NSColor.brand.withAlphaComponent(0.28).cgColor : NSColor.clear.cgColor
            tile.layer?.borderWidth = on ? 2 : 0
            tile.layer?.borderColor = on ? NSColor.brand.cgColor : NSColor.clear.cgColor
        }
        if items.indices.contains(index) { label.stringValue = items[index].app.name }
    }
}

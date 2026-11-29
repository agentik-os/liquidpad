import AppKit

// MARK: - Scenes model & storage

/// A workspace scene: a saved set of app IDs plus which one should be active.
struct WorkspaceScene: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var appIDs: [UUID]
    var activeID: UUID?

    init(id: UUID = UUID(), name: String, appIDs: [UUID], activeID: UUID?) {
        self.id = id
        self.name = name
        self.appIDs = appIDs
        self.activeID = activeID
    }
}

/// Persists scenes in UserDefaults under "liquidpad.scenes".
enum ScenesStore {
    static let key = "liquidpad.scenes"

    static func load() -> [WorkspaceScene] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let scenes = try? JSONDecoder().decode([WorkspaceScene].self, from: data)
        else { return [] }
        return scenes
    }

    static func save(_ scenes: [WorkspaceScene]) {
        guard let data = try? JSONEncoder().encode(scenes) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Palette action

/// One runnable row in the command palette.
struct PaletteAction {
    let title: String
    let subtitle: String
    let symbol: String
    let handler: () -> Void
}

// MARK: - Command palette overlay

/// A centred glass overlay (⌘K) with a search field and a live-filtered list of
/// actions: jump to any app/board, add app, settings, feedback, and saved scenes.
/// Arrow keys move the highlight, Enter runs it, Esc closes. Mounted via
/// `mountOverlay` like the other in-panel overlays.
final class CommandPaletteOverlay: NSView {
    private let onClose: () -> Void
    /// Asks the host for the (possibly re-built) action list — e.g. after a scene
    /// is saved, so the new "Open scene:" row appears immediately.
    private let actionsProvider: () -> [PaletteAction]
    /// Prompts (inline) for a scene name and saves the current workspace as a scene.
    private let onSaveScene: (String) -> Void

    let searchField = LiquidTextField(placeholder: "Type a command or app…")

    private let scroll = NSScrollView()
    private let rowsStack = NSStackView()
    private var all: [PaletteAction] = []
    private var filtered: [PaletteAction] = []
    private var rowViews: [PaletteRow] = []
    private var highlight = 0

    /// Inline "name your scene" mode.
    private var namingScene = false
    private let title = NSTextField(labelWithString: "Command Palette")

    init(actions: @escaping () -> [PaletteAction],
         onSaveScene: @escaping (String) -> Void,
         onClose: @escaping () -> Void) {
        self.actionsProvider = actions
        self.onSaveScene = onSaveScene
        self.onClose = onClose
        super.init(frame: .zero)
        wantsLayer = true
        build()
        reloadActions()
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Re-pulls the action list from the host and re-filters with current query.
    func reloadActions() {
        all = actionsProvider()
        applyFilter()
    }

    private func build() {
        // Full-bleed glass backdrop (matches Feedback/Settings overlays).
        let glass = NSVisualEffectView()
        glass.material = .underWindowBackground; glass.blendingMode = .behindWindow; glass.state = .active
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

        // Floating glass card, centred.
        let card = NSView()
        card.wantsLayer = true
        card.layer?.cornerRadius = 20
        card.layer?.cornerCurve = .continuous
        card.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.55).cgColor
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        let cardGlass = NSVisualEffectView()
        cardGlass.material = .menu; cardGlass.blendingMode = .behindWindow; cardGlass.state = .active
        cardGlass.wantsLayer = true
        cardGlass.layer?.cornerRadius = 20
        cardGlass.layer?.cornerCurve = .continuous
        cardGlass.layer?.masksToBounds = true
        cardGlass.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(cardGlass)
        addSubview(card)

        title.font = .systemFont(ofSize: 12, weight: .semibold)
        title.textColor = .secondaryLabelColor
        title.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(title)

        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close") ?? NSImage(),
                             target: self, action: #selector(closeTapped))
        close.isBordered = false; close.contentTintColor = .tertiaryLabelColor
        close.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(close)

        searchField.field.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(searchField)

        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 4, left: 0, bottom: 4, right: 0)
        scroll.translatesAutoresizingMaskIntoConstraints = false

        rowsStack.orientation = .vertical
        rowsStack.spacing = 2
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        let doc = FlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(rowsStack)
        scroll.documentView = doc
        card.addSubview(scroll)

        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor), glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor), glass.trailingAnchor.constraint(equalTo: trailingAnchor),

            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),

            cardGlass.topAnchor.constraint(equalTo: card.topAnchor), cardGlass.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            cardGlass.leadingAnchor.constraint(equalTo: card.leadingAnchor), cardGlass.trailingAnchor.constraint(equalTo: card.trailingAnchor),

            title.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            title.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            close.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            close.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            close.widthAnchor.constraint(equalToConstant: 20), close.heightAnchor.constraint(equalToConstant: 20),

            searchField.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 10),
            searchField.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            searchField.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),

            scroll.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            scroll.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            scroll.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
            scroll.heightAnchor.constraint(equalToConstant: 340),

            doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            rowsStack.topAnchor.constraint(equalTo: doc.topAnchor),
            rowsStack.leadingAnchor.constraint(equalTo: doc.leadingAnchor, constant: 6),
            rowsStack.trailingAnchor.constraint(equalTo: doc.trailingAnchor, constant: -6),
            rowsStack.bottomAnchor.constraint(equalTo: doc.bottomAnchor),
        ])
    }

    // MARK: Filtering & rendering

    private func applyFilter() {
        let q = searchField.stringValue.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty {
            filtered = all
        } else {
            filtered = all.filter {
                $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q)
            }
        }
        highlight = filtered.isEmpty ? 0 : min(highlight, filtered.count - 1)
        renderRows()
    }

    private func renderRows() {
        rowViews.forEach { $0.removeFromSuperview() }
        rowViews.removeAll()
        for (i, action) in filtered.enumerated() {
            let row = PaletteRow(action: action)
            row.onClick = { [weak self] in self?.run(i) }
            row.onHover = { [weak self] in self?.setHighlight(i, scroll: false) }
            row.translatesAutoresizingMaskIntoConstraints = false
            row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
            rowsStack.addArrangedSubview(row)
            rowViews.append(row)
        }
        syncHighlight()
    }

    private func setHighlight(_ i: Int, scroll: Bool) {
        guard !filtered.isEmpty else { return }
        highlight = max(0, min(i, filtered.count - 1))
        syncHighlight()
        if scroll, let row = rowViews[safe: highlight] { row.scrollToVisible(row.bounds) }
    }

    private func syncHighlight() {
        for (i, r) in rowViews.enumerated() { r.isHighlighted = (i == highlight) }
    }

    private func run(_ i: Int) {
        guard let action = filtered[safe: i] else { return }
        action.handler()
    }

    // MARK: Inline scene naming

    /// Switches the field into "name your scene" mode; Enter saves, Esc cancels.
    func beginNamingScene() {
        namingScene = true
        searchField.stringValue = ""
        searchField.placeholder = "Name this scene, then press Return…"
        title.stringValue = "Save current as scene"
        filtered = []
        renderRows()
        window?.makeFirstResponder(searchField.field)
    }

    private func cancelNamingScene() {
        namingScene = false
        searchField.stringValue = ""
        searchField.placeholder = "Type a command or app…"
        title.stringValue = "Command Palette"
        applyFilter()
    }

    private func commitNamingScene() {
        let name = searchField.stringValue.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { NSSound.beep(); return }
        namingScene = false
        searchField.stringValue = ""
        searchField.placeholder = "Type a command or app…"
        title.stringValue = "Command Palette"
        onSaveScene(name)            // host saves & may reload the palette
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53:  // Esc
            if namingScene { cancelNamingScene() } else { onClose() }
        case 125: // Down
            setHighlight(highlight + 1, scroll: true)
        case 126: // Up
            setHighlight(highlight - 1, scroll: true)
        case 36, 76: // Return / Enter
            if namingScene { commitNamingScene() } else { run(highlight) }
        default:
            super.keyDown(with: event)
        }
    }

    @objc private func closeTapped() { onClose() }
}

extension CommandPaletteOverlay: NSTextFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        if !namingScene { highlight = 0; applyFilter() }
    }

    /// Route arrow/return/esc out of the text field so the list responds.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)):
            if !namingScene { setHighlight(highlight + 1, scroll: true) }; return true
        case #selector(NSResponder.moveUp(_:)):
            if !namingScene { setHighlight(highlight - 1, scroll: true) }; return true
        case #selector(NSResponder.insertNewline(_:)):
            if namingScene { commitNamingScene() } else { run(highlight) }; return true
        case #selector(NSResponder.cancelOperation(_:)):
            if namingScene { cancelNamingScene() } else { onClose() }; return true
        default:
            return false
        }
    }
}

// MARK: - Row view

private final class PaletteRow: NSView {
    var onClick: () -> Void = {}
    var onHover: () -> Void = {}
    var isHighlighted = false { didSet { needsDisplay = true } }

    private let icon = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subLabel = NSTextField(labelWithString: "")
    private var tracking: NSTrackingArea?

    init(action: PaletteAction) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.cornerCurve = .continuous

        let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        icon.image = NSImage(systemSymbolName: action.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
        icon.contentTintColor = .labelColor
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)

        titleLabel.stringValue = action.title
        titleLabel.font = .systemFont(ofSize: 13)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        subLabel.stringValue = action.subtitle
        subLabel.font = .systemFont(ofSize: 11)
        subLabel.textColor = .tertiaryLabelColor
        subLabel.lineBreakMode = .byTruncatingTail
        subLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(subLabel)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 40),
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            subLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            subLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: subLabel.leadingAnchor, constant: -8),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(t); tracking = t
    }
    override func mouseEntered(with event: NSEvent) { onHover() }
    override func mouseUp(with event: NSEvent) { onClick() }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if isHighlighted {
            NSColor.brand.withAlphaComponent(0.16).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
        }
    }
}

// MARK: - Small helpers

/// A top-left-origin view so the rows stack reads top-down inside the scroll view.
private final class FlippedView: NSView { override var isFlipped: Bool { true } }

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

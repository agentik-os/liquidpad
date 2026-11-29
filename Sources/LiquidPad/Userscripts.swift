import AppKit

/// Per-app custom scripts — a lightweight, native stand-in for browser extensions.
///
/// WKWebView can't load Chrome/Safari extensions, but it can inject arbitrary
/// JavaScript into a page. Each app can carry one user script (JS, and CSS via JS)
/// that runs at documentEnd on every load of that app. Stored per app id so it
/// travels with the app (and through cloud sync, which serialises UserDefaults).
enum UserscriptStore {
    private static let key = "liquidpad.userscripts.v1"

    private static func all() -> [String: String] {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]
    }

    static func get(_ id: UUID) -> String { all()[id.uuidString] ?? "" }

    static func set(_ code: String, for id: UUID) {
        var d = all()
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { d.removeValue(forKey: id.uuidString) } else { d[id.uuidString] = code }
        UserDefaults.standard.set(d, forKey: key)
        CloudSync.shared.localChanged()
    }

    static func has(_ id: UUID) -> Bool { !get(id).isEmpty }

    /// Wrap user code so a thrown error can never break the host page.
    static func wrapped(_ code: String) -> String {
        "(function(){try{\n\(code)\n}catch(e){console.error('[LiquidPad userscript]',e);}})();"
    }
}

/// Glass editor for an app's custom script. Mirrors FeedbackOverlay's styling.
final class ScriptEditorOverlay: NSView {
    private let appName: String
    private let onApply: (String) -> Void
    private let onClose: () -> Void
    private let textView = NSTextView()

    init(appName: String, initial: String, onApply: @escaping (String) -> Void, onClose: @escaping () -> Void) {
        self.appName = appName
        self.onApply = onApply
        self.onClose = onClose
        super.init(frame: .zero)
        wantsLayer = true
        build(initial: initial)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func build(initial: String) {
        let glass = NSVisualEffectView()
        glass.material = .underWindowBackground; glass.blendingMode = .behindWindow; glass.state = .active
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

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
        cardGlass.layer?.cornerRadius = 20; cardGlass.layer?.cornerCurve = .continuous; cardGlass.layer?.masksToBounds = true
        cardGlass.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(cardGlass)
        addSubview(card)

        let title = NSTextField(labelWithString: "Custom script — \(appName)")
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        title.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(title)

        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close") ?? NSImage(),
                             target: self, action: #selector(closeTapped))
        close.isBordered = false; close.contentTintColor = .tertiaryLabelColor
        close.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(close)

        let hint = NSTextField(labelWithString: "JavaScript, runs after each page load. Inject CSS too — e.g.\ndocument.head.insertAdjacentHTML('beforeend','<style>.ads{display:none}</style>')")
        hint.font = .systemFont(ofSize: 11); hint.textColor = .secondaryLabelColor
        hint.maximumNumberOfLines = 2
        hint.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(hint)

        let editorBox = NSView()
        editorBox.wantsLayer = true
        editorBox.layer?.cornerRadius = 12; editorBox.layer?.cornerCurve = .continuous
        editorBox.layer?.backgroundColor = NSColor.textBackgroundColor.withAlphaComponent(0.5).cgColor
        editorBox.layer?.borderWidth = 1
        editorBox.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.5).cgColor
        editorBox.translatesAutoresizingMaskIntoConstraints = false
        let scroll = NSScrollView()
        scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.borderType = .noBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false
        textView.isRichText = false
        textView.drawsBackground = false
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.textContainerInset = NSSize(width: 8, height: 10)
        textView.string = initial
        scroll.documentView = textView
        editorBox.addSubview(scroll)
        card.addSubview(editorBox)

        let apply = GlassCapsuleButton(title: "Apply", accent: true)
        apply.keyEquivalent = "\r"
        apply.target = self; apply.action = #selector(applyTapped)
        apply.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(apply)

        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor), glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor), glass.trailingAnchor.constraint(equalTo: trailingAnchor),

            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),

            cardGlass.topAnchor.constraint(equalTo: card.topAnchor), cardGlass.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            cardGlass.leadingAnchor.constraint(equalTo: card.leadingAnchor), cardGlass.trailingAnchor.constraint(equalTo: card.trailingAnchor),

            title.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            title.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            title.trailingAnchor.constraint(equalTo: close.leadingAnchor, constant: -8),
            close.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            close.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            close.widthAnchor.constraint(equalToConstant: 22), close.heightAnchor.constraint(equalToConstant: 22),

            hint.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 6),
            hint.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            hint.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),

            editorBox.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 12),
            editorBox.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            editorBox.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            editorBox.heightAnchor.constraint(equalToConstant: 180),
            scroll.topAnchor.constraint(equalTo: editorBox.topAnchor, constant: 2),
            scroll.bottomAnchor.constraint(equalTo: editorBox.bottomAnchor, constant: -2),
            scroll.leadingAnchor.constraint(equalTo: editorBox.leadingAnchor, constant: 2),
            scroll.trailingAnchor.constraint(equalTo: editorBox.trailingAnchor, constant: -2),

            apply.topAnchor.constraint(equalTo: editorBox.bottomAnchor, constant: 16),
            apply.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            apply.heightAnchor.constraint(equalToConstant: 34),
            apply.widthAnchor.constraint(greaterThanOrEqualToConstant: 110),
            apply.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),
        ])
    }

    @objc private func closeTapped() { onClose() }
    @objc private func applyTapped() { onApply(textView.string) }
}

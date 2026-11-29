import AppKit

/// A glass shortcut-recorder card that matches LiquidPad's aesthetic (frosted card,
/// rounded corners, hairline border, full-width controls, accent Done) — used instead
/// of a plain NSAlert when assigning a jump shortcut to an app or a terminal tab.
///
/// Self-contained: add it as a subview filling any host (the panel overlay, or a terminal
/// board). The host wires cleanup inside the closures (e.g. dismissOverlay / removeFromSuperview).
final class GlassShortcutCard: NSView {
    private let recorder: ShortcutRecorderButton
    private var captured: Shortcut?
    private let onDone: (Shortcut?) -> Void
    private let onRemove: (() -> Void)?
    private let onCancel: () -> Void

    init(title: String, subtitle: String, icon: NSImage?, current: Shortcut?,
         onDone: @escaping (Shortcut?) -> Void, onRemove: (() -> Void)?, onCancel: @escaping () -> Void) {
        self.recorder = ShortcutRecorderButton(shortcut: current
            ?? Shortcut(keyCode: 0, modifiers: 0, display: "Click, then press keys"))
        self.captured = current
        self.onDone = onDone
        self.onRemove = onRemove
        self.onCancel = onCancel
        super.init(frame: .zero)
        wantsLayer = true
        build(title: title, subtitle: subtitle, icon: icon, hasExisting: onRemove != nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func build(title: String, subtitle: String, icon: NSImage?, hasExisting: Bool) {
        // Dim backdrop — clicking outside the card cancels.
        let backdrop = RenameBackdrop()
        backdrop.onClick = { [weak self] in self?.onCancel() }
        backdrop.wantsLayer = true
        backdrop.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.28).cgColor
        backdrop.translatesAutoresizingMaskIntoConstraints = false
        addSubview(backdrop)

        let card = NSVisualEffectView()
        card.material = .popover; card.blendingMode = .withinWindow; card.state = .active
        card.wantsLayer = true
        card.layer?.cornerRadius = 18; card.layer?.cornerCurve = .continuous; card.layer?.masksToBounds = true
        card.layer?.borderWidth = 1; card.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        let iconView = NSImageView()
        if let icon {
            iconView.image = icon
            iconView.wantsLayer = true
            iconView.layer?.cornerRadius = 10; iconView.layer?.cornerCurve = .continuous; iconView.layer?.masksToBounds = true
        } else {
            iconView.image = NSImage(systemSymbolName: "command", accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 24, weight: .semibold))
            iconView.contentTintColor = .brand
        }
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.widthAnchor.constraint(equalToConstant: 46).isActive = true
        iconView.heightAnchor.constraint(equalToConstant: 46).isActive = true

        let titleL = NSTextField(labelWithString: title)
        titleL.font = .systemFont(ofSize: 15, weight: .semibold)
        titleL.alignment = .center; titleL.lineBreakMode = .byTruncatingTail; titleL.maximumNumberOfLines = 1

        let subL = NSTextField(labelWithString: subtitle)
        subL.font = .systemFont(ofSize: 11.5); subL.textColor = .secondaryLabelColor
        subL.alignment = .center; subL.lineBreakMode = .byWordWrapping; subL.maximumNumberOfLines = 3
        subL.preferredMaxLayoutWidth = 248

        // Full-width recorder — the main control.
        recorder.onCapture = { [weak self] in self?.captured = $0 }
        recorder.translatesAutoresizingMaskIntoConstraints = false
        recorder.heightAnchor.constraint(equalToConstant: 36).isActive = true

        // Action row: [Remove?] · Cancel · Done — full width, evenly split.
        let cancel = GlassCapsuleButton(title: "Cancel", accent: false)
        cancel.target = self; cancel.action = #selector(cancelTapped)
        cancel.heightAnchor.constraint(equalToConstant: 32).isActive = true
        let done = GlassCapsuleButton(title: "Done", accent: true)
        done.target = self; done.action = #selector(doneTapped)
        done.heightAnchor.constraint(equalToConstant: 32).isActive = true
        var buttons: [NSView] = [cancel, done]
        if hasExisting {
            let remove = GlassCapsuleButton(title: "Remove", accent: false)
            remove.target = self; remove.action = #selector(removeTapped)
            remove.heightAnchor.constraint(equalToConstant: 32).isActive = true
            buttons.insert(remove, at: 0)
        }
        let buttonRow = NSStackView(views: buttons)
        buttonRow.orientation = .horizontal; buttonRow.distribution = .fillEqually; buttonRow.spacing = 8
        buttonRow.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [iconView, titleL, subL, recorder, buttonRow])
        stack.orientation = .vertical; stack.alignment = .centerX; stack.spacing = 12
        stack.setCustomSpacing(8, after: iconView)
        stack.setCustomSpacing(6, after: titleL)
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            backdrop.topAnchor.constraint(equalTo: topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: bottomAnchor),
            backdrop.leadingAnchor.constraint(equalTo: leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 300),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
            recorder.leadingAnchor.constraint(equalTo: stack.leadingAnchor),
            recorder.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
            buttonRow.leadingAnchor.constraint(equalTo: stack.leadingAnchor),
            buttonRow.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
        ])
    }

    @objc private func doneTapped() { onDone(captured) }
    @objc private func removeTapped() { onRemove?() }
    @objc private func cancelTapped() { onCancel() }
}

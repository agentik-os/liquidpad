import AppKit

/// A friendly first-launch onboarding shown once: a few steps explaining the
/// shortcut, workspaces, and how to add apps/tools. Mounted like the other
/// in-panel overlays.
final class OnboardingOverlay: NSView {
    struct Step { let symbol: String; let title: String; let body: String }

    private let onDone: () -> Void
    private let steps: [Step]
    private var index = 0

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let dots = NSStackView()
    private let nextButton = GlassCapsuleButton(title: "Next", accent: true)
    private let skipButton = NSButton(title: "Skip", target: nil, action: nil)

    init(shortcut: String, onDone: @escaping () -> Void) {
        self.onDone = onDone
        self.steps = [
            Step(symbol: "sidebar.trailing",
                 title: "Slide it in, slide it out",
                 body: "Press \(shortcut) anywhere to bring LiquidPad in from the edge — and again to dismiss it. You can change the shortcut in Settings."),
            Step(symbol: "rectangle.split.2x1",
                 title: "Apps, tools & workspaces",
                 body: "Hit the + to add 500+ web apps or built-in tools (terminal, SSH, tasks, habits…). Drag one app onto another to make a Workspace — several apps side-by-side as Kanban panels."),
            Step(symbol: "command",
                 title: "Power moves",
                 body: "Step through workspaces with ⌘⌥← / ⌘⌥→ (and ⌘⌥↑ / ⌘⌥↓ between apps), press ⌘K for the command palette, right-click an app for its options, and open Settings to tune everything."),
        ]
        super.init(frame: .zero)
        wantsLayer = true
        build()
        render()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        let glass = NSVisualEffectView()
        glass.material = .underWindowBackground; glass.blendingMode = .behindWindow; glass.state = .active
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

        let card = NSView()
        card.wantsLayer = true
        card.layer?.cornerRadius = 20
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        let cardGlass = NSVisualEffectView()
        cardGlass.material = .menu; cardGlass.blendingMode = .behindWindow; cardGlass.state = .active
        cardGlass.wantsLayer = true; cardGlass.layer?.cornerRadius = 20; cardGlass.layer?.cornerCurve = .continuous
        cardGlass.layer?.masksToBounds = true
        cardGlass.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(cardGlass)
        addSubview(card)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentTintColor = .brand
        let iconWrap = NSView()
        iconWrap.wantsLayer = true
        iconWrap.layer?.cornerRadius = 16
        iconWrap.layer?.backgroundColor = NSColor.brand.withAlphaComponent(0.14).cgColor
        iconWrap.translatesAutoresizingMaskIntoConstraints = false
        iconWrap.addSubview(iconView)

        titleLabel.font = .systemFont(ofSize: 19, weight: .semibold)
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        bodyLabel.font = .systemFont(ofSize: 13)
        bodyLabel.textColor = .secondaryLabelColor
        bodyLabel.alignment = .center
        bodyLabel.preferredMaxLayoutWidth = 320
        bodyLabel.translatesAutoresizingMaskIntoConstraints = false

        dots.orientation = .horizontal; dots.spacing = 7
        dots.translatesAutoresizingMaskIntoConstraints = false
        for _ in steps { dots.addArrangedSubview(makeDot()) }

        skipButton.isBordered = false
        skipButton.attributedTitle = NSAttributedString(string: "Skip", attributes: [
            .foregroundColor: NSColor.secondaryLabelColor, .font: NSFont.systemFont(ofSize: 12)])
        skipButton.target = self; skipButton.action = #selector(finish)
        skipButton.translatesAutoresizingMaskIntoConstraints = false

        nextButton.target = self; nextButton.action = #selector(next)
        nextButton.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [iconWrap, titleLabel, bodyLabel, dots])
        stack.orientation = .vertical; stack.alignment = .centerX; stack.spacing = 16
        stack.setCustomSpacing(20, after: bodyLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        card.addSubview(nextButton)
        card.addSubview(skipButton)

        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor), glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor), glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            cardGlass.topAnchor.constraint(equalTo: card.topAnchor), cardGlass.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            cardGlass.leadingAnchor.constraint(equalTo: card.leadingAnchor), cardGlass.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            iconWrap.widthAnchor.constraint(equalToConstant: 56), iconWrap.heightAnchor.constraint(equalToConstant: 56),
            iconView.centerXAnchor.constraint(equalTo: iconWrap.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconWrap.centerYAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 30),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 26),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -26),
            nextButton.topAnchor.constraint(equalTo: stack.bottomAnchor, constant: 22),
            nextButton.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            nextButton.heightAnchor.constraint(equalToConstant: 34),
            nextButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 150),
            skipButton.topAnchor.constraint(equalTo: nextButton.bottomAnchor, constant: 8),
            skipButton.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            skipButton.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),
        ])
    }

    private func makeDot() -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.cornerRadius = 3.5
        v.translatesAutoresizingMaskIntoConstraints = false
        v.widthAnchor.constraint(equalToConstant: 7).isActive = true
        v.heightAnchor.constraint(equalToConstant: 7).isActive = true
        return v
    }

    private func render() {
        let s = steps[index]
        let cfg = NSImage.SymbolConfiguration(pointSize: 26, weight: .regular)
        iconView.image = NSImage(systemSymbolName: s.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
        titleLabel.stringValue = s.title
        bodyLabel.stringValue = s.body
        nextButton.setTitle(index == steps.count - 1 ? "Get started" : "Next")
        for (i, d) in dots.arrangedSubviews.enumerated() {
            d.layer?.backgroundColor = (i == index ? NSColor.brand : NSColor.tertiaryLabelColor).cgColor
        }
    }

    @objc private func next() {
        if index < steps.count - 1 { index += 1; render() } else { finish() }
    }
    @objc private func finish() { onDone() }
}

import AppKit
import Carbon.HIToolbox
import ServiceManagement

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// Click to record a new global shortcut. Captures the next modifier+key combo.
final class ShortcutRecorderButton: NSButton {
    private(set) var shortcut: Shortcut
    var onCapture: (Shortcut) -> Void = { _ in }

    private var recording = false
    private var monitor: Any?

    init(shortcut: Shortcut) {
        self.shortcut = shortcut
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(toggleRecording)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(greaterThanOrEqualToConstant: 130).isActive = true
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    func setShortcut(_ sc: Shortcut) { shortcut = sc; refresh() }

    private func refresh() { title = recording ? "Press keys…" : shortcut.display }

    @objc private func toggleRecording() { recording ? stop() : start() }

    private func start() {
        recording = true
        refresh()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            if Int(event.keyCode) == kVK_Escape { self.stop(); return nil }
            let mods = Self.carbonModifiers(event.modifierFlags)
            guard mods != 0 else { return nil }
            let sc = Shortcut(
                keyCode: UInt32(event.keyCode),
                modifiers: mods,
                display: Self.display(keyCode: event.keyCode,
                                      flags: event.modifierFlags,
                                      chars: event.charactersIgnoringModifiers))
            self.shortcut = sc
            self.onCapture(sc)
            self.stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        refresh()
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
    }

    static func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        if flags.contains(.option)  { m |= UInt32(optionKey) }
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.shift)   { m |= UInt32(shiftKey) }
        return m
    }

    static func display(keyCode: UInt16, flags: NSEvent.ModifierFlags, chars: String?) -> String {
        var s = ""
        if flags.contains(.control) { s += "⌃" }
        if flags.contains(.option)  { s += "⌥" }
        if flags.contains(.shift)   { s += "⇧" }
        if flags.contains(.command) { s += "⌘" }
        s += keyGlyph(keyCode, chars)
        return s
    }

    static func keyGlyph(_ keyCode: UInt16, _ chars: String?) -> String {
        switch Int(keyCode) {
        case kVK_LeftArrow:  return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow:    return "↑"
        case kVK_DownArrow:  return "↓"
        case kVK_Space:      return "Space"
        case kVK_Return:     return "↩"
        case kVK_Tab:        return "⇥"
        case kVK_Delete:     return "⌫"
        case kVK_Escape:     return "⎋"
        default:
            let c = (chars ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return c.isEmpty ? "key\(keyCode)" : c.uppercased()
        }
    }
}

/// In-panel Settings (glass overlay): shortcut, size, icon size, behavior, quit.
final class SettingsOverlay: NSView {
    private let onChange: () -> Void
    private let onClose: () -> Void
    private let onFeedback: () -> Void
    /// Set by the controller — export/import the whole setup (Pro).
    var onExport: () -> Void = {}
    var onImport: () -> Void = {}
    var onCheckUpdates: () -> Void = {}
    var onShowOnboarding: () -> Void = {}
    var onClearCaches: () -> Void = {}
    var onClearEverything: () -> Void = {}
    var onLiveCapChanged: () -> Void = {}
    private var toggleRec: ShortcutRecorderButton!
    private var backRec: ShortcutRecorderButton!
    private var forwardRec: ShortcutRecorderButton!
    private weak var docView: NSView?
    private weak var contentView2: NSView?
    private var cornerLabel: NSTextField!
    private var blurLabel: NSTextField!
    private var widthLabel: NSTextField!
    private var heightLabel: NSTextField!
    private var zoomLabel: NSTextField!
    private var workLabel: NSTextField!
    private var breakLabel: NSTextField!

    private let sizeKey = "liquidpad.size"
    private let autohideKey = "liquidpad.autohide"

    init(onChange: @escaping () -> Void, onClose: @escaping () -> Void,
         onFeedback: @escaping () -> Void = {}) {
        self.onChange = onChange
        self.onClose = onClose
        self.onFeedback = onFeedback
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 0
        layer?.borderColor = NSColor.white.withAlphaComponent(0.08).cgColor
        build()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onClose() } else { super.keyDown(with: event) }
    }

    private func build() {
        let glass = NSVisualEffectView()
        glass.material = .menu
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

        let titleLabel = NSTextField(labelWithString: "Settings")
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        let close = NSButton(image: NSImage(systemSymbolName: "xmark.circle.fill",
                                            accessibilityDescription: "Close") ?? NSImage(),
                             target: self, action: #selector(closeTapped))
        close.isBordered = false
        close.contentTintColor = .tertiaryLabelColor
        close.translatesAutoresizingMaskIntoConstraints = false
        addSubview(close)

        // Scrollable content.
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        let doc = FlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = doc
        docView = doc

        let content = buildContent()
        content.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(content)
        contentView2 = content

        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),

            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            close.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            close.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            close.widthAnchor.constraint(equalToConstant: 18),
            close.heightAnchor.constraint(equalToConstant: 18),

            scroll.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),

            doc.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            doc.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            doc.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            doc.widthAnchor.constraint(equalTo: scroll.widthAnchor),

            content.topAnchor.constraint(equalTo: doc.topAnchor),
            content.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: doc.bottomAnchor),
        ])
    }

    private func buildContent() -> NSView {
        let shortcut = group("Shortcut", [
            controlRow("Open / close panel", shortcutControl()),
            controlRow("Back (in page)", backControl()),
            controlRow("Forward (in page)", forwardControl()),
            controlRow("Switch workspace", shortcutHint("⌘⌥←  ⌘⌥→   ·   ⌘1-9")),
            controlRow("Switch app", shortcutHint("⌘⌥↑  ⌘⌥↓")),
            controlRow("Recent apps (hold)", shortcutHint("⌥Tab")),
        ])
        let panel = group("Panel", [
            controlRow("Width", widthControl()),
            controlRow("Height", heightControl()),
            controlRow("Page zoom", zoomControl()),
            controlRow("Glass opacity", transparencyControl()),
        ])
        let appearance = group("Appearance", [
            presetRow(),
            controlRow("Accent color", accentControl()),
            controlRow("Glass material", materialControl()),
            controlRow("Blur intensity", blurControl()),
            controlRow("Color mode", colorModeControl()),
            controlRow("Corner radius", cornerControl()),
            controlRow("Active app marker", selMarkerControl()),
            controlRow("Active app background", selBackgroundControl()),
            controlRow("Panel shadow",
                       switchControl(isOn: Appr.hasShadow, action: #selector(toggleShadow(_:)))),
            controlRow("Reduce motion",
                       switchControl(isOn: UserDefaults.standard.bool(forKey: "lp.appr.reducemotion"),
                                     action: #selector(toggleReduceMotion(_:)))),
            controlRow("Open as a window (Dock app)",
                       switchControl(isOn: UserDefaults.standard.bool(forKey: "liquidpad.windowmode"),
                                     action: #selector(toggleWindowMode(_:)))),
            controlRow("Multi-view — desktop window + slide-over together",
                       switchControl(isOn: UserDefaults.standard.bool(forKey: "liquidpad.multiview"),
                                     action: #selector(toggleMultiView(_:)))),
            controlRow("Icon size", iconSizeControl()),
            controlRow("Week starts on", weekStartControl()),
        ])
        let behavior = group("Behavior", [
            controlRow("Auto Picture-in-Picture on close",
                       switchControl(isOn: UserDefaults.standard.bool(forKey: SlideOverController.autoPiPKey),
                                     action: #selector(toggleAutoPiP(_:)))),
            controlRow("Launch at login",
                       switchControl(isOn: SMAppService.mainApp.status == .enabled,
                                     action: #selector(toggleLaunch(_:)))),
            controlRow("Close when clicking outside",
                       switchControl(isOn: UserDefaults.standard.object(forKey: autohideKey) as? Bool ?? true,
                                     action: #selector(toggleAutohide(_:)))),
            controlRow("System monitor (CPU / RAM / disk)",
                       switchControl(isOn: UserDefaults.standard.bool(forKey: "liquidpad.stats"),
                                     action: #selector(toggleStats(_:)))),
            controlRow("Show notification badges",
                       switchControl(isOn: UserDefaults.standard.object(forKey: "liquidpad.badges") as? Bool ?? true,
                                     action: #selector(toggleBadges(_:)))),
            controlRow("Notification sounds",
                       switchControl(isOn: NotificationSounds.enabled,
                                     action: #selector(toggleNotifSound(_:)))),
            controlRow("Sound", notifSoundControl()),
            controlRow("Block ads & trackers",
                       switchControl(isOn: Adblock.enabled,
                                     action: #selector(toggleAdblock(_:)))),
            controlRow("Open links in default browser",
                       switchControl(isOn: UserDefaults.standard.object(forKey: "liquidpad.openLinksInBrowser") as? Bool ?? true,
                                     action: #selector(toggleOpenLinksInBrowser(_:)))),
            linkRow("Allow macOS notifications\u{2026}", #selector(enableNotifications)),
        ])
        let focus = group("Focus timer", [
            controlRow("Focus minutes", focusControl(key: "liquidpad.focus.work", def: 25, max: 90, label: { self.workLabel = $0 })),
            controlRow("Break minutes", focusControl(key: "liquidpad.focus.break", def: 5, max: 30, label: { self.breakLabel = $0 })),
        ])



        let vault = group("Vault", vaultRows())

        let sync = group("Backup", [
            linkRow("Export setup…", #selector(exportTapped)),
            linkRow("Import setup…", #selector(importTapped)),
        ])

        let performance = group("Performance & cache", [
            controlRow("RAM profile", ramPresetControl()),
            controlRow("Keep all apps loaded (pre-cache)",
                       switchControl(isOn: UserDefaults.standard.object(forKey: "liquidpad.keepallloaded") as? Bool ?? true,
                                     action: #selector(toggleKeepAllLoaded(_:)))),
            controlRow("Apps kept loaded in memory (when pre-cache is off)", liveCapControl()),
            linkRow("Clear cache (stay signed in)", #selector(clearCachesTapped)),
            linkRow("Clear all website data (signs you out)", #selector(clearEverythingTapped)),
        ])

        let updates = group("Updates", [
            linkRow("Check for updates…  (v\(Updater.currentVersion))", #selector(checkUpdatesTapped)),
            linkRow("Show onboarding again…", #selector(showOnboardingTapped)),
        ])

        let support = group("Community & support", [
            linkRow("💬  Join the Discord community", #selector(joinDiscord)),
            linkRow("Report a bug or suggest a feature…", #selector(feedback)),
            linkRow("♥  Donate via PayPal", #selector(donate)),
            linkRow("Copy ETH address ⧉", #selector(copyETH)),
            linkRow("Copy BTC address ⧉", #selector(copyBTC)),
        ])

        let reset = PillButton("Reset to defaults", isActionButton: true, target: self, action: #selector(resetDefaults))
        let quit = PillButton("Quit LiquidPad", isActionButton: true, target: self, action: #selector(quitApp))
        quit.isOn = true                       // primary action → solid black pill
        let buttons = NSStackView(views: [reset, quit])
        buttons.spacing = 10

        let groups = [shortcut, panel, appearance, focus, behavior, vault, sync, performance, updates, support]
        let stack = NSStackView(views: groups + [buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 18
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 18, bottom: 18, right: 18)
        for g in groups { g.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -36).isActive = true }
        return stack
    }

    // MARK: - Card builders (ChatGPT-style grouped rows)

    private func group(_ title: String, _ rows: [NSView]) -> NSView {
        let header = NSTextField(labelWithString: title.uppercased())
        header.font = .systemFont(ofSize: 11, weight: .semibold)
        header.textColor = .tertiaryLabelColor

        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.05).cgColor
        card.layer?.cornerRadius = 10
        card.layer?.borderWidth = 0
        card.layer?.borderColor = NSColor.white.withAlphaComponent(0.06).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false

        let cardStack = NSStackView()
        cardStack.orientation = .vertical
        cardStack.spacing = 0
        cardStack.alignment = .leading
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(cardStack)
        NSLayoutConstraint.activate([
            cardStack.topAnchor.constraint(equalTo: card.topAnchor),
            cardStack.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            cardStack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            cardStack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        ])
        for (i, r) in rows.enumerated() {
            if i > 0 {
                let sep = NSBox()
                sep.boxType = .custom; sep.borderWidth = 0
                sep.fillColor = NSColor.white.withAlphaComponent(0.06)
                sep.translatesAutoresizingMaskIntoConstraints = false
                sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
                cardStack.addArrangedSubview(sep)
                sep.widthAnchor.constraint(equalTo: cardStack.widthAnchor).isActive = true
            }
            cardStack.addArrangedSubview(r)
            r.widthAnchor.constraint(equalTo: cardStack.widthAnchor).isActive = true
        }

        let g = NSStackView(views: [header, card])
        g.orientation = .vertical
        g.alignment = .leading
        g.spacing = 6
        card.widthAnchor.constraint(equalTo: g.widthAnchor).isActive = true
        return g
    }

    private func controlRow(_ label: String, _ control: NSView) -> NSView {
        let l = NSTextField(labelWithString: label)
        l.font = .systemFont(ofSize: 13)
        l.translatesAutoresizingMaskIntoConstraints = false
        control.translatesAutoresizingMaskIntoConstraints = false
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(l)
        row.addSubview(control)
        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 42),
            l.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 14),
            l.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            control.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -14),
            control.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            l.trailingAnchor.constraint(lessThanOrEqualTo: control.leadingAnchor, constant: -8),
        ])
        return row
    }

    /// A non-editable, right-aligned glyph label for fixed (non-configurable) shortcuts.
    private func shortcutHint(_ glyphs: String) -> NSView {
        let l = NSTextField(labelWithString: glyphs)
        l.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
        l.textColor = .secondaryLabelColor
        l.alignment = .right
        return l
    }

    private func linkRow(_ title: String, _ action: Selector) -> NSView {
        let b = NSButton(title: title, target: self, action: action)
        b.isBordered = false
        b.contentTintColor = .brand
        b.font = .systemFont(ofSize: 13)
        b.translatesAutoresizingMaskIntoConstraints = false
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(b)
        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 42),
            b.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 10),
            b.centerYAnchor.constraint(equalTo: row.centerYAnchor),
        ])
        return row
    }

    private func switchControl(isOn: Bool, action: Selector) -> NSView {
        MonoToggle(on: isOn, target: self, action: action)
    }

    private func zoomControl() -> NSView {
        let z = currentZoom()
        zoomLabel = valueLabel("\(Int(z * 100))%")
        let stepper = NSStepper()
        stepper.minValue = 0.5; stepper.maxValue = 1.5; stepper.increment = 0.05
        stepper.doubleValue = z
        stepper.target = self; stepper.action = #selector(zoomChanged(_:))
        return pair(stepper, zoomLabel)
    }

    private func transparencyControl() -> NSView {
        let slider = NSSlider(value: currentGlass(), minValue: 0.4, maxValue: 1.0,
                              target: self, action: #selector(glassChanged(_:)))
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: 120).isActive = true
        return slider
    }

    /// How many background apps stay loaded (RAM vs. instant-switch tradeoff).
    private func liveCapControl() -> NSView {
        let cap = max(2, UserDefaults.standard.object(forKey: "liquidpad.maxlive") as? Int ?? 20)
        let value = valueLabel("\(cap)")
        liveCapLabel = value
        let stepper = NSStepper()
        stepper.minValue = 2; stepper.maxValue = 40; stepper.increment = 1
        stepper.doubleValue = Double(cap)
        stepper.target = self
        stepper.action = #selector(liveCapChanged(_:))
        return pair(stepper, value)
    }
    private var liveCapLabel: NSTextField?

    @objc private func liveCapChanged(_ sender: NSStepper) {
        let v = Int(sender.doubleValue)
        UserDefaults.standard.set(v, forKey: "liquidpad.maxlive")
        liveCapLabel?.stringValue = "\(v)"
        onLiveCapChanged()
    }

    @objc private func clearCachesTapped() { onClearCaches() }
    @objc private func clearEverythingTapped() { onClearEverything() }

    private func focusControl(key: String, def: Int, max: Int, label: (NSTextField) -> Void) -> NSView {
        let v = UserDefaults.standard.integer(forKey: key)
        let minutes = v > 0 ? v : def
        let value = valueLabel("\(minutes) min")
        label(value)
        let stepper = NSStepper()
        stepper.minValue = 1; stepper.maxValue = Double(max); stepper.increment = 1
        stepper.doubleValue = Double(minutes)
        stepper.target = self
        stepper.action = #selector(focusChanged(_:))
        stepper.identifier = NSUserInterfaceItemIdentifier(key)
        return pair(stepper, value)
    }

    private func currentZoom() -> Double {
        let z = UserDefaults.standard.double(forKey: "liquidpad.zoom"); return z > 0 ? z : 0.8
    }
    private func currentGlass() -> Double {
        let g = UserDefaults.standard.double(forKey: "liquidpad.glass"); return g > 0 ? g : 1.0
    }

    private func shortcutControl() -> NSView {
        toggleRec = ShortcutRecorderButton(shortcut: ShortcutStore.get("toggle", default: .toggleDefault))
        toggleRec.onCapture = { [weak self] sc in ShortcutStore.set("toggle", sc); self?.onChange() }
        return toggleRec
    }
    private func backControl() -> NSView {
        backRec = ShortcutRecorderButton(shortcut: ShortcutStore.get("back", default: .backDefault))
        backRec.onCapture = { [weak self] sc in ShortcutStore.set("back", sc); self?.onChange() }
        return backRec
    }
    private func forwardControl() -> NSView {
        forwardRec = ShortcutRecorderButton(shortcut: ShortcutStore.get("forward", default: .forwardDefault))
        forwardRec.onCapture = { [weak self] sc in ShortcutStore.set("forward", sc); self?.onChange() }
        return forwardRec
    }

    /// App-wide default notification sound (the bundled soft marimbas). Previews on change.
    private func notifSoundControl() -> NSView {
        let pop = NSPopUpButton(frame: .zero, pullsDown: false)
        pop.addItems(withTitles: NotificationSounds.soft)
        if let chosen = NotificationSounds.chosen { pop.selectItem(withTitle: chosen) }
        else if pop.numberOfItems > 0 { pop.selectItem(at: 0) }
        pop.target = self
        pop.action = #selector(notifSoundChanged(_:))
        return pop
    }
    @objc private func notifSoundChanged(_ sender: NSPopUpButton) {
        guard let name = sender.titleOfSelectedItem else { return }
        NotificationSounds.setChosen(name)
        NotificationSounds.play(name)   // instant preview
        onChange()
    }

    private func weekStartControl() -> NSView {
        let pop = NSPopUpButton(frame: .zero, pullsDown: false)
        pop.addItems(withTitles: ["Sunday", "Monday"])
        pop.selectItem(at: UserDefaults.standard.integer(forKey: "liquidpad.weekstart"))
        pop.target = self
        pop.action = #selector(weekStartChanged(_:))
        return pop
    }
    @objc private func weekStartChanged(_ sender: NSPopUpButton) {
        UserDefaults.standard.set(sender.indexOfSelectedItem, forKey: "liquidpad.weekstart")
        onChange()
    }

    private func iconSizeControl() -> NSView {
        let pop = NSPopUpButton(frame: .zero, pullsDown: false)
        pop.addItems(withTitles: IconSize.allCases.map(\.label))
        pop.selectItem(withTitle: IconSize.current.label)
        pop.target = self
        pop.action = #selector(iconSizeChanged(_:))
        return pop
    }

    // MARK: - Appearance / customization controls

    /// Rebuild the whole settings list (so a preset that flips several controls is
    /// reflected immediately) + push the change live.
    private func reloadContent() {
        onChange()
        guard let doc = docView else { return }
        contentView2?.removeFromSuperview()
        let content = buildContent()
        content.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: doc.topAnchor),
            content.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: doc.bottomAnchor),
        ])
        contentView2 = content
    }

    private func presetRow() -> NSView {
        let chips = Appr.Preset.allCases.map { p -> NSView in
            let b = PillButton(p.rawValue, isActionButton: true)
            b.onClick = { [weak self] in p.apply(); self?.reloadContent() }
            return b
        }
        let stack = NSStackView(views: chips)
        stack.orientation = .horizontal; stack.spacing = 6
        let label = NSTextField(labelWithString: "Theme preset")
        label.font = .systemFont(ofSize: 13)
        let wrap = NSView()
        [label, stack].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; wrap.addSubview($0) }
        NSLayoutConstraint.activate([
            wrap.heightAnchor.constraint(equalToConstant: 44),
            label.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: 14),
            label.centerYAnchor.constraint(equalTo: wrap.centerYAnchor),
            stack.trailingAnchor.constraint(equalTo: wrap.trailingAnchor, constant: -14),
            stack.centerYAnchor.constraint(equalTo: wrap.centerYAnchor),
        ])
        return wrap
    }

    private func accentControl() -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal; stack.spacing = 7
        for a in Appr.Accent.allCases where a != .custom {
            stack.addArrangedSubview(AccentSwatch(accent: a, selected: Appr.accent == a) { [weak self] in
                Appr.setAccent(a); self?.reloadContent()
            })
        }
        // Custom color well
        let well = NSColorWell()
        well.color = Appr.customAccentColor
        well.target = self; well.action = #selector(customAccentChanged(_:))
        well.translatesAutoresizingMaskIntoConstraints = false
        well.widthAnchor.constraint(equalToConstant: 26).isActive = true
        well.heightAnchor.constraint(equalToConstant: 22).isActive = true
        if Appr.accent == .custom { well.layer?.borderWidth = 0 }
        stack.addArrangedSubview(well)
        return stack
    }

    private func materialControl() -> NSView {
        let pop = NSPopUpButton(frame: .zero, pullsDown: false)
        pop.addItems(withTitles: Appr.Material.allCases.map(\.label))
        pop.selectItem(at: Appr.material.rawValue)
        pop.target = self; pop.action = #selector(materialChanged(_:))
        return pop
    }

    private func selMarkerControl() -> NSView {
        let pop = NSPopUpButton(frame: .zero, pullsDown: false)
        pop.addItems(withTitles: Appr.SelMarker.allCases.map(\.label))
        pop.selectItem(at: Appr.selMarker.rawValue)
        pop.target = self; pop.action = #selector(selMarkerChanged(_:))
        return pop
    }
    private func selBackgroundControl() -> NSView {
        let pop = NSPopUpButton(frame: .zero, pullsDown: false)
        pop.addItems(withTitles: Appr.SelBackground.allCases.map(\.label))
        pop.selectItem(at: Appr.selBackground.rawValue)
        pop.target = self; pop.action = #selector(selBackgroundChanged(_:))
        return pop
    }
    @objc private func selMarkerChanged(_ s: NSPopUpButton) {
        if let m = Appr.SelMarker(rawValue: s.indexOfSelectedItem) { Appr.setSelMarker(m); onChange() }
    }
    @objc private func selBackgroundChanged(_ s: NSPopUpButton) {
        if let b = Appr.SelBackground(rawValue: s.indexOfSelectedItem) { Appr.setSelBackground(b); onChange() }
    }

    private func colorModeControl() -> NSView {
        let seg = NSSegmentedControl(labels: Appr.ColorMode.allCases.map(\.label),
                                     trackingMode: .selectOne, target: self, action: #selector(colorModeChanged(_:)))
        seg.selectedSegment = Appr.colorMode.rawValue
        return seg
    }

    private func cornerControl() -> NSView {
        cornerLabel = valueLabel("\(Int(Appr.cornerRadius)) pt")
        let slider = NSSlider(value: Double(Appr.cornerRadius), minValue: 2, maxValue: 28,
                              target: self, action: #selector(cornerChanged(_:)))
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: 120).isActive = true
        return pair(slider, cornerLabel)
    }

    private func blurControl() -> NSView {
        blurLabel = valueLabel(Appr.blur < 1 ? "Off" : "\(Int(Appr.blur))")
        let slider = NSSlider(value: Appr.blur, minValue: 0, maxValue: 40,
                              target: self, action: #selector(blurChanged(_:)))
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.widthAnchor.constraint(equalToConstant: 120).isActive = true
        return pair(slider, blurLabel)
    }
    @objc private func blurChanged(_ s: NSSlider) {
        Appr.setBlur(s.doubleValue)
        blurLabel?.stringValue = s.doubleValue < 1 ? "Off" : "\(Int(s.doubleValue))"
        onChange()
    }

    @objc private func materialChanged(_ s: NSPopUpButton) {
        if let m = Appr.Material(rawValue: s.indexOfSelectedItem) { Appr.setMaterial(m); onChange() }
    }
    @objc private func colorModeChanged(_ s: NSSegmentedControl) {
        if let m = Appr.ColorMode(rawValue: s.selectedSegment) { Appr.setColorMode(m); onChange() }
    }
    @objc private func cornerChanged(_ s: NSSlider) {
        Appr.setCornerRadius(s.doubleValue); cornerLabel?.stringValue = "\(Int(s.doubleValue)) pt"; onChange()
    }
    @objc private func toggleShadow(_ s: MonoToggle) { Appr.setShadow(s.state == .on); onChange() }
    @objc private func toggleReduceMotion(_ s: MonoToggle) {
        UserDefaults.standard.set(s.state == .on, forKey: "lp.appr.reducemotion"); onChange()
    }
    @objc private func customAccentChanged(_ w: NSColorWell) {
        Appr.setCustomAccent(w.color); reloadContent()
    }

    private func widthControl() -> NSView {
        let s = savedSize()
        widthLabel = valueLabel("\(Int(s.width)) pt")
        let stepper = NSStepper()
        stepper.minValue = 340
        stepper.maxValue = Double((NSScreen.main?.frame.width ?? 3840))
        stepper.increment = 20
        stepper.doubleValue = s.width
        stepper.target = self; stepper.action = #selector(widthChanged(_:))
        return pair(stepper, widthLabel)
    }

    private func heightControl() -> NSView {
        let s = savedSize()
        heightLabel = valueLabel("\(Int(s.height)) pt")
        let stepper = NSStepper()
        stepper.minValue = 360; stepper.maxValue = 2200; stepper.increment = 20
        stepper.doubleValue = s.height
        stepper.target = self; stepper.action = #selector(heightChanged(_:))
        return pair(stepper, heightLabel)
    }

    private func valueLabel(_ text: String) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        l.textColor = .secondaryLabelColor
        l.translatesAutoresizingMaskIntoConstraints = false
        l.widthAnchor.constraint(equalToConstant: 60).isActive = true
        return l
    }

    private func pair(_ a: NSView, _ b: NSView) -> NSView {
        let s = NSStackView(views: [b, a])
        s.orientation = .horizontal
        s.alignment = .centerY
        s.spacing = 8
        return s
    }

    // MARK: - Actions

    @objc private func closeTapped() { onClose() }
    @objc private func quitApp() { NSApp.terminate(nil) }

    @objc private func widthChanged(_ sender: NSStepper) {
        var s = savedSize(); s.width = sender.doubleValue
        saveSize(s); widthLabel.stringValue = "\(Int(s.width)) pt"
    }

    @objc private func heightChanged(_ sender: NSStepper) {
        var s = savedSize(); s.height = sender.doubleValue
        saveSize(s); heightLabel.stringValue = "\(Int(s.height)) pt"
    }

    @objc private func toggleAutohide(_ sender: MonoToggle) {
        UserDefaults.standard.set(sender.state == .on, forKey: autohideKey)
    }

    @objc private func toggleMultiView(_ sender: MonoToggle) {
        let on = sender.state == .on
        UserDefaults.standard.set(on, forKey: "liquidpad.multiview")
        let alert = NSAlert()
        alert.messageText = on ? "Multi-view on" : "Multi-view off"
        alert.informativeText = on
            ? "LiquidPad runs as TWO at once: a desktop window that stays open on screen AND the edge slide-over. Your summon shortcut only brings up the slide-over — the desktop window is never touched by it. Relaunch to apply."
            : "Back to a single LiquidPad. Relaunch to apply."
        alert.addButton(withTitle: "Relaunch now")
        alert.addButton(withTitle: "Later")
        if let icon = NSApp.applicationIconImage { alert.icon = icon }
        if alert.runModal() == .alertFirstButtonReturn {
            let path = Bundle.main.bundlePath
            Process.launchedProcess(launchPath: "/bin/sh", arguments: ["-c", "sleep 0.4; open \"\(path)\""])
            NSApp.terminate(nil)
        }
    }

    @objc private func toggleWindowMode(_ sender: MonoToggle) {
        let on = sender.state == .on
        UserDefaults.standard.set(on, forKey: "liquidpad.windowmode")
        let alert = NSAlert()
        alert.messageText = on ? "Open LiquidPad as a window" : "Back to the slide-over"
        alert.informativeText = on
            ? "LiquidPad will open as a normal app window in the Dock instead of the edge slide-over. The slide-over is turned off until you switch this option back off. Relaunch to apply."
            : "LiquidPad will go back to the edge slide-over panel. Relaunch to apply."
        alert.addButton(withTitle: "Relaunch now")
        alert.addButton(withTitle: "Later")
        if let icon = NSApp.applicationIconImage { alert.icon = icon }
        if alert.runModal() == .alertFirstButtonReturn {
            let path = Bundle.main.bundlePath
            Process.launchedProcess(launchPath: "/bin/sh", arguments: ["-c", "sleep 0.4; open \"\(path)\""])
            NSApp.terminate(nil)
        }
    }

    @objc private func toggleKeepAllLoaded(_ sender: MonoToggle) {
        UserDefaults.standard.set(sender.state == .on, forKey: "liquidpad.keepallloaded")
        onChange()   // re-warm / re-apply cap as the panel refreshes
    }

    /// One-tap RAM presets mapping onto the granular knobs below. Comfort is the
    /// historical default (everything pre-cached, instant). Balanced/Eco flip to
    /// lazy mode with a small warm pool + idle sleep — comms apps marked "Keep
    /// active" are always protected, so WhatsApp/Telegram never disconnect.
    private func ramPresetControl() -> NSView {
        let pop = NSPopUpButton()
        pop.addItems(withTitles: ["Comfort — everything instant",
                                  "Balanced — 8 apps warm",
                                  "Eco — comms only",
                                  "Custom"])
        (pop.menu?.items ?? []).forEach { $0.toolTip = nil }
        let d = UserDefaults.standard
        let keepAll = d.object(forKey: "liquidpad.keepallloaded") as? Bool ?? true
        let cap = max(2, d.object(forKey: "liquidpad.maxlive") as? Int ?? 20)
        let sleep = d.object(forKey: "liquidpad.idlesleep") as? Int ?? 0
        let idx: Int
        if keepAll { idx = 0 }
        else if cap == 8 && sleep == 30 { idx = 1 }
        else if cap == 3 && sleep == 10 { idx = 2 }
        else { idx = 3 }
        pop.selectItem(at: idx)
        pop.target = self; pop.action = #selector(ramPresetPicked(_:))
        return pop
    }

    @objc private func ramPresetPicked(_ sender: NSPopUpButton) {
        let d = UserDefaults.standard
        switch sender.indexOfSelectedItem {
        case 0:
            d.set(true, forKey: "liquidpad.keepallloaded")
            d.set(0, forKey: "liquidpad.idlesleep")
        case 1:
            d.set(false, forKey: "liquidpad.keepallloaded")
            d.set(8, forKey: "liquidpad.maxlive")
            d.set(30, forKey: "liquidpad.idlesleep")
        case 2:
            d.set(false, forKey: "liquidpad.keepallloaded")
            d.set(3, forKey: "liquidpad.maxlive")
            d.set(10, forKey: "liquidpad.idlesleep")
        default:
            return   // Custom — the granular knobs stay as the user set them
        }
        onLiveCapChanged()   // enforce the new cap right away
        onChange()           // rebuild rows so the knobs reflect the preset
    }

    @objc private func toggleStats(_ sender: MonoToggle) {
        UserDefaults.standard.set(sender.state == .on, forKey: "liquidpad.stats")
        onChange()
    }

    @objc private func toggleBadges(_ sender: MonoToggle) {
        UserDefaults.standard.set(sender.state == .on, forKey: "liquidpad.badges")
        onChange()
    }
    @objc private func toggleAutoPiP(_ sender: MonoToggle) {
        UserDefaults.standard.set(sender.state == .on, forKey: SlideOverController.autoPiPKey)
    }
    @objc private func toggleOpenLinksInBrowser(_ sender: MonoToggle) {
        UserDefaults.standard.set(sender.state == .on, forKey: "liquidpad.openLinksInBrowser")
    }
    @objc private func toggleNotifSound(_ sender: MonoToggle) {
        UserDefaults.standard.set(sender.state == .on, forKey: NotificationSounds.enabledKey)
        if sender.state == .on { NotificationSounds.play(NotificationSounds.soft.first!) }   // preview
    }
    @objc private func enableNotifications() { NotificationBridge.enableOrOpenSettings() }
    @objc private func toggleAdblock(_ sender: MonoToggle) {
        let on = sender.state == .on
        Adblock.setEnabled(on)
        if on { Adblock.compile { [weak self] in self?.onChange() } } else { onChange() }
    }

    @objc private func zoomChanged(_ sender: NSStepper) {
        UserDefaults.standard.set(sender.doubleValue, forKey: "liquidpad.zoom")
        zoomLabel.stringValue = "\(Int(sender.doubleValue * 100))%"
        onChange()
    }

    @objc private func focusChanged(_ sender: NSStepper) {
        guard let key = sender.identifier?.rawValue else { return }
        let minutes = Int(sender.doubleValue)
        UserDefaults.standard.set(minutes, forKey: key)
        let label = key.hasSuffix("work") ? workLabel : breakLabel
        label?.stringValue = "\(minutes) min"
    }

    @objc private func glassChanged(_ sender: NSSlider) {
        UserDefaults.standard.set(sender.doubleValue, forKey: "liquidpad.glass")
        onChange()
    }

    @objc private func donate() {
        if let url = URL(string: "https://paypal.me/agentikos") { NSWorkspace.shared.open(url) }
    }

    @objc private func openGitHub() {
        if let url = URL(string: "https://github.com/agentik-os/Agentik-LiquidPad") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func joinDiscord() {
        if let url = URL(string: "https://discord.gg/7xfkfQN9AR") { NSWorkspace.shared.open(url) }
    }

    @objc private func feedback() {
        onClose()
        if let url = URL(string: Entitlement.issuesURL) { NSWorkspace.shared.open(url) }
    }
    @objc private func exportTapped() { onExport() }
    @objc private func importTapped() { onImport() }
    @objc private func checkUpdatesTapped() { onCheckUpdates() }
    @objc private func showOnboardingTapped() { onClose(); onShowOnboarding() }

    @objc private func copyETH() { copy("0x581C41f683Aa3215dFe8B875ae12de3cDAf3525C", "ETH") }
    @objc private func copyBTC() { copy("bc1qc0hwlh0h83rkazgrjwrvr48dhk7mf94upac4qr", "BTC") }

    private func copy(_ value: String, _ label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        let alert = NSAlert()
        alert.messageText = "\(label) address copied"
        alert.informativeText = value
        alert.runModal()
    }

    @objc private func iconSizeChanged(_ sender: NSPopUpButton) {
        IconSize.save(IconSize.allCases[sender.indexOfSelectedItem])
        onChange()
    }

    @objc private func toggleLaunch(_ sender: MonoToggle) {
        let service = SMAppService.mainApp
        do {
            if sender.state == .on { try service.register() } else { try service.unregister() }
        } catch {
            sender.state = service.status == .enabled ? .on : .off
            NSSound.beep()
        }
    }

    // MARK: - Vault (per-app PIN lock)

    /// Rows for the Vault settings group: set/change PIN, clear PIN, and one
    /// row per currently-locked app.
    private func vaultRows() -> [NSView] {
        var rows: [NSView] = []
        rows.append(linkRow(VaultStore.hasPIN ? "Change PIN\u{2026}" : "Set a 4-digit PIN\u{2026}",
                            #selector(setVaultPIN)))
        if VaultStore.hasPIN {
            rows.append(linkRow("Clear PIN (unlocks all apps)", #selector(clearVaultPIN)))
        }
        let locked = VaultStore.loadLocked()
        if locked.isEmpty {
            let r = controlRow("Locked apps", valueLabel("None"))
            rows.append(r)
        } else {
            let apps = AppStore.load()
            for id in locked {
                let name = apps.first(where: { $0.id == id })?.name ?? "Unknown app"
                let btn = NSButton(title: "Unlock", target: self, action: #selector(unlockVaultApp(_:)))
                btn.bezelStyle = .rounded
                btn.identifier = NSUserInterfaceItemIdentifier(id.uuidString)
                rows.append(controlRow(name, btn))
            }
        }
        return rows
    }

    /// Prompt for a new 4-digit PIN (with confirmation) using a secure-field alert.
    @objc private func setVaultPIN() {
        let alert = NSAlert()
        alert.messageText = VaultStore.hasPIN ? "Change vault PIN" : "Set vault PIN"
        alert.informativeText = "Choose a 4-digit PIN. It is stored hashed, never in plain text."
        let pin = NSSecureTextField(frame: NSRect(x: 0, y: 28, width: 220, height: 24))
        pin.placeholderString = "New 4-digit PIN"
        let confirm = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        confirm.placeholderString = "Confirm PIN"
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 56))
        box.addSubview(pin); box.addSubview(confirm)
        alert.accessoryView = box
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let p = pin.stringValue, c = confirm.stringValue
        guard p.count == 4, p.allSatisfy(\.isNumber) else {
            warn("PIN must be exactly 4 digits."); return
        }
        guard p == c else { warn("The two PINs don't match."); return }
        VaultStore.setPIN(p)
        onChange()
    }

    @objc private func clearVaultPIN() {
        let alert = NSAlert()
        alert.messageText = "Clear vault PIN?"
        alert.informativeText = "This removes the PIN and unlocks every locked app."
        alert.addButton(withTitle: "Clear")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        VaultStore.clearPIN()
        onChange()
    }

    @objc private func unlockVaultApp(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let id = UUID(uuidString: raw) else { return }
        VaultStore.setLocked(false, id)
        onChange()
    }

    private func warn(_ text: String) {
        let a = NSAlert(); a.messageText = text; a.addButton(withTitle: "OK"); a.runModal()
    }

    @objc private func resetDefaults() {
        ShortcutStore.set("toggle", .toggleDefault)
        toggleRec.setShortcut(.toggleDefault)
        ShortcutStore.reset("back"); backRec.setShortcut(.backDefault)
        ShortcutStore.reset("forward"); forwardRec.setShortcut(.forwardDefault)
        UserDefaults.standard.removeObject(forKey: sizeKey)
        let s = savedSize()
        widthLabel.stringValue = "\(Int(s.width)) pt"
        heightLabel.stringValue = "\(Int(s.height)) pt"
        UserDefaults.standard.set(true, forKey: autohideKey)
        IconSize.save(.medium)
        UserDefaults.standard.set(false, forKey: "liquidpad.stats")
        UserDefaults.standard.set(true, forKey: "liquidpad.badges")
        UserDefaults.standard.set(0.8, forKey: "liquidpad.zoom")
        zoomLabel.stringValue = "80%"
        UserDefaults.standard.set(1.0, forKey: "liquidpad.glass")
        UserDefaults.standard.set(25, forKey: "liquidpad.focus.work")
        UserDefaults.standard.set(5, forKey: "liquidpad.focus.break")
        workLabel?.stringValue = "25 min"
        breakLabel?.stringValue = "5 min"
        VaultStore.clearPIN()           // also clears all locks
        onChange()
    }

    // MARK: - Size persistence (shared key with the controller)

    private func savedSize() -> NSSize {
        let arr = UserDefaults.standard.array(forKey: sizeKey) as? [Double]
        if let arr, arr.count == 2 { return NSSize(width: arr[0], height: arr[1]) }
        let vf = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSSize(width: max(440, vf.width * 0.5), height: vf.height * 0.92)
    }

    private func saveSize(_ size: NSSize) {
        UserDefaults.standard.set([Double(size.width), Double(size.height)], forKey: sizeKey)
    }
}

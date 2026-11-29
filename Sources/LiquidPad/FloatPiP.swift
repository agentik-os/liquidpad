import AppKit

/// Borderless, resizable, always-on-top glass panel that hosts ONE detached app
/// view (web view, native tool view, or board container). It re-parents the LIVE
/// NSView — it never recreates it — so the app keeps running while floating, and
/// returns to the main slide-over intact.
///
/// This is the approved floating-`NSPanel` pattern (mirrors the OAuth popup in
/// `SlideOverController.webView(_:createWebViewWith:…)`): `.level = .floating`,
/// `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`, retained by
/// `FloatController` (not by AppKit's window list), `isReleasedWhenClosed = false`.
final class FloatPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Lets the user drag the whole float by its glass title strip; double-click it to
/// toggle (near-)fullscreen.
private final class FloatDragStrip: NSView {
    var onDoubleClick: (() -> Void)?
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onDoubleClick?(); return }
        window?.performDrag(with: event)
    }
}

/// Manages the single float panel: detach a live view into it, return it, close.
/// Only ONE float exists at a time. `SlideOverController` owns one instance.
final class FloatController: NSObject, NSWindowDelegate {

    /// True while a view is currently floating.
    var isFloating: Bool { panel != nil }

    /// The live view we detached (so the host can verify / re-grab it).
    private(set) weak var detachedView: NSView?

    private var panel: FloatPanel?
    private var contentHost: NSView?            // glass container we put the app view inside
    private var preMaxFrame: NSRect?            // frame saved before maximize

    /// Double-click the strip: fill the screen (minus a small margin), or restore.
    func toggleMaximize() {
        guard let panel else { return }
        if let f = preMaxFrame {
            preMaxFrame = nil
            panel.setFrame(f, display: true, animate: true)
        } else {
            preMaxFrame = panel.frame
            let vf = (panel.screen ?? NSScreen.main)?.visibleFrame ?? panel.frame
            panel.setFrame(vf.insetBy(dx: 8, dy: 8), display: true, animate: true)
        }
    }

    /// Hide/show the float window without tearing it down — used while the hosted
    /// video is in native full-screen (the full-screen video lives in its own WebKit
    /// window, so the float panel would otherwise linger as a stray box on top).
    func setPanelHidden(_ hidden: Bool) {
        guard let panel else { return }
        if hidden { panel.orderOut(nil) } else { panel.orderFront(nil) }
    }

    /// Replace the hosted view in-place (keeps the same float window). Used by the
    /// PiP fallback to swap the embed player for the full watch page.
    func swapView(_ newView: NSView) {
        guard let host = contentHost else { return }
        detachedView?.removeFromSuperview()
        newView.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(newView)
        NSLayoutConstraint.activate([
            newView.topAnchor.constraint(equalTo: host.topAnchor),
            newView.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            newView.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            newView.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        ])
        detachedView = newView
    }

    /// Called on every float teardown (return button, red close, or X) — re-mounts home.
    private var onReturn: (() -> Void)?

    private let defaultSize = NSSize(width: 480, height: 360)
    private let titleStripHeight: CGFloat = 34

    /// Resize the float so its CONTENT matches the video aspect ratio (width/height),
    /// keeping a ~480px-wide window. The title strip adds a little height on top.
    private var lastAspect: CGFloat = 0
    func setAspect(_ ratio: CGFloat) {
        guard let panel, ratio > 0.2, ratio < 6 else { return }
        // Skip no-op re-sizes (the aspect is refined a couple of times as the video
        // loads) so we don't re-layout for nothing.
        if abs(ratio - lastAspect) < 0.02 { return }
        lastAspect = ratio
        preMaxFrame = nil
        let w = panel.frame.width
        let h = (w / ratio) + titleStripHeight
        var f = panel.frame
        f.origin.y += f.height - h     // keep the top-left corner anchored
        f.size = NSSize(width: w, height: h)
        // Instant, NOT animated: the animated resize was the slow, janky part — the
        // web view re-renders every frame of the animation. One snap is smooth.
        panel.setFrame(f, display: true, animate: false)
    }

    // MARK: - Detach

    /// Re-parent `view` (a LIVE NSView already removed from its old superview, or
    /// still attached — we remove it ourselves) into a new floating glass panel.
    /// `onReturn` re-mounts it into the main panel (every teardown path routes through it).
    func detach(view: NSView,
                title: String,
                icon: NSImage?,
                onReturn: @escaping () -> Void) {
        // Enforce single-float: if something is already floating, return it first.
        if isFloating { returnView() }
        lastAspect = 0   // a fresh float should accept its first setAspect

        self.onReturn = onReturn
        self.detachedView = view

        // Take the view out of wherever it currently lives.
        view.removeFromSuperview()

        let panel = FloatPanel(
            contentRect: NSRect(origin: .zero, size: defaultSize),
            styleMask: [.borderless, .nonactivatingPanel, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        // One level ABOVE the slide-over panel (which is also .floating) so the
        // PiP / float window always stays on top of LiquidPad, never behind it.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.delegate = self
        panel.isMovableByWindowBackground = false   // we drag via the strip only

        // Rounded glass container.
        let container = NSView()
        container.wantsLayer = true
        container.layer?.cornerRadius = 14
        container.layer?.cornerCurve = .continuous
        container.layer?.masksToBounds = true
        container.layer?.borderWidth = 1
        container.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor

        let glass = NSVisualEffectView()
        glass.material = .menu
        glass.blendingMode = .behindWindow
        // Always active — the float is almost never the key window, and the glass must
        // look the same whether LiquidPad is focused or not (only a 34pt strip anyway).
        glass.state = .active
        glass.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(glass)

        // Title strip (drag handle + icon + name + return + close).
        let strip = FloatDragStrip()
        strip.onDoubleClick = { [weak self] in self?.toggleMaximize() }
        strip.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(strip)

        let iconView = NSImageView()
        iconView.image = icon
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.wantsLayer = true
        iconView.layer?.cornerRadius = 4
        iconView.layer?.masksToBounds = true
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let name = NSTextField(labelWithString: title)
        name.font = .systemFont(ofSize: 12, weight: .semibold)
        name.textColor = .labelColor
        name.lineBreakMode = .byTruncatingTail
        name.translatesAutoresizingMaskIntoConstraints = false

        let returnBtn = stripButton("arrow.down.right.and.arrow.up.left",
                                    "Return to LiquidPad", #selector(returnTapped))
        let closeBtn = stripButton("xmark", "Close float", #selector(closeTapped))

        strip.addSubview(iconView)
        strip.addSubview(name)
        strip.addSubview(returnBtn)
        strip.addSubview(closeBtn)

        // Host for the live app view (below the strip).
        let host = NSView()
        host.wantsLayer = true
        host.layer?.cornerRadius = 10
        host.layer?.masksToBounds = true
        host.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(host)
        contentHost = host

        view.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(view)

        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: container.topAnchor),
            glass.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: container.trailingAnchor),

            strip.topAnchor.constraint(equalTo: container.topAnchor),
            strip.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            strip.heightAnchor.constraint(equalToConstant: titleStripHeight),

            iconView.leadingAnchor.constraint(equalTo: strip.leadingAnchor, constant: 10),
            iconView.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),

            name.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 7),
            name.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            name.trailingAnchor.constraint(lessThanOrEqualTo: returnBtn.leadingAnchor, constant: -8),

            returnBtn.trailingAnchor.constraint(equalTo: closeBtn.leadingAnchor, constant: -2),
            returnBtn.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            returnBtn.widthAnchor.constraint(equalToConstant: 26),
            returnBtn.heightAnchor.constraint(equalToConstant: 26),

            closeBtn.trailingAnchor.constraint(equalTo: strip.trailingAnchor, constant: -6),
            closeBtn.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            closeBtn.widthAnchor.constraint(equalToConstant: 26),
            closeBtn.heightAnchor.constraint(equalToConstant: 26),

            host.topAnchor.constraint(equalTo: strip.bottomAnchor),
            host.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 6),
            host.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -6),
            host.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -6),

            view.topAnchor.constraint(equalTo: host.topAnchor),
            view.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        ])

        panel.contentView = container
        self.panel = panel

        // Place near the top-right of the screen under the mouse.
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
            ?? NSScreen.main {
            let vf = screen.visibleFrame
            let origin = NSPoint(x: vf.maxX - defaultSize.width - 24,
                                 y: vf.maxY - defaultSize.height - 24)
            panel.setFrameOrigin(origin)
        } else {
            panel.center()
        }

        // Order front WITHOUT taking key: makeKeyAndOrderFront made the main slide-over
        // resign key, which fired its animated hide() at the same instant — two window
        // animations + a snapshot readback overlapping = the janky open. This panel is a
        // non-activating panel and becomes key on first click anyway.
        panel.orderFrontRegardless()
    }

    // MARK: - Return / close

    /// Pull the live view out of the float and tear the panel down WITHOUT firing
    /// `onClose` again (the host already knows). Returns the detached view so the
    /// host can re-mount it. Safe to call when nothing is floating.
    @discardableResult
    func extractView() -> NSView? {
        let v = detachedView
        v?.removeFromSuperview()
        tearDown()
        return v
    }

    /// User asked to return: detach the view, notify host to re-mount, tear down.
    func returnView() {
        guard isFloating else { return }
        let back = onReturn
        // Pull the view out first so the host's re-mount re-parents the live view.
        detachedView?.removeFromSuperview()
        tearDown()
        back?()
    }

    private func tearDown() {
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        contentHost = nil
        detachedView = nil
        onReturn = nil
    }

    @objc private func returnTapped() { returnView() }

    @objc private func closeTapped() {
        // Closing also returns the view home (so it's never orphaned), per spec:
        // "Closing the float re-attaches."
        returnView()
    }

    // MARK: - NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        returnView()
        return false   // we already tore down
    }

    // MARK: - Helpers

    private func stripButton(_ symbol: String, _ tip: String, _ action: Selector) -> NSButton {
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
        let cfg = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        let btn = NSButton(image: img?.withSymbolConfiguration(cfg) ?? NSImage(),
                           target: self, action: action)
        btn.isBordered = false
        btn.bezelStyle = .regularSquare
        btn.contentTintColor = .secondaryLabelColor
        btn.toolTip = tip
        btn.translatesAutoresizingMaskIntoConstraints = false
        return btn
    }
}

import AppKit

/// One icon tile in the left rail. Pro look: rounded icon, soft selection pill +
/// accent bar, dimmed + badge when paused, right-click menu.
final class RailItemView: NSView {
    let app: WebApp
    var onClick: () -> Void = {}
    var onPauseToggle: () -> Void = {}
    var onMuteToggle: () -> Void = {}
    var onPip: () -> Void = {}
    var onGoHome: () -> Void = {}
    var onSetHome: () -> Void = {}
    var onRemove: () -> Void = {}
    var onRename: () -> Void = {}
    var onSplit: () -> Void = {}

    var onDragBegan: (RailItemView) -> Void = { _ in }
    var onToggleIsolation: () -> Void = {}

    var isSelected = false { didSet { needsDisplay = true } }
    var isPaused = false { didSet { needsDisplay = true; updateKeepAliveDot() } }
    var isMuted = false
    var isIsolated = false
    /// A small breathing dot (bottom-right): this app is kept resident (calls/notifs stay live).
    var keepActive = false { didSet { updateKeepAliveDot() } }
    var isMergeTarget = false { didSet { needsDisplay = true } }
    /// Unread-notification count drawn as a red badge (top-right). 0 = hidden.
    var badgeCount = 0 { didSet { if oldValue != badgeCount { needsDisplay = true } } }
    private var hovering = false { didSet { needsDisplay = true } }
    private var iconImage: NSImage?

    /// Keep-active indicator: a tiny dot in the bottom-right corner that gently
    /// "breathes" (pulsing opacity) — discreet at rest, alive when you look. GPU
    /// layer animation, so it costs nothing to keep going.
    private let keepAliveDot: CALayer = {
        let l = CALayer()
        l.cornerRadius = 3
        l.borderWidth = 1
        l.isHidden = true
        return l
    }()

    private var downLocation: NSPoint = .zero
    private var handedOff = false

    let tile: CGFloat
    /// How far the icon is nudged right of the panel edge (the accent bar stays
    /// glued at x=0). Shared with the controller so the glass aligns. Kept at 0 so
    /// the icon/selection-glass don't crowd the separator on the right.
    static let iconIndent: CGFloat = 0

    init(app: WebApp, tile: CGFloat = 40, memberApps: [WebApp] = []) {
        self.app = app
        self.tile = tile
        super.init(frame: NSRect(x: 0, y: 0, width: tile + 24, height: tile + 12))
        wantsLayer = true
        layer?.addSublayer(keepAliveDot)
        toolTip = app.name

        if app.isBoard {
            let total = memberApps.count
            var imgs = [NSImage?](repeating: nil, count: min(total, 4))
            func recompose() {
                self.iconImage = IconLoader.boardIcon(members: imgs.compactMap { $0 }, count: total)
                self.needsDisplay = true
            }
            recompose()
            for (i, m) in memberApps.prefix(4).enumerated() {
                if let native = m.nativeKind {
                    imgs[i] = IconLoader.shared.customIcon(m.id) ?? native.icon; recompose()
                } else {
                    IconLoader.shared.icon(for: m) { [weak self] img in
                        guard self != nil else { return }
                        imgs[i] = img; recompose()
                    }
                }
            }
        } else if let native = app.nativeKind {
            iconImage = IconLoader.shared.customIcon(app.id) ?? native.icon
        } else {
            IconLoader.shared.icon(for: app) { [weak self] img in
                self?.iconImage = img
                self?.needsDisplay = true
            }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        let d: CGFloat = 6
        let tileRect = NSRect(x: (bounds.width - tile) / 2 + Self.iconIndent,
                              y: (bounds.height - tile) / 2, width: tile, height: tile)
        // Bottom-right corner (non-flipped view: minY is the bottom), half-overlapping.
        keepAliveDot.frame = NSRect(x: tileRect.maxX - d + 1, y: tileRect.minY - 1, width: d, height: d)
        keepAliveDot.backgroundColor = NSColor.secondaryLabelColor.cgColor
        keepAliveDot.borderColor = NSColor.windowBackgroundColor.withAlphaComponent(0.9).cgColor
        updateKeepAliveDot()
    }

    /// Show/hide the keep-active dot and run (or stop) its slow breathing pulse.
    private func updateKeepAliveDot() {
        let show = keepActive && !isPaused
        keepAliveDot.isHidden = !show
        if show {
            if keepAliveDot.animation(forKey: "breathe") == nil {
                let a = CABasicAnimation(keyPath: "opacity")
                a.fromValue = 0.3; a.toValue = 0.8
                a.duration = 1.1
                a.autoreverses = true
                a.repeatCount = .infinity
                a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                keepAliveDot.add(a, forKey: "breathe")
            }
        } else {
            keepAliveDot.removeAnimation(forKey: "breathe")
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override func mouseDown(with event: NSEvent) {
        downLocation = event.locationInWindow
        handedOff = false
    }

    override func mouseDragged(with event: NSEvent) {
        let p = event.locationInWindow
        if !handedOff, hypot(p.x - downLocation.x, p.y - downLocation.y) > 4 {
            handedOff = true           // the controller drives the drag from here
            onDragBegan(self)
        }
    }

    override func mouseUp(with event: NSEvent) {
        if !handedOff { onClick() }
        handedOff = false
    }

    var onContextCard: () -> Void = {}

    override func rightMouseDown(with event: NSEvent) { onContextCard() }

    @objc private func pauseAction() { onPauseToggle() }
    @objc private func muteAction() { onMuteToggle() }
    @objc private func pipAction() { onPip() }
    @objc private func goHomeAction() { onGoHome() }
    @objc private func setHomeAction() { onSetHome() }
    @objc private func removeAction() { onRemove() }
    @objc private func renameAction() { onRename() }
    @objc private func splitAction() { onSplit() }
    @objc private func isolationAction() { onToggleIsolation() }

    override func draw(_ dirtyRect: NSRect) {
        let tileRect = NSRect(x: (bounds.width - tile) / 2 + Self.iconIndent,
                              y: (bounds.height - tile) / 2,
                              width: tile, height: tile)

        // Selection background is a real translucent material drawn by the rail's
        // shared `selectionGlass` view (behind this icon); here we only add the
        // accent bar on top. Hover keeps a cheap wash.
        if isSelected {
            NSColor.brand.setFill()
            let cy = bounds.midY
            switch Appr.selMarker {
            case .none:
                break
            case .bar:
                NSBezierPath(roundedRect: NSRect(x: 0, y: cy - 8, width: 3, height: 16),
                             xRadius: 1.5, yRadius: 1.5).fill()
            case .dot:
                NSBezierPath(ovalIn: NSRect(x: 1, y: cy - 3, width: 6, height: 6)).fill()
            case .pill:
                NSBezierPath(roundedRect: NSRect(x: 0, y: cy - 13, width: 3.5, height: 26),
                             xRadius: 1.75, yRadius: 1.75).fill()
            case .caret:
                let p = NSBezierPath()
                p.move(to: NSPoint(x: 1, y: cy - 5))
                p.line(to: NSPoint(x: 6, y: cy))
                p.line(to: NSPoint(x: 1, y: cy + 5))
                p.lineWidth = 2; p.lineCapStyle = .round; p.lineJoinStyle = .round
                NSColor.brand.setStroke(); p.stroke()
            }
        } else if hovering {
            NSColor.labelColor.withAlphaComponent(0.05).setFill()
            NSBezierPath(roundedRect: tileRect.insetBy(dx: -6, dy: -6),
                         xRadius: 15, yRadius: 15).fill()
        }

        if let img = iconImage {
            // No crop: draw the icon at its natural shape (square/round/transparent as the
            // site ships it) — no rounded-rect clip that would shave the corners.
            let opacity: CGFloat = isPaused ? 0.32 : (isSelected || hovering ? 1.0 : 0.9)
            img.draw(in: tileRect, from: .zero, operation: .sourceOver, fraction: opacity)
        }

        // Merge target ring while a dragged icon hovers over this one.
        if isMergeTarget {
            let ring = NSBezierPath(roundedRect: tileRect.insetBy(dx: -4, dy: -4), xRadius: 12, yRadius: 12)
            ring.lineWidth = 2.5
            NSColor.brand.setStroke()
            ring.stroke()
        }

        // Pause badge.
        if isPaused {
            let b: CGFloat = 14
            let badge = NSRect(x: tileRect.maxX - b + 2, y: tileRect.minY - 2, width: b, height: b)
            NSColor.controlBackgroundColor.setFill()
            NSBezierPath(ovalIn: badge.insetBy(dx: -1, dy: -1)).fill()
            if let pause = NSImage.tinted("pause.fill", pointSize: 7, weight: .bold, .secondaryLabelColor) {
                pause.draw(in: badge.insetBy(dx: 3, dy: 3))
            }
        }

        // Keep-active indicator is a breathing CALayer dot (see updateKeepAliveDot),
        // positioned in layout() — not drawn here.

        // Unread-notification badge (top-right). Drawn after everything else so
        // it sits above the icon. Hidden when paused (no live page to count).
        if badgeCount > 0 && !isPaused {
            let text = badgeCount > 99 ? "99+" : "\(badgeCount)"
            let h: CGFloat = 15
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9.5, weight: .bold),
                .foregroundColor: NSColor.onBrand,
            ]
            let textSize = (text as NSString).size(withAttributes: attrs)
            let w = max(h, textSize.width + 8)
            let badge = NSRect(x: tileRect.maxX - w + 5, y: tileRect.maxY - h + 4, width: w, height: h)
            // Hairline ring so the monochrome badge reads against any icon.
            NSColor.windowBackgroundColor.setFill()
            NSBezierPath(roundedRect: badge.insetBy(dx: -1.5, dy: -1.5),
                         xRadius: (h + 3) / 2, yRadius: (h + 3) / 2).fill()
            NSColor.brand.setFill()
            NSBezierPath(roundedRect: badge, xRadius: h / 2, yRadius: h / 2).fill()
            (text as NSString).draw(at: NSPoint(x: badge.midX - textSize.width / 2,
                                                y: badge.midY - textSize.height / 2),
                                    withAttributes: attrs)
        }
    }
}

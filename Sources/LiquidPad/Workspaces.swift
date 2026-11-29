import AppKit

/// A rail chip for a top-level workspace. Left-click switches; right-click opens
/// a rename / delete menu.
final class WorkspaceChip: NSButton {
    var onContext: (() -> Void)?
    override func rightMouseDown(with event: NSEvent) { onContext?() }
}

/// A custom-drawn workspace tab pill for the top header. Active = solid black
/// (brand) pill with white text; inactive = plain text with a soft hover wash.
/// Clean, minimal, Liquid-Glass friendly.
/// A collapsible group header chip. Icon (SF Symbol or emoji) on the left, text on
/// the right; if there's no icon there's no gap. No chevron — the "· N" count makes
/// it read as a group on its own.
final class WorkspaceGroupChip: NSView {
    var onClick: (() -> Void)?        // toggle collapse
    var onContext: (() -> Void)?      // rename / icon / ungroup
    var groupID: UUID = UUID()        // which group this header is
    var isDropTarget = false { didSet { needsDisplay = true } }   // a tab is hovering to join
    private let symbol: String?       // SF Symbol name
    private let emoji: String?
    private let text: String          // "name · N", or "· N", or "" (icon only)
    private let tint: NSColor?        // group accent colour (nil = white/label)
    private var hover = false { didSet { needsDisplay = true } }

    private static let iconSide: CGFloat = 16   // match the visual weight of the workspace tabs
    private static let pad: CGFloat = 11
    private static let gap: CGFloat = 6
    /// Icon-only chips use a tighter pad: at 11 they widen into bulky ovals that read
    /// "bigger" than the 28pt workspace tabs even though the heights are identical.
    private var hPad: CGFloat { text.isEmpty ? 7 : Self.pad }

    /// Max contrast: pure white in dark mode, primary label in light mode.
    static let chipInk = NSColor(name: nil) { ap in
        ap.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .white : .labelColor
    }

    init(symbol: String?, emoji: String?, text: String, tint: NSColor? = nil) {
        self.symbol = symbol; self.emoji = emoji; self.text = text; self.tint = tint
        super.init(frame: .zero); wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    // Don't let a chip drag (drop-to-join target) move the window in desktop mode.
    override var mouseDownCanMoveWindow: Bool { false }

    /// Icon/text colour: the group's accent if set, else pure white (dark) / label (light).
    private var ink: NSColor { tint ?? WorkspaceGroupChip.chipInk }

    private var attrs: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 12.5, weight: .semibold), .foregroundColor: ink]
    }
    private var hasIcon: Bool { symbol != nil || (emoji?.isEmpty == false) }
    // SF Symbol configured at a point size — keeps its NATURAL aspect ratio so
    // non-square glyphs (person.2, rectangle…) aren't squashed into a 13×13 box.
    private lazy var symbolImage: NSImage? = {
        guard let symbol else { return nil }
        // Tint with paletteColors so the symbol reliably matches the text color —
        // manually drawing a TEMPLATE image in draw(_:) does NOT pick up the current
        // fill color, so the group icon used to render too dark vs the tabs.
        let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
            .applying(.init(paletteColors: [ink]))
        return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
    }()
    /// Draw size for the symbol: fixed height, width follows the glyph's real aspect
    /// (capped so very wide symbols stay reasonable).
    private var iconDrawSize: NSSize {
        guard let img = symbolImage, img.size.height > 0 else { return NSSize(width: Self.iconSide, height: Self.iconSide) }
        let h = Self.iconSide
        let w = min(img.size.width / img.size.height * h, h * 1.8)
        return NSSize(width: ceil(w), height: h)
    }
    private var iconWidth: CGFloat {
        guard hasIcon else { return 0 }
        let w = symbol != nil ? iconDrawSize.width : ceil((emoji! as NSString).size(withAttributes: attrs).width)
        return w + (text.isEmpty ? 0 : Self.gap)   // no gap when there's no text
    }
    /// Chip height = the workspace tabs' height, so a group's background lines up with them.
    static let chipHeight: CGFloat = 28
    override var intrinsicContentSize: NSSize {
        // Icon-only → a PERFECT CIRCLE at the tab height (width == height), not a wide capsule.
        if text.isEmpty { return NSSize(width: Self.chipHeight, height: Self.chipHeight) }
        let tw = ceil((text as NSString).size(withAttributes: attrs).width)
        return NSSize(width: hPad * 2 + iconWidth + tw, height: Self.chipHeight)
    }
    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.height / 2
        let path = NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r)
        // A discreet rounded background (no border), a touch stronger on hover, so the
        // group reads as a gentle container without the old prominent grey pill.
        // Coloured groups get a subtle tinted pill; default groups a neutral wash.
        let fill = tint ?? NSColor.labelColor
        let base: CGFloat = tint == nil ? 0.08 : 0.16
        fill.withAlphaComponent(hover ? base + 0.05 : base).setFill(); path.fill()
        if isDropTarget {   // a workspace is being dragged into this group
            NSColor.brand.withAlphaComponent(0.16).setFill(); path.fill()
        }
        // Icon-only chips centre their glyph in the circle; titled chips start at the left pad.
        let iconContentW: CGFloat = symbol != nil ? iconDrawSize.width
            : (emoji.map { ceil(($0 as NSString).size(withAttributes: attrs).width) } ?? 0)
        var x = text.isEmpty ? max(0, (bounds.width - iconContentW) / 2) : hPad
        if symbol != nil, let img = symbolImage {
            ink.set()
            let s = iconDrawSize
            img.draw(in: NSRect(x: x, y: (bounds.height - s.height) / 2, width: s.width, height: s.height))
            x += iconWidth
        } else if let emoji, !emoji.isEmpty {
            let es = (emoji as NSString).size(withAttributes: attrs)
            (emoji as NSString).draw(at: NSPoint(x: x, y: (bounds.height - es.height) / 2), withAttributes: attrs)
            x += iconWidth
        }
        if !text.isEmpty {
            let ts = (text as NSString).size(withAttributes: attrs)
            (text as NSString).draw(at: NSPoint(x: x, y: (bounds.height - ts.height) / 2), withAttributes: attrs)
        }
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hover = true }
    override func mouseExited(with event: NSEvent) { hover = false }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func rightMouseDown(with event: NSEvent) { onContext?() }
}

/// A tiny discreet dot rendered just after a group's last member when expanded —
/// marks where the group ends vs the ungrouped workspaces that follow.
final class GroupEndDot: NSView {
    var groupID: UUID = UUID()
    // Hugs its group on the left (small left margin) and leaves a generous right
    // margin so the following "+" sits about as far away as workspaces are from
    // each other — no more dot glued to the "+".
    override var intrinsicContentSize: NSSize { NSSize(width: 26, height: 28) }
    override func draw(_ dirtyRect: NSRect) {
        let d: CGFloat = 4
        let r = NSRect(x: 8, y: (bounds.height - d) / 2, width: d, height: d)
        NSColor.tertiaryLabelColor.setFill()
        NSBezierPath(ovalIn: r).fill()
    }
}

final class WorkspaceTab: NSView {
    var onClick: (() -> Void)?
    var onContext: (() -> Void)?
    /// Drag-and-dwell over another (ungroupable) tab to CREATE a group with it.
    var onGroupWith: ((Int) -> Void)?
    /// Live: cursor X (window coords) during a drag — controller highlights the group region.
    var onDragMove: ((CGFloat) -> Void)?
    /// Drop (not a dwell-create): controller decides group membership + order from the X.
    var onDrop: ((CGFloat) -> Void)?
    /// Should dwelling on the tab at this index CREATE a group (i.e. it's ungrouped)?
    var canCreateGroupWith: ((Int) -> Bool)?
    /// Drag-to-reorder: fires on drop with this tab's index and the drop point's
    /// horizontal centre in window coordinates. The controller works out the new
    /// position from the other tabs' centres.
    var index = 0
    /// Fired on drop after a live drag; the controller reads the tabs' new order.
    var onReorder: (() -> Void)?
    private var dragSnapshot: NSImageView?

    /// Highlighted while an app is being dragged over this tab (drop-to-move).
    var isDropTarget = false { didSet { needsDisplay = true } }
    /// Small moon dot in the corner when this workspace is in Do Not Disturb.
    var dnd = false { didSet { needsDisplay = true } }
    /// Dormant workspace: rendered dimmed with a "zz" so you see it's there but asleep.
    var isInactive = false { didSet { needsDisplay = true } }

    private let title: String
    private let active: Bool
    private var hover = false { didSet { needsDisplay = true } }

    private static func font(_ active: Bool) -> NSFont {
        .systemFont(ofSize: 12.5, weight: active ? .semibold : .medium)
    }

    init(title: String, active: Bool) {
        self.title = title
        self.active = active
        super.init(frame: .zero)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    // Desktop mode: the bar sits in the title-bar region, so without this AppKit would
    // treat a tab drag as a WINDOW move — breaking drag-to-group / drag-to-reorder.
    override var mouseDownCanMoveWindow: Bool { false }

    override var intrinsicContentSize: NSSize {
        let w = (title as NSString).size(withAttributes: [.font: Self.font(active)]).width
        return NSSize(width: ceil(w) + 18, height: 28)
    }

    private var attrs: [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle(); p.alignment = .center
        let fg: NSColor = active ? .onBrand : (isInactive ? .tertiaryLabelColor : .secondaryLabelColor)
        return [.font: Self.font(active), .foregroundColor: fg, .paragraphStyle: p]
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.height / 2
        let path = NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r)
        if isDropTarget {
            NSColor.brand.withAlphaComponent(0.18).setFill(); path.fill()
            NSColor.brand.setStroke(); path.lineWidth = 2; path.stroke()
        } else if active {
            NSColor.brand.setFill(); path.fill()
        } else if hover {
            NSColor.labelColor.withAlphaComponent(0.06).setFill(); path.fill()
        }
        // Sleeping = just dimmed text + the moon (no outline).
        let s = (title as NSString).size(withAttributes: attrs)
        (title as NSString).draw(in: NSRect(x: 0, y: (bounds.height - s.height) / 2,
                                            width: bounds.width, height: s.height), withAttributes: attrs)
        // Sleeping moon, top-right — tinted to match the label (a manually-drawn
        // template symbol ignores the fill color and would render near-black).
        if isInactive, let moon = NSImage.tinted("moon.fill", pointSize: 8,
                                                 active ? .onBrand : .secondaryLabelColor) {
            moon.draw(in: NSRect(x: bounds.maxX - 11, y: bounds.maxY - 11, width: 7, height: 7))
        }
        // Do-Not-Disturb crescent dot, top-right.
        if dnd {
            let d: CGFloat = 7
            let dot = NSRect(x: bounds.maxX - d - 4, y: bounds.maxY - d - 3, width: d, height: d)
            (active ? NSColor.onBrand : NSColor.secondaryLabelColor).setFill()
            NSBezierPath(ovalIn: dot).fill()
            // Bite out a crescent.
            let fill = isDropTarget ? NSColor.brand.withAlphaComponent(0.18) : (active ? NSColor.brand : NSColor.windowBackgroundColor)
            fill.setFill()
            NSBezierPath(ovalIn: dot.offsetBy(dx: 2.2, dy: 1.2)).fill()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hover = true }
    override func mouseExited(with event: NSEvent) { hover = false }
    override func rightMouseDown(with event: NSEvent) { onContext?() }

    /// Click switches; a horizontal drag past a small threshold reorders. We run a
    /// modal event loop so a rebuild (which would invalidate this view) only happens
    /// on drop, never mid-drag.
    override func mouseDown(with event: NSEvent) {
        guard let stack = superview as? NSStackView, let win = window, onDrop != nil else {
            onClick?(); return
        }
        let startX = event.locationInWindow.x
        let frameInWin = convert(bounds, to: nil)
        var dragging = false
        var lastX = startX

        win.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: .greatestFiniteMagnitude,
                        mode: .eventTracking) { [weak self] e, stop in
            guard let self, let e else { stop.pointee = true; return }
            lastX = e.locationInWindow.x
            if e.type == .leftMouseUp { stop.pointee = true; return }
            let dx = e.locationInWindow.x - startX
            if !dragging && abs(dx) > 4 {
                dragging = true
                self.beginDragSnapshot(in: win, at: frameInWin)
                self.hover = false
                self.alphaValue = 0
            }
            if dragging {
                self.dragSnapshot?.frame.origin.x = frameInWin.origin.x + dx
                let x = e.locationInWindow.x
                // Dwell over an UNGROUPED tab's centre → arm "create a group with it".
                let over = stack.arrangedSubviews.compactMap { $0 as? WorkspaceTab }.first { t in
                    guard t !== self, self.canCreateGroupWith?(t.index) == true else { return false }
                    let f = t.convert(t.bounds, to: nil)
                    return abs(f.midX - x) < f.width * 0.30
                }
                if over !== self.groupTargetTab {
                    self.groupTargetTab?.isDropTarget = false
                    self.groupTargetTab = over
                    over?.isDropTarget = true
                    self.groupArmedAt = ProcessInfo.processInfo.systemUptime
                }
                let armed = self.groupTargetTab != nil
                          && ProcessInfo.processInfo.systemUptime - self.groupArmedAt > 0.18
                self.onDragMove?(x)   // controller highlights the group region under the cursor
                if !armed { self.liveReorder(in: stack, cursorXInWindow: x) }
            }
        }

        alphaValue = 1
        dragSnapshot?.removeFromSuperview(); dragSnapshot = nil
        let armed = groupTargetTab != nil && ProcessInfo.processInfo.systemUptime - groupArmedAt > 0.18
        groupTargetTab?.isDropTarget = false
        let target = groupTargetTab; groupTargetTab = nil
        if dragging, armed, let t = target { onGroupWith?(t.index) }   // dwell ⇒ create group
        else if dragging { onDrop?(lastX) }                           // else ⇒ position-based drop
        else { onClick?() }
    }

    private var groupTargetTab: WorkspaceTab?
    private var groupArmedAt: TimeInterval = 0

    /// Shift the workspace tabs live as the dragged one passes its neighbours.
    /// Inserts relative to the OTHER tabs but at the correct index in the FULL stack
    /// (group-header chips included), so the slide reads right inside/around groups.
    private func liveReorder(in stack: NSStackView, cursorXInWindow x: CGFloat) {
        let others = stack.arrangedSubviews.compactMap { $0 as? WorkspaceTab }.filter { $0 !== self }
        let anchor = others.first { $0.convert($0.bounds, to: nil).midX > x }   // first tab right of cursor
        let all = stack.arrangedSubviews
        // No-op if already in the right slot (avoids re-animating every event).
        if let anchor, let ai = all.firstIndex(of: anchor), let si = all.firstIndex(of: self), si == ai - 1 { return }
        if anchor == nil, let last = others.last, let li = all.firstIndex(of: last),
           let si = all.firstIndex(of: self), si == li + 1 { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14; ctx.allowsImplicitAnimation = true
            stack.removeArrangedSubview(self)
            let now = stack.arrangedSubviews
            let idx: Int
            if let anchor, let ai = now.firstIndex(of: anchor) { idx = ai }
            else if let last = others.last, let li = now.firstIndex(of: last) { idx = li + 1 }
            else { idx = now.count }
            stack.insertArrangedSubview(self, at: min(idx, now.count))
            stack.layoutSubtreeIfNeeded()
        }
    }

    private func beginDragSnapshot(in win: NSWindow, at frameInWin: NSRect) {
        guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return }
        cacheDisplay(in: bounds, to: rep)
        let img = NSImage(size: bounds.size); img.addRepresentation(rep)
        let iv = NSImageView(frame: frameInWin)
        iv.image = img
        iv.wantsLayer = true
        iv.layer?.shadowOpacity = 0.3
        iv.layer?.shadowRadius = 7
        iv.layer?.shadowOffset = .zero
        win.contentView?.addSubview(iv)
        dragSnapshot = iv
    }
}

/// A top-level workspace (Rambox-style "n+1"): its own rail of apps/boards/tools.
/// The user switches between workspaces with the rail chips or ⌘1…⌘9.
struct Workspace: Codable {
    var id = UUID()
    var name: String
    var apps: [WebApp]
    /// macOS system sound played when an app in this workspace gets a new
    /// notification, so workspaces are distinguishable by ear. nil = the default
    /// for this workspace's position.
    var sound: String?
    /// A Chrome-profile-style isolated session for the whole workspace: when set,
    /// every (non-per-app-isolated) app here uses this private cookie/storage jar,
    /// so the same service (e.g. Gmail) is a DIFFERENT account in each workspace.
    /// nil = share the global default session with other nil-profile workspaces.
    var profileID: UUID?
    /// Do Not Disturb: when true, notifications from apps in this workspace are
    /// silenced (no banner, no sound). Badges still update. Optional for back-compat.
    var dnd: Bool?
    /// Optional custom keyboard shortcut: while LiquidPad is focused, pressing it jumps
    /// straight to this workspace. nil = none (set via right-click → Assign shortcut).
    var shortcut: Shortcut?
    /// Dormant: when true, every app in this workspace is unloaded to free RAM and
    /// kept that way (no keep-alive, no pre-cache). The tab stays visible but dimmed
    /// so you can focus on your active projects. Optional for back-compat.
    var isInactive: Bool?
    /// A little emoji shown before the name in the tab (🌙, ⭐️, 🚀…). nil = none.
    var icon: String?
    /// If set, this workspace belongs to a group (drag one tab onto another to group).
    var groupID: UUID?
}

/// A collapsible group of workspaces in the top bar (drag tabs together to form one).
struct WorkspaceGroup: Codable {
    var id = UUID()
    var name: String
    var icon: String?
    var collapsed: Bool = false
    /// Optional accent colour (hex like "#5b5bd6"). nil = default (white/label).
    var colorHex: String? = nil
}

enum WorkspaceGroupsStore {
    private static let key = "liquidpad.workspace_groups.v1"
    static func load() -> [WorkspaceGroup] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let g = try? JSONDecoder().decode([WorkspaceGroup].self, from: data) else { return [] }
        return g
    }
    static func save(_ groups: [WorkspaceGroup]) {
        if let data = try? JSONEncoder().encode(groups) { UserDefaults.standard.set(data, forKey: key) }
        CloudSync.shared.localChanged()
    }
}

/// Notification sounds. Uses built-in macOS system sounds (soft + pleasant, no
/// bundled assets), so each workspace can have its own audible signature.
enum NotificationSounds {
    static let enabledKey = "liquidpad.notifsound"
    static let chosenKey = "liquidpad.notifsound.name"   // the app-wide default sound the user picked
    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    /// Selectable notification sounds: the bundled soft marimbas if present, else the
    /// synthesized chimes as a fallback.
    static var soft: [String] {
        let bundled = BundledSounds.names
        return bundled.isEmpty ? SoundSynth.voices : bundled
    }

    /// The app-wide chosen sound (Settings), or nil if the user hasn't picked one.
    static var chosen: String? {
        let list = soft
        if let n = UserDefaults.standard.string(forKey: chosenKey), list.contains(n) { return n }
        return nil
    }
    static func setChosen(_ name: String) { UserDefaults.standard.set(name, forKey: chosenKey) }

    /// The default sound for a workspace: the user's app-wide pick if set, else cycle the list.
    static func defaultSound(for index: Int) -> String {
        let list = soft
        guard !list.isEmpty else { return "Marimba 1" }
        return chosen ?? list[index % list.count]
    }

    /// Play a sound by name — a bundled .mp3 if it exists, else the synth fallback.
    static func play(_ name: String) {
        if BundledSounds.play(name) { return }
        SoundSynth.shared.play(name)
    }
}

enum WorkspacesStore {
    private static let key = "liquidpad.workspaces.v1"
    private static let activeKey = "liquidpad.workspace.active"

    static func load() -> [Workspace] {
        if let data = UserDefaults.standard.data(forKey: key),
           let ws = try? JSONDecoder().decode([Workspace].self, from: data), !ws.isEmpty {
            return ws
        }
        // First run after the multi-workspace update: wrap the existing flat app
        // list into a single workspace so nothing is lost.
        return [Workspace(name: "Workspace 1", apps: AppStore.load())]
    }

    static func save(_ ws: [Workspace]) {
        if let data = try? JSONEncoder().encode(ws) {
            UserDefaults.standard.set(data, forKey: key)
        }
        CloudSync.shared.localChanged()
    }

    static var activeIndex: Int {
        get { UserDefaults.standard.integer(forKey: activeKey) }
        set { UserDefaults.standard.set(newValue, forKey: activeKey) }
    }
}

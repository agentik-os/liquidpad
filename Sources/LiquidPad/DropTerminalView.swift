import AppKit
import SwiftTerm

/// A terminal view that accepts Finder drags, like Terminal.app: dropping files
/// types their shell-escaped paths at the cursor (dropped text is typed as-is).
/// It also forwards the scroll wheel to the running program — see `scrollWheel`.
final class DropTerminalView: LocalProcessTerminalView {
    public override init(frame: CGRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .string])
        Self.installWheelMonitor()
    }
    public required init?(coder: NSCoder) { fatalError() }

    // MARK: - Scroll wheel → the running program

    /// Precise (trackpad) scrolling not yet worth a whole wheel notch, in points.
    private var wheelResidue: CGFloat = 0
    /// A hard flick can carry a huge delta; never burst more than this many notches
    /// into the pty from a single event.
    private static let maxNotchesPerEvent = 16

    /// Send the wheel to the program, exactly like Terminal.app and iTerm2.
    ///
    /// SwiftTerm's own `scrollWheel` only moves its LOCAL scrollback and never encodes a
    /// wheel report, so anything running on the alternate screen received nothing at all:
    /// the alternate buffer is created with `scrollback: nil`, which makes `scrollUp` /
    /// `scrollDown` no-ops there. That is why the wheel did literally nothing inside rmux,
    /// tmux, a pager or any full-screen TUI. Two standard xterm behaviours fix it:
    ///
    ///  - the program turned mouse reporting on → report wheel button 64 (up) / 65 (down)
    ///    at the cell under the pointer, through whichever protocol it negotiated (SGR,
    ///    urxvt, x10 …); `Terminal.sendEvent` does that encoding;
    ///  - no mouse reporting but we are on the alternate screen (less, man, vim without
    ///    mouse) → alternate scroll: send one cursor up/down key per notch, honouring
    ///    DECCKM (application cursor keys).
    ///
    /// A plain shell keeps the old behaviour: the wheel scrolls our own scrollback. Holding
    /// shift always forces that local scroll, the usual escape hatch out of mouse reporting.
    ///
    /// Returns true when the event was consumed, so the monitor below can swallow it and
    /// keep SwiftTerm from also scrolling its local buffer underneath.
    func handleWheel(_ event: NSEvent) -> Bool {
        let terminal = getTerminal()
        let reporting = allowMouseReporting && terminal.mouseMode != .off
        let alternateScroll = !reporting && terminal.isCurrentBufferAlternate
        guard reporting || alternateScroll, !event.modifierFlags.contains(.shift) else {
            wheelResidue = 0
            return false
        }
        let notches = wheelNotches(for: event)
        // Precise trackpad travel below one cell is consumed, not passed on: letting it
        // fall through would scroll the local buffer for the same gesture.
        guard notches != 0 else { return true }
        let up = notches > 0
        let count = min(abs(notches), Self.maxNotchesPerEvent)
        if reporting {
            let cell = cellUnderPointer(for: event)
            let button = up ? 64 : 65
            for _ in 0..<count {
                terminal.sendEvent(buttonFlags: button, x: cell.col, y: cell.row)
            }
        } else {
            let key = terminal.applicationCursor ? (up ? "\u{1b}OA" : "\u{1b}OB")
                                                 : (up ? "\u{1b}[A" : "\u{1b}[B")
            send(txt: String(repeating: key, count: count))
        }
        return true
    }

    /// AppKit delivers `scrollWheel` straight to the view under the pointer, and SwiftTerm
    /// declares its own override `public` rather than `open` — so a subclass outside that
    /// package cannot override it. One app-wide local event monitor gives the same
    /// interception point: it finds the terminal view under the pointer, offers it the
    /// event, and swallows it only when the terminal consumed it. Anything else (a settings
    /// list, a shell with no mouse reporting) sees the event exactly as before.
    private static var wheelMonitorInstalled = false
    private static func installWheelMonitor() {
        guard !wheelMonitorInstalled else { return }
        wheelMonitorInstalled = true
        NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard let window = event.window,
                  let term = terminalView(at: event.locationInWindow, in: window)
            else { return event }
            return term.handleWheel(event) ? nil : event
        }
    }

    /// The terminal view under a window-space point, or nil. Hit-testing starts at the
    /// window's frame view because its coordinate system IS the window's, which is what
    /// `locationInWindow` is expressed in; the pointer may then land on a subview of the
    /// terminal (the caret, the scroller), so walk back up to the terminal itself.
    static func terminalView(at locationInWindow: NSPoint, in window: NSWindow) -> DropTerminalView? {
        let root = window.contentView?.superview ?? window.contentView
        guard let hit = root?.hitTest(locationInWindow) else { return nil }
        var view: NSView? = hit
        while let v = view, !(v is DropTerminalView) { view = v.superview }
        return view as? DropTerminalView
    }

    /// How many wheel notches this event is worth, positive up. A mouse wheel already
    /// reports whole lines; a trackpad reports points, so accumulate travel and emit one
    /// notch per cell of height — the residue carries over to the next event so a slow
    /// two-finger drag still scrolls.
    private func wheelNotches(for event: NSEvent) -> Int {
        guard event.hasPreciseScrollingDeltas else {
            let delta = event.scrollingDeltaY != 0 ? event.scrollingDeltaY : event.deltaY
            guard delta != 0 else { return 0 }
            return delta > 0 ? max(1, Int(delta.rounded())) : min(-1, Int(delta.rounded()))
        }
        let delta = event.scrollingDeltaY
        guard delta != 0 else { return 0 }
        // A reversal starts fresh: leftover travel from the previous direction would
        // otherwise fire the first notch of the new gesture too early.
        if wheelResidue != 0, (wheelResidue > 0) != (delta > 0) { wheelResidue = 0 }
        wheelResidue += delta
        let step = max(cellSize().height, 1)
        let notches = Int((wheelResidue / step).rounded(.towardZero))
        if notches != 0 { wheelResidue -= CGFloat(notches) * step }
        return notches
    }

    /// The cell under the pointer, in the terminal's own screen coordinates (0-based),
    /// mirroring SwiftTerm's internal hit test.
    private func cellUnderPointer(for event: NSEvent) -> (col: Int, row: Int) {
        let terminal = getTerminal()
        let point = convert(event.locationInWindow, from: nil)
        let size = cellSize()
        let col = min(max(0, Int(point.x / size.width)), max(0, terminal.cols - 1))
        let row = min(max(0, Int((frame.height - point.y) / size.height)), max(0, terminal.rows - 1))
        return (col, row)
    }

    /// SwiftTerm keeps its cell metrics internal, so measure them the same way it does:
    /// the advancement of "W" in the terminal font plus the font's line height, both
    /// snapped to the backing pixel grid. If the font has no usable "W" (or we are not on
    /// screen yet), fall back to dividing the view by the terminal's own grid.
    private func cellSize() -> CGSize {
        let f = font
        let ct = f as CTFont
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        let glyph = f.glyph(withName: "W")
        var width = glyph != 0 ? f.advancement(forGlyph: glyph).width : 0
        var height = ceil(CTFontGetAscent(ct) + CTFontGetDescent(ct) + CTFontGetLeading(ct))
        width = ceil(width * scale) / scale
        height = ceil(height * scale) / scale
        let terminal = getTerminal()
        if width <= 1, terminal.cols > 0 { width = frame.width / CGFloat(terminal.cols) }
        if height <= 1, terminal.rows > 0 { height = frame.height / CGFloat(terminal.rows) }
        return CGSize(width: max(1, width), height: max(1, height))
    }

    private func droppedFileURLs(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if !droppedFileURLs(sender).isEmpty { return .copy }
        return sender.draggingPasteboard.string(forType: .string) != nil ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = droppedFileURLs(sender)
        if !urls.isEmpty {
            send(txt: urls.map { Self.shellEscape($0.path) }.joined(separator: " ") + " ")
        } else if let s = sender.draggingPasteboard.string(forType: .string), !s.isEmpty {
            send(txt: s)
        } else {
            return false
        }
        window?.makeFirstResponder(self)
        return true
    }

    /// Quote a path for the shell: plain paths pass through untouched, anything with
    /// spaces or special characters is single-quoted (embedded ' becomes '\'' ).
    static func shellEscape(_ path: String) -> String {
        let safe = CharacterSet(charactersIn:
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-./+@%~")
        if !path.isEmpty, path.unicodeScalars.allSatisfy({ safe.contains($0) }) { return path }
        return "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

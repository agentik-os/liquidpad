import AppKit
import WebKit

/// The horizontal scroll view that hosts a board's columns. Subclassed so the
/// controller can recompute column widths whenever it's laid out (panel resize).
final class BoardScrollView: NSScrollView {
    var onLayout: () -> Void = {}
    override func layout() {
        super.layout()
        onLayout()
    }
}

/// A thin draggable strip on a column's trailing edge. Dragging resizes that
/// column manually; double-click clears the manual width (back to auto).
final class ColumnResizeHandle: NSView {
    var onBegin: () -> Void = {}
    var onDrag: (_ dx: CGFloat) -> Void = { _ in }
    var onReset: () -> Void = {}
    var onEnd: () -> Void = {}
    private var startX: CGFloat = 0
    private var hovering = false { didSet { needsDisplay = true } }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onReset(); return }
        startX = event.locationInWindow.x
        onBegin()
    }
    override func mouseDragged(with event: NSEvent) {
        onDrag(event.locationInWindow.x - startX)
    }
    override func mouseUp(with event: NSEvent) { onEnd() }   // drag finished → persist

    override func draw(_ dirtyRect: NSRect) {
        guard hovering else { return }
        NSColor.brand.withAlphaComponent(0.55).setFill()
        let line = NSRect(x: bounds.midX - 1, y: 4, width: 2, height: bounds.height - 8)
        NSBezierPath(roundedRect: line, xRadius: 1, yRadius: 1).fill()
    }
}

/// Persists per-board-member manual column widths so a tuned board layout survives
/// an app restart (local to this Mac; keyed by member UUID).
enum BoardWidthsStore {
    private static let key = "liquidpad.boardColumnWidths"
    static func load() -> [UUID: CGFloat] {
        guard let raw = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] else { return [:] }
        var out: [UUID: CGFloat] = [:]
        for (k, v) in raw { if let id = UUID(uuidString: k) { out[id] = CGFloat(v) } }
        return out
    }
    static func save(_ widths: [UUID: CGFloat]) {
        var raw: [String: Double] = [:]
        for (id, w) in widths { raw[id.uuidString] = Double(w) }
        UserDefaults.standard.set(raw, forKey: key)
    }
}

/// WKWebView used for app previews. Inside a Kanban board, a horizontal-dominant
/// scroll pans the board instead of the page — so the board scrolls horizontally
/// but the page never does. Vertical scrolling still scrolls the page normally.
final class AppWebView: WKWebView {
    override func scrollWheel(with event: NSEvent) {
        var v: NSView? = superview
        while let cur = v {
            if let board = cur as? BoardScrollView {
                let dx = event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.deltaX
                let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.deltaY
                if abs(dx) > abs(dy) {
                    board.scrollWheel(with: event)
                    return
                }
                break
            }
            v = cur.superview
        }
        super.scrollWheel(with: event)
    }
}

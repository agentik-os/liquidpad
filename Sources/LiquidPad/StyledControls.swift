import AppKit

/// A clean, modern text input: rounded, soft fill, no 90s bezel, subtle accent
/// ring on focus. Reusable anywhere we take text.
final class LiquidTextField: NSView {
    let field = NSTextField()
    /// Invoked when the user presses Esc while editing (dismiss the hosting modal).
    var onCancel: (() -> Void)?
    private var focused = false { didSet { needsDisplay = true } }

    var stringValue: String {
        get { field.stringValue }
        set { field.stringValue = newValue }
    }
    var placeholder: String {
        get { field.placeholderString ?? "" }
        set { field.placeholderString = newValue }
    }

    init(placeholder: String = "", target: AnyObject? = nil, action: Selector? = nil) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous

        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.placeholderString = placeholder
        field.lineBreakMode = .byTruncatingTail
        field.cell?.usesSingleLineMode = true
        field.translatesAutoresizingMaskIntoConstraints = false
        field.target = target
        field.action = action
        field.delegate = self
        addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 11),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -11),
            field.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 34),
        ])
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func updateLayer() { refresh() }

    private func refresh() {
        layer?.backgroundColor = NSColor.textBackgroundColor.withAlphaComponent(0.5).cgColor
        layer?.borderWidth = focused ? 2 : 1
        layer?.borderColor = (focused ? NSColor.brand.withAlphaComponent(0.8)
                                      : NSColor.separatorColor.withAlphaComponent(0.6)).cgColor
    }

    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }
    @discardableResult override func becomeFirstResponder() -> Bool { window?.makeFirstResponder(field) ?? false }
}

extension LiquidTextField: NSTextFieldDelegate {
    func controlTextDidBeginEditing(_ obj: Notification) { focused = true }
    func controlTextDidEndEditing(_ obj: Notification) { focused = false }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.cancelOperation(_:)), let onCancel { onCancel(); return true }
        return false
    }
}

/// A Liquid-Glass search field: capsule shape, leading magnifier, placeholder,
/// trailing clear button, soft glass fill, accent ring on focus.
final class LiquidSearchField: NSView {
    let field = NSTextField()
    var onChange: (String) -> Void = { _ in }
    var onSubmit: () -> Void = {}
    private let clearButton = NSButton()
    private var focused = false { didSet { needsDisplay = true } }

    var stringValue: String {
        get { field.stringValue }
        set { field.stringValue = newValue; syncClear() }
    }
    var placeholder: String {
        get { field.placeholderString ?? "" }
        set { field.placeholderString = newValue }
    }

    init(placeholder: String = "Search") {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerCurve = .continuous

        let glass = NSImageView(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
            ?? NSImage())
        glass.contentTintColor = .secondaryLabelColor
        glass.translatesAutoresizingMaskIntoConstraints = false

        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.placeholderString = placeholder
        field.cell?.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.delegate = self
        field.target = self
        field.action = #selector(submit)
        field.translatesAutoresizingMaskIntoConstraints = false

        clearButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear")
        clearButton.isBordered = false
        clearButton.imagePosition = .imageOnly
        clearButton.contentTintColor = .tertiaryLabelColor
        clearButton.target = self
        clearButton.action = #selector(clear)
        clearButton.isHidden = true
        clearButton.translatesAutoresizingMaskIntoConstraints = false

        addSubview(glass); addSubview(field); addSubview(clearButton)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 36),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            glass.centerYAnchor.constraint(equalTo: centerYAnchor),
            glass.widthAnchor.constraint(equalToConstant: 15),
            glass.heightAnchor.constraint(equalToConstant: 15),
            field.leadingAnchor.constraint(equalTo: glass.trailingAnchor, constant: 8),
            field.centerYAnchor.constraint(equalTo: centerYAnchor),
            field.trailingAnchor.constraint(equalTo: clearButton.leadingAnchor, constant: -6),
            clearButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            clearButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            clearButton.widthAnchor.constraint(equalToConstant: 16),
            clearButton.heightAnchor.constraint(equalToConstant: 16),
        ])
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() { super.layout(); layer?.cornerRadius = bounds.height / 2 }
    override func updateLayer() { refresh() }
    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }
    @discardableResult override func becomeFirstResponder() -> Bool { window?.makeFirstResponder(field) ?? false }

    private func refresh() {
        layer?.backgroundColor = NSColor.textBackgroundColor.withAlphaComponent(0.45).cgColor
        layer?.borderWidth = focused ? 2 : 1
        layer?.borderColor = (focused ? NSColor.brand.withAlphaComponent(0.8)
                                      : NSColor.separatorColor.withAlphaComponent(0.5)).cgColor
    }
    private func syncClear() { clearButton.isHidden = field.stringValue.isEmpty }
    @objc private func clear() { field.stringValue = ""; syncClear(); onChange("") }
    @objc private func submit() { onSubmit() }
}

extension LiquidSearchField: NSTextFieldDelegate {
    func controlTextDidBeginEditing(_ obj: Notification) { focused = true }
    func controlTextDidEndEditing(_ obj: Notification) { focused = false }
    func controlTextDidChange(_ obj: Notification) { syncClear(); onChange(field.stringValue) }
}

/// A clean round checkbox (filled accent disc with a tick when on).
final class RoundCheck: NSButton {
    init(on: Bool, target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.target = target
        self.action = action
        self.state = on ? .on : .off
        isBordered = false
        title = ""
        setButtonType(.toggle)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 20).isActive = true
        heightAnchor.constraint(equalToConstant: 20).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 2, dy: 2)
        let on = state == .on
        let ring = NSBezierPath(ovalIn: r)
        ring.lineWidth = 1.6
        if on {
            NSColor.brand.setFill(); ring.fill()
            let tick = NSBezierPath()
            tick.move(to: NSPoint(x: r.minX + r.width * 0.26, y: r.midY + 0.5))
            tick.line(to: NSPoint(x: r.minX + r.width * 0.45, y: r.minY + r.height * 0.30))
            tick.line(to: NSPoint(x: r.minX + r.width * 0.76, y: r.maxY - r.height * 0.30))
            tick.lineWidth = 2; tick.lineCapStyle = .round; tick.lineJoinStyle = .round
            NSColor.white.setStroke(); tick.stroke()
        } else {
            NSColor.tertiaryLabelColor.setStroke(); ring.stroke()
        }
    }
}

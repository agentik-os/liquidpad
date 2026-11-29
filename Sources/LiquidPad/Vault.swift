import AppKit
import CryptoKit

// MARK: - Persistence

/// Per-app vault: a single global 4-digit PIN (stored only as a SHA256 hash) and
/// the set of locked app ids. Mirrors the PausedStore/MutedStore pattern.
enum VaultStore {
    private static let pinKey    = "liquidpad.vault.pin"      // SHA256 hex of the 4-digit PIN
    private static let lockedKey = "liquidpad.vault.locked"   // [String] of app uuidStrings

    /// Whether a global PIN has been set yet.
    static var hasPIN: Bool {
        !(UserDefaults.standard.string(forKey: pinKey)?.isEmpty ?? true)
    }

    static func hash(_ pin: String) -> String {
        let digest = SHA256.hash(data: Data(pin.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Store a new global PIN (hashed). Pass a 4-digit string.
    static func setPIN(_ pin: String) {
        UserDefaults.standard.set(hash(pin), forKey: pinKey)
    }

    // Throttle state persisted across relaunches so the (tiny) 4-digit space can't
    // be brute-forced by simply quitting and relaunching to reset an in-memory count.
    private static let failKey     = "liquidpad.vault.fails"      // Int: consecutive wrong tries
    private static let failTimeKey = "liquidpad.vault.failts"     // Double: last wrong-try time
    /// Quiet period after which the failed-attempt counter decays back to 0 so an
    /// honest user who fat-fingered earlier isn't punished a day later.
    private static let failDecay: TimeInterval = 3600

    private static var failedAttempts: Int {
        get {
            let last = UserDefaults.standard.double(forKey: failTimeKey)
            if last > 0, Date().timeIntervalSince1970 - last > failDecay { return 0 }
            return UserDefaults.standard.integer(forKey: failKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: failKey)
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: failTimeKey)
        }
    }

    /// Verify an entered PIN against the stored hash. Every wrong try increments a
    /// PERSISTED counter and applies an exponential backoff (from the 1st wrong try),
    /// so the 4-digit space can't be brute-forced in a tight loop or by relaunching.
    static func verify(_ pin: String) -> Bool {
        guard let stored = UserDefaults.standard.string(forKey: pinKey), !stored.isEmpty else { return false }
        let fails = failedAttempts
        if fails > 0 {
            // Non-blocking exponential backoff: REJECT a retry that arrives before the
            // deadline instead of Thread.sleep-ing the main run loop — the old sleep froze
            // the whole panel and every hosted web view (beachball) for up to 15s, because
            // verify() is called synchronously on the main thread from PIN entry.
            // 0.5s, 1s, 2s, 4s … capped at 15s.
            let backoff = min(15.0, pow(2.0, Double(fails - 1)) * 0.5)
            let last = UserDefaults.standard.double(forKey: failTimeKey)
            if last > 0, Date().timeIntervalSince1970 - last < backoff {
                failedAttempts = fails + 1   // consume the attempt → re-stamps the deadline (window grows)
                return false
            }
        }
        if hash(pin) == stored {
            UserDefaults.standard.removeObject(forKey: failKey)
            UserDefaults.standard.removeObject(forKey: failTimeKey)
            return true
        }
        failedAttempts = fails + 1
        return false
    }

    /// Remove the PIN AND clear every lock (clearing the PIN unlocks everything).
    static func clearPIN() {
        UserDefaults.standard.removeObject(forKey: pinKey)
        saveLocked([])
    }

    static func loadLocked() -> Set<UUID> {
        let arr = UserDefaults.standard.array(forKey: lockedKey) as? [String] ?? []
        return Set(arr.compactMap(UUID.init))
    }

    static func saveLocked(_ ids: Set<UUID>) {
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: lockedKey)
    }

    static func isLocked(_ id: UUID) -> Bool { loadLocked().contains(id) }

    static func setLocked(_ on: Bool, _ id: UUID) {
        var s = loadLocked()
        if on { s.insert(id) } else { s.remove(id) }
        saveLocked(s)
    }
}

// MARK: - PIN entry overlay

/// A full-panel overlay that asks for the 4-digit PIN with four dots.
///
/// Two modes:
///  - `.verify`: one entry; `onComplete(pin)` is called with the typed PIN, and the
///    presenter checks it (shaking on failure via `wrong()`).
///  - `.setNew`: enter, then re-enter to confirm; `onComplete(pin)` is called with the
///    confirmed PIN only when both match.
///
/// Mounted via the controller's `mountOverlay`. Convention-compliant: `.menu` glass,
/// cornerRadius 12, Esc → onClose.
final class PINEntryView: NSView {
    enum Mode { case verify, setNew }

    private let mode: Mode
    private let onComplete: (String) -> Void
    private let onClose: () -> Void

    private var entry = ""
    private var firstPass: String?          // setNew: the first entry awaiting confirmation
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitle = NSTextField(labelWithString: "")
    private var dots: [NSView] = []
    private let dotsRow = NSStackView()
    private let appName: String

    init(mode: Mode,
         appName: String = "",
         onComplete: @escaping (String) -> Void,
         onClose: @escaping () -> Void) {
        self.mode = mode
        self.appName = appName
        self.onComplete = onComplete
        self.onClose = onClose
        super.init(frame: .zero)
        wantsLayer = true
        build()
        refreshText()
    }
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    private func build() {
        let glass = NSVisualEffectView()
        glass.material = .menu; glass.blendingMode = .behindWindow; glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 12
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

        let lock = NSImageView(image: NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 30, weight: .regular)) ?? NSImage())
        lock.contentTintColor = .secondaryLabelColor
        lock.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.alignment = .center
        subtitle.font = .systemFont(ofSize: 12)
        subtitle.textColor = .secondaryLabelColor
        subtitle.alignment = .center

        dotsRow.orientation = .horizontal
        dotsRow.spacing = 18
        dotsRow.alignment = .centerY
        dotsRow.translatesAutoresizingMaskIntoConstraints = false
        for _ in 0..<4 {
            let d = NSView()
            d.wantsLayer = true
            d.layer?.cornerRadius = 7
            d.layer?.borderWidth = 1.5
            d.layer?.borderColor = NSColor.secondaryLabelColor.cgColor
            d.layer?.backgroundColor = NSColor.clear.cgColor
            d.translatesAutoresizingMaskIntoConstraints = false
            d.widthAnchor.constraint(equalToConstant: 14).isActive = true
            d.heightAnchor.constraint(equalToConstant: 14).isActive = true
            dots.append(d)
            dotsRow.addArrangedSubview(d)
        }

        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelTapped))
        cancel.isBordered = false
        cancel.contentTintColor = .brand
        cancel.font = .systemFont(ofSize: 13)

        let stack = NSStackView(views: [lock, titleLabel, subtitle, dotsRow, cancel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 16
        stack.setCustomSpacing(8, after: titleLabel)
        stack.setCustomSpacing(26, after: subtitle)
        stack.setCustomSpacing(26, after: dotsRow)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor), glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor), glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24),
        ])
    }

    private func refreshText() {
        switch mode {
        case .verify:
            titleLabel.stringValue = appName.isEmpty ? "Locked" : appName
            subtitle.stringValue = "Enter PIN to unlock"
        case .setNew:
            titleLabel.stringValue = firstPass == nil ? "Set a PIN" : "Confirm PIN"
            subtitle.stringValue = firstPass == nil
                ? "Choose a 4-digit PIN for the vault"
                : "Re-enter the PIN to confirm"
        }
        updateDots()
    }

    private func updateDots() {
        for (i, d) in dots.enumerated() {
            let filled = i < entry.count
            d.layer?.backgroundColor = filled ? NSColor.brand.cgColor : NSColor.clear.cgColor
            d.layer?.borderColor = (filled ? NSColor.brand : NSColor.secondaryLabelColor).cgColor
        }
    }

    /// Visual "wrong PIN" feedback: shake + reset entry.
    func wrong() {
        NSSound.beep()
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [-9, 9, -7, 7, -4, 4, 0]
        shake.duration = 0.4
        layer?.add(shake, forKey: "shake")
        entry = ""
        updateDots()
    }

    // MARK: - Key handling

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onClose(); return }                       // Esc
        if event.keyCode == 51 {                                           // Delete/Backspace
            if !entry.isEmpty { entry.removeLast(); updateDots() }
            return
        }
        guard let chars = event.charactersIgnoringModifiers else { super.keyDown(with: event); return }
        for ch in chars where ch.isNumber {
            guard entry.count < 4 else { break }
            entry.append(ch)
            updateDots()
            if entry.count == 4 { commit() }
        }
    }

    private func commit() {
        let pin = entry
        switch mode {
        case .verify:
            onComplete(pin)                 // presenter verifies; calls wrong() on failure
        case .setNew:
            if let first = firstPass {
                if first == pin {
                    onComplete(pin)
                } else {
                    firstPass = nil
                    entry = ""
                    refreshText()
                    wrong()
                }
            } else {
                firstPass = pin
                entry = ""
                refreshText()
            }
        }
    }

    @objc private func cancelTapped() { onClose() }
}

import AppKit
import SwiftTerm

/// A clickable folder header (collapsible group of SSH servers).
private final class SSHFolderHeader: NSView {
    var onClick: () -> Void = {}
    var onRename: () -> Void = {}
    override func mouseDown(with event: NSEvent) { onClick() }
    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        let it = menu.addItem(withTitle: "Rename folder…", action: #selector(renameTapped), keyEquivalent: "")
        it.target = self
        menu.popUp(positioning: nil, at: convert(event.locationInWindow, from: nil), in: self)
    }
    @objc private func renameTapped() { onRename() }
    // The whole header is one click target (left = collapse, right = rename); the labels
    // and icons inside are decorative, so route every hit to self.
    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(convert(point, from: superview)) ? self : nil
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

/// One persisted terminal tab: shell, or SSH (with the command to reconnect).
struct TerminalSessionDesc: Codable {
    var isSSH: Bool
    var command: String?   // ssh args for a connected SSH tab; nil = shell / unconnected
    var name: String
    // If the tab was a locked connection, re-gate it behind the LiquidPad password on restore.
    var lockHash: String? = nil
    var lockSalt: String? = nil
    // Stable per-tab id so a per-tab keyboard shortcut survives relaunch. Optional for
    // backward-compat with older saved data (a fresh id is assigned + persisted on restore).
    var id: UUID? = nil
    // SSH startup snippet + mosh flag, so a restored SSH tab re-runs its startup command
    // (e.g. "omg" on the remote) — without these it reconnected to a bare shell.
    var startup: String? = nil
    var mosh: Bool? = nil
}

extension Notification.Name {
    /// Posted when a terminal tab's global jump shortcut is added/removed, so the
    /// controller re-registers its Carbon hotkeys.
    static let lpTermTabShortcutsChanged = Notification.Name("lpTermTabShortcutsChanged")
}

/// A global keyboard shortcut bound to ONE terminal tab — jumps to LiquidPad, the
/// terminal tool, that tab, and re-runs its command if the session has died. Keyed by
/// (appID, tab NAME): the name survives relaunch (the home/auto-save restores tabs by
/// name), so the shortcut keeps pointing at the right tab — a UUID would not, because the
/// sticky home snapshot can recreate the tab with a different id.
struct TermTabShortcut: Codable {
    var appID: UUID      // the terminal tool (rail app)
    var name: String     // the tab's name
    var shortcut: Shortcut
}

/// Persists per-tab shortcuts so the controller can register them at launch without
/// mounting every terminal. Keyed independently of the live tab state.
enum TermTabShortcutStore {
    private static let key = "liquidpad.term.tabshortcuts.v1"
    static func all() -> [TermTabShortcut] {
        guard let d = UserDefaults.standard.data(forKey: key),
              let v = try? JSONDecoder().decode([TermTabShortcut].self, from: d) else { return [] }
        return v
    }
    private static func save(_ list: [TermTabShortcut]) {
        if let d = try? JSONEncoder().encode(list) { UserDefaults.standard.set(d, forKey: key) }
    }
    static func get(appID: UUID, name: String) -> TermTabShortcut? {
        all().first { $0.appID == appID && $0.name == name }
    }
    static func set(_ s: TermTabShortcut) {
        var list = all().filter { !($0.appID == s.appID && $0.name == s.name) }
        list.removeAll { $0.shortcut == s.shortcut }   // one combo per tab
        list.append(s)
        save(list)
    }
    static func remove(appID: UUID, name: String) {
        save(all().filter { !($0.appID == appID && $0.name == name) })
    }
    /// On rename, move the shortcut from the old name to the new one.
    static func rename(appID: UUID, from old: String, to new: String) {
        var list = all()
        guard let i = list.firstIndex(where: { $0.appID == appID && $0.name == old }) else { return }
        let sc = list[i].shortcut
        list[i].name = new
        // Drop any OTHER entry that already held the new name (avoid a duplicate key).
        list.removeAll { $0.appID == appID && $0.name == new && $0.shortcut != sc }
        save(list)
    }
}

/// Persists each terminal board's open tabs so they come back after a relaunch.
/// Keyed by appID ONLY (no signed-in account): terminal tabs are local machine state,
/// and the account email isn't loaded yet when a terminal restores at launch — keying by
/// account made "Set as home" save under "<email>" but restore under "local", silently
/// losing the arrangement. Old account-scoped data is migrated on first read.
/// The live shell/ssh processes can't survive a quit, but the tabs are recreated
/// and SSH tabs auto-reconnect.
enum TerminalSessionStore {
    /// Live "where you were last" — rewritten on every tab change (auto-save).
    private static func liveKey(_ appID: UUID) -> String { "liquidpad.term.tabs.\(appID.uuidString)" }
    /// A STICKY home arrangement set explicitly via "Set as home". NOT touched by the
    /// auto-save, so closing a tab afterwards can't erase it; if present it wins on reopen.
    private static func homeArrKey(_ appID: UUID) -> String { "liquidpad.term.harr.\(appID.uuidString)" }

    static func load(_ appID: UUID) -> [TerminalSessionDesc] {
        migrate(appID)
        guard let d = UserDefaults.standard.data(forKey: liveKey(appID)),
              let v = try? JSONDecoder().decode([TerminalSessionDesc].self, from: d) else { return [] }
        return v
    }
    static func save(_ descs: [TerminalSessionDesc], for appID: UUID) {
        if let d = try? JSONEncoder().encode(descs) { UserDefaults.standard.set(d, forKey: liveKey(appID)) }
    }

    /// The sticky home arrangement, or nil if none was set.
    static func loadHome(_ appID: UUID) -> [TerminalSessionDesc]? {
        migrate(appID)
        guard let d = UserDefaults.standard.data(forKey: homeArrKey(appID)) else { return nil }
        return try? JSONDecoder().decode([TerminalSessionDesc].self, from: d)
    }
    static func saveHome(_ descs: [TerminalSessionDesc], for appID: UUID) {
        if let d = try? JSONEncoder().encode(descs) { UserDefaults.standard.set(d, forKey: homeArrKey(appID)) }
    }
    static func clearHome(_ appID: UUID) { UserDefaults.standard.removeObject(forKey: homeArrKey(appID)) }
    static func hasHome(_ appID: UUID) -> Bool { migrate(appID); return UserDefaults.standard.data(forKey: homeArrKey(appID)) != nil }

    /// One-time per appID: copy any older account-scoped data (`liquidpad.term[.home].<acct>.<id>`)
    /// into the new account-less keys, preferring a real signed-in account (an "@" in the key)
    /// over the "local" fallback. This rescues a home saved before this fix.
    private static var migrated = Set<UUID>()
    private static func migrate(_ appID: UUID) {
        guard !migrated.contains(appID) else { return }
        migrated.insert(appID)
        let d = UserDefaults.standard
        let suffix = "." + appID.uuidString
        let live = liveKey(appID), home = homeArrKey(appID)
        func bestOld(home wantHome: Bool) -> Data? {
            var fallback: Data?
            for k in d.dictionaryRepresentation().keys
            where k.hasPrefix("liquidpad.term.") && k.hasSuffix(suffix) && k != live && k != home {
                guard k.contains(".home.") == wantHome, let data = d.data(forKey: k) else { continue }
                if k.contains("@") { return data }      // a real account → the authoritative copy
                fallback = data
            }
            return fallback
        }
        if d.data(forKey: home) == nil, let old = bestOld(home: true) { d.set(old, forKey: home) }
        if d.data(forKey: live) == nil, let old = bestOld(home: false) { d.set(old, forKey: live) }
    }
}

/// Persists the terminal font size (the ⌘+/−/0 zoom level), scoped to the signed-in
/// user, so the zoom you set is remembered across relaunches.
enum TerminalFont {
    // Global (not per-account): the zoom level is a machine preference, and a
    // per-account key risked a save/restore mismatch if the signed-in state differed.
    private static let key = "liquidpad.term.fontsize"
    static let defaultSize: CGFloat = 13
    static var size: CGFloat {
        get { let v = UserDefaults.standard.double(forKey: key); return (v >= 8 && v <= 28) ? CGFloat(v) : defaultSize }
        set { UserDefaults.standard.set(Double(max(8, min(28, newValue))), forKey: key) }
    }
}

/// Fully-transparent terminal background toggle (per user): the terminal paints no
/// background at all, so the desktop / panel glass shows straight through.
/// The terminal's three appearance modes, cycled by the little button in the tab bar.
enum TerminalMode: Int, CaseIterable {
    case dark = 0, light = 1, transparent = 2

    private static var key: String {
        let acct = AccountSession.shared.account?.email ?? "local"
        return "liquidpad.term.mode.\(acct)"
    }
    private static var legacyKey: String {
        let acct = AccountSession.shared.account?.email ?? "local"
        return "liquidpad.term.transparent.\(acct)"
    }
    static var current: TerminalMode {
        get {
            // Migrate the old on/off transparent bool the first time (on → transparent).
            if UserDefaults.standard.object(forKey: key) == nil {
                return UserDefaults.standard.bool(forKey: legacyKey) ? .transparent : .dark
            }
            return TerminalMode(rawValue: UserDefaults.standard.integer(forKey: key)) ?? .dark
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
    var glass: Bool { self == .transparent }
    var lightText: Bool { self != .light }  // dark + transparent → light text (readable over the see-through panel); light → dark text
    var next: TerminalMode { TerminalMode(rawValue: (rawValue + 1) % 3) ?? .dark }
    var symbol: String {
        switch self {
        case .dark: return "moon.fill"
        case .light: return "sun.max.fill"
        case .transparent: return "circle.lefthalf.filled"
        }
    }
    var label: String {
        switch self { case .dark: return "Dark"; case .light: return "Light"; case .transparent: return "Transparent" }
    }
}

/// Back-compat: a few layout spots still ask "is the terminal transparent?".
enum TerminalTransparency { static var on: Bool { TerminalMode.current.glass } }

/// SSH connection manager shown before an SSH session starts: type a full ssh
/// command (paste works), or pick a saved server. Saved servers can be renamed
/// or deleted.
final class SSHConnectView: NSView {
    var onConnect: (_ conn: SSHConnection) -> Void = { _ in }

    private let field = LiquidTextField()
    private let listStack = NSStackView()
    private let banner = NSTextField(labelWithString: "")
    private let prefill: String
    private let snippet = NSTextView()
    private let moshCheck = NSButton(checkboxWithTitle: "Use mosh", target: nil, action: nil)
    /// SSH (0) vs Local terminal (1): the screen doubles as a saved-shortcut launcher.
    private let modeSeg = NSSegmentedControl(labels: ["SSH", "Local terminal"],
                                             trackingMode: .selectOne, target: nil, action: nil)
    private var titleLabel: NSTextField!
    private var hintLabel: NSTextField!
    private var snippetLabel: NSTextField!
    private var snippetScroll: NSScrollView!
    /// SSH identity-key picker — auto-detects keys on this Mac (+ agent / Touch-ID keys).
    private let keyPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private var keyRow: NSView!
    private var localMode: Bool { modeSeg.selectedSegment == 1 }

    init(prefill: String = "", banner bannerText: String? = nil) {
        self.prefill = prefill
        super.init(frame: .zero)
        build()
        field.stringValue = prefill
        if let bannerText {
            banner.stringValue = bannerText
            banner.isHidden = false
        }
        applyMode()
        reloadSaved()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        let title = NSTextField(labelWithString: "Connect")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel = title

        // SSH ↔ Local terminal: switches what the field, hint and Save/Connect mean.
        modeSeg.selectedSegment = 0
        modeSeg.target = self
        modeSeg.action = #selector(modeChanged)
        modeSeg.translatesAutoresizingMaskIntoConstraints = false

        // A reconnect / error notice (hidden unless set). Orange so it reads as a
        // status, not a failure of the app itself.
        banner.font = .systemFont(ofSize: 12, weight: .medium)
        banner.textColor = .systemOrange
        banner.isHidden = true

        // Obviously-generic examples (RFC-5737 doc IP, standard key name) so the
        // hint never looks like one of your real servers.
        field.placeholder = "-p 22 user@example.com   ·   -i ~/.ssh/id_ed25519 admin@203.0.113.10   ·   user@my-server"
        field.field.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        field.field.target = self
        field.field.action = #selector(connectTyped)
        field.translatesAutoresizingMaskIntoConstraints = false

        let connect = GlassCapsuleButton(title: "Connect", accent: true)
        connect.target = self
        connect.action = #selector(connectTyped)
        connect.keyEquivalent = "\r"
        connect.heightAnchor.constraint(equalToConstant: 30).isActive = true
        connect.widthAnchor.constraint(greaterThanOrEqualToConstant: 96).isActive = true

        let save = GlassCapsuleButton(title: "Save", accent: false)
        save.target = self
        save.action = #selector(saveTyped)
        save.heightAnchor.constraint(equalToConstant: 30).isActive = true
        save.widthAnchor.constraint(greaterThanOrEqualToConstant: 64).isActive = true

        // Startup snippet — applied to the server you Save / Connect. (mosh is
        // currently disabled while a connection bug is investigated.)
        let snippetLabel = NSTextField(labelWithString: "STARTUP COMMANDS — run on connect (optional)")
        snippetLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        snippetLabel.textColor = .tertiaryLabelColor
        self.snippetLabel = snippetLabel

        snippet.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        snippet.isRichText = false
        snippet.isAutomaticQuoteSubstitutionEnabled = false
        snippet.isAutomaticDashSubstitutionEnabled = false
        snippet.drawsBackground = false
        snippet.textContainerInset = NSSize(width: 4, height: 6)
        snippet.isVerticallyResizable = true
        snippet.isHorizontallyResizable = false
        snippet.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        snippet.autoresizingMask = [.width]
        snippet.textContainer?.widthTracksTextView = true
        let snippetScroll = NSScrollView()
        snippetScroll.documentView = snippet
        snippetScroll.borderType = .lineBorder
        snippetScroll.hasVerticalScroller = true
        snippetScroll.drawsBackground = false
        snippetScroll.translatesAutoresizingMaskIntoConstraints = false
        snippetScroll.heightAnchor.constraint(equalToConstant: 56).isActive = true
        self.snippetScroll = snippetScroll

        let hint = NSTextField(labelWithString: "Type what you'd put after “ssh” (paste works). Your ~/.ssh/config is used. “Save” stores a server without connecting.")
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor
        hint.lineBreakMode = .byWordWrapping
        hint.maximumNumberOfLines = 2
        hintLabel = hint

        let savedHeader = NSTextField(labelWithString: "SAVED CONNECTIONS")
        savedHeader.font = .systemFont(ofSize: 11, weight: .semibold)
        savedHeader.textColor = .tertiaryLabelColor

        listStack.orientation = .vertical
        listStack.alignment = .leading
        listStack.spacing = 8
        listStack.edgeInsets = NSEdgeInsets(top: 8, left: 0, bottom: 16, right: 0)   // clean top/bottom padding
        listStack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = NSScrollView()
        scroll.documentView = listStack
        scroll.drawsBackground = false
        // No grey legacy scrollbar — it crowded the trash icons. Scrolls via
        // trackpad/wheel with an auto-hiding overlay scroller only.
        scroll.hasVerticalScroller = false
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .allowed
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let inputRow = NSStackView(views: [field, save, connect])
        inputRow.orientation = .horizontal
        inputRow.spacing = 8
        inputRow.translatesAutoresizingMaskIntoConstraints = false

        // Identity-key picker: auto-detected keys on this Mac (+ agent / Touch-ID).
        let keyLabel = NSTextField(labelWithString: "Key")
        keyLabel.font = .systemFont(ofSize: 12, weight: .medium); keyLabel.textColor = .secondaryLabelColor
        keyPopup.target = self
        keyPopup.action = #selector(keyChanged)
        keyPopup.translatesAutoresizingMaskIntoConstraints = false
        populateKeys()
        let kr = NSStackView(views: [keyLabel, keyPopup, NSView()])
        kr.orientation = .horizontal; kr.spacing = 8; kr.alignment = .centerY
        kr.translatesAutoresizingMaskIntoConstraints = false
        keyRow = kr

        let top = NSStackView(views: [title, modeSeg, banner, inputRow, keyRow, snippetLabel, snippetScroll, hint, savedHeader])
        top.orientation = .vertical
        top.alignment = .leading
        top.spacing = 8
        top.translatesAutoresizingMaskIntoConstraints = false
        addSubview(top)
        addSubview(scroll)

        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: topAnchor, constant: 24),
            top.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 26),
            top.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -26),
            inputRow.leadingAnchor.constraint(equalTo: top.leadingAnchor),
            inputRow.trailingAnchor.constraint(equalTo: top.trailingAnchor),
            keyRow.leadingAnchor.constraint(equalTo: top.leadingAnchor),
            keyRow.trailingAnchor.constraint(equalTo: top.trailingAnchor),
            snippetScroll.leadingAnchor.constraint(equalTo: top.leadingAnchor),
            snippetScroll.trailingAnchor.constraint(equalTo: top.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: top.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            listStack.topAnchor.constraint(equalTo: scroll.contentView.topAnchor, constant: 4),
            listStack.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            listStack.widthAnchor.constraint(equalTo: scroll.widthAnchor),
        ])
    }

    func focusField() { window?.makeFirstResponder(field) }

    /// Read the optional startup snippet + mosh flag from the form.
    private func formStartup() -> String { snippet.string.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func formMosh() -> Bool { moshCheck.state == .on }

    @objc private func modeChanged() { applyMode() }

    /// Retarget the field, hint, title and startup row for SSH vs Local mode.
    func applyMode() {
        let local = localMode
        titleLabel.stringValue = local ? "Run a terminal" : "Connect by SSH"
        field.placeholder = local
            ? "tmux attach   ·   cd ~/project && nvim   ·   htop"
            : "-p 22 user@example.com   ·   -i ~/.ssh/id_ed25519 admin@203.0.113.10   ·   user@my-server"
        hintLabel.stringValue = local
            ? "A local command run in a terminal (drops to a shell when it exits). Leave empty + Connect for a plain shell. “Save” stores a shortcut."
            : "Type what you'd put after “ssh” (paste works). Uses your real ssh — ~/.ssh/config, keys, agent, FIDO2 passkeys/security keys, certificates and Touch-ID agents (e.g. Secretive) all work. “Save” stores a server."
        // The startup field applies to both now: SSH runs it on the remote, a local
        // shortcut runs it first (setup) before its command.
        snippetLabel.stringValue = local ? "STARTUP COMMANDS — run when the terminal opens (optional)"
                                         : "STARTUP COMMANDS — run on connect (optional)"
        keyRow?.isHidden = local       // the SSH key picker only makes sense for SSH
    }

    /// Fill the key picker from the keys detected on this Mac (~/.ssh files + the agent).
    private func populateKeys() {
        keyPopup.removeAllItems()
        keyPopup.addItem(withTitle: "Default — config, agent & Touch ID")
        keyPopup.lastItem?.representedObject = nil
        for k in SSHKeys.files() {
            keyPopup.addItem(withTitle: "\(k.touchID ? "👆" : "🔑") \(k.name)")
            keyPopup.lastItem?.representedObject = "~/.ssh/\(k.name)"
        }
        let agent = SSHKeys.agentKeyLabels()
        if !agent.isEmpty {
            keyPopup.menu?.addItem(.separator())
            let header = NSMenuItem(title: "In your ssh-agent (used automatically):", action: nil, keyEquivalent: "")
            header.isEnabled = false
            keyPopup.menu?.addItem(header)
            for label in agent.prefix(6) {
                let it = NSMenuItem(title: "👆 \(label)", action: nil, keyEquivalent: "")
                it.isEnabled = false
                keyPopup.menu?.addItem(it)
            }
        }
    }

    @objc private func keyChanged() {
        setKeyInField(keyPopup.selectedItem?.representedObject as? String)
    }

    /// Add or remove a `-i <path>` token in the SSH field for the picked key.
    private func setKeyInField(_ path: String?) {
        var parts = field.stringValue.split(separator: " ").map(String.init)
        if let i = parts.firstIndex(of: "-i") { parts.removeSubrange(i...min(i + 1, parts.count - 1)) }
        if let path { parts.insert(contentsOf: ["-i", path], at: 0) }
        field.stringValue = parts.joined(separator: " ")
        window?.makeFirstResponder(field)
    }

    /// Return the connection the form currently describes (SSH server or local shortcut).
    /// When `persist` is true it's also remembered in the saved list. An empty local
    /// command is a transient "just open a shell" connection — never saved.
    private func formConnection(persist: Bool) -> SSHConnection {
        let cmd = field.stringValue.trimmingCharacters(in: .whitespaces)
        let snip = formStartup()
        if localMode {
            if cmd.isEmpty && snip.isEmpty {
                return SSHConnection(name: "Terminal", command: "", local: true)   // plain shell
            }
            let name = SSHStore.localName(for: cmd.isEmpty ? snip : cmd)
            if persist { SSHStore.remember(command: cmd, name: name, startup: snip, local: true) }
            return SSHConnection(name: name, command: cmd, startup: snip.isEmpty ? nil : snip, local: true)
        }
        let useMosh = formMosh()
        if persist { SSHStore.remember(command: cmd, name: SSHStore.defaultName(for: cmd), startup: snip, mosh: useMosh) }
        return SSHConnection(name: SSHStore.defaultName(for: cmd), command: cmd,
                             startup: snip.isEmpty ? nil : snip, mosh: useMosh ? true : nil)
    }

    @objc private func connectTyped() {
        let empty = field.stringValue.trimmingCharacters(in: .whitespaces).isEmpty
        // Empty Connect (either SSH or Local mode) → just open a local terminal that runs
        // "cd" (a fresh home shell), named "terminal". No beep, no blank field needed.
        if empty {
            onConnect(SSHConnection(name: "terminal", command: "cd", local: true))
            return
        }
        // Remember a real launch so it lands in SAVED CONNECTIONS.
        onConnect(formConnection(persist: true))
    }

    /// Save the typed command as a connection WITHOUT launching it.
    @objc private func saveTyped() {
        guard !field.stringValue.trimmingCharacters(in: .whitespaces).isEmpty else { NSSound.beep(); return }
        let c = formConnection(persist: true)
        reloadSaved()
        banner.stringValue = "Saved “\(c.name)”."
        banner.textColor = .systemGreen
        banner.isHidden = false
    }

    /// Collapsed folder names (persisted).
    private var collapsedGroups: Set<String> =
        Set(UserDefaults.standard.stringArray(forKey: "liquidpad.ssh.collapsed") ?? [])
    private func persistCollapsed() {
        UserDefaults.standard.set(Array(collapsedGroups), forKey: "liquidpad.ssh.collapsed")
    }

    private func reloadSaved() {
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let saved = SSHStore.load()
        if saved.isEmpty {
            let empty = NSTextField(labelWithString: "No saved servers yet. Connect once and it's remembered.")
            empty.font = .systemFont(ofSize: 12)
            empty.textColor = .tertiaryLabelColor
            listStack.addArrangedSubview(empty)
            return
        }
        // Activate the width constraint AFTER the row is in the stack (doing it inside the
        // builders, before a common ancestor exists, throws an NSException).
        func add(_ v: NSView) {
            listStack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        }
        // Ungrouped servers first, then each group as a collapsible folder.
        for conn in saved where (conn.group ?? "").isEmpty { add(savedRow(conn)) }
        for g in SSHStore.groups() {
            let members = saved.filter { $0.group == g }
            let collapsed = collapsedGroups.contains(g)
            add(folderHeader(g, count: members.count, collapsed: collapsed))
            if !collapsed { for conn in members { add(savedRow(conn)) } }
        }
    }

    /// A collapsible folder header for a group of servers.
    private func folderHeader(_ name: String, count: Int, collapsed: Bool) -> NSView {
        let chevron = NSImageView()
        chevron.image = NSImage(systemSymbolName: collapsed ? "chevron.right" : "chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold))
        chevron.contentTintColor = .secondaryLabelColor
        let folder = NSImageView()
        folder.image = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .regular))
        folder.contentTintColor = .brand
        let label = NSTextField(labelWithString: name)
        label.font = .systemFont(ofSize: 12.5, weight: .semibold)
        let badge = NSTextField(labelWithString: "\(count)")
        badge.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular); badge.textColor = .tertiaryLabelColor

        let stack = NSStackView(views: [chevron, folder, label, NSView(), badge])
        stack.orientation = .horizontal; stack.alignment = .centerY; stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        let header = SSHFolderHeader()
        header.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: header.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -4),
            stack.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -10),
        ])
        header.onClick = { [weak self] in
            guard let self else { return }
            if self.collapsedGroups.contains(name) { self.collapsedGroups.remove(name) }
            else { self.collapsedGroups.insert(name) }
            self.persistCollapsed(); self.reloadSaved()
        }
        header.onRename = { [weak self] in self?.renameGroup(name) }
        header.toolTip = "Right-click to rename this folder"
        return header
    }

    /// Set, change, or remove a connection's LiquidPad password (a soft lock asked
    /// before it opens). Empty password = remove. The password is never stored, only its salted hash.
    private func setLock(_ conn: SSHConnection) {
        let locked = conn.lockHash != nil
        let alert = NSAlert()
        alert.messageText = locked ? "Change LiquidPad password" : "Lock this connection"
        alert.informativeText = "A LiquidPad-only password, asked before this "
            + (conn.local == true ? "terminal" : "session")
            + " opens — an extra lock, just in case. Leave empty to remove it."
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = locked ? "New password (empty = remove)" : "Password"
        alert.accessoryView = field
        alert.addButton(withTitle: locked ? "Update" : "Lock")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        SSHStore.setLock(conn.id, password: field.stringValue)
        reloadSaved()
    }

    /// Rename a folder (right-click a folder header): moves every member to the new name.
    private func renameGroup(_ old: String) {
        let alert = NSAlert()
        alert.messageText = "Rename folder"
        alert.informativeText = "All connections in “\(old)” move to the new name."
        let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        tf.stringValue = old
        alert.accessoryView = tf
        alert.addButton(withTitle: "Rename"); alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let new = tf.stringValue.trimmingCharacters(in: .whitespaces)
        guard !new.isEmpty, new != old else { return }
        SSHStore.renameGroup(old, to: new)
        if collapsedGroups.remove(old) != nil { collapsedGroups.insert(new); persistCollapsed() }
        reloadSaved()
    }

    /// Which saved servers currently show their address (hidden by default).
    private var revealed: Set<UUID> = []

    private func savedRow(_ conn: SSHConnection) -> NSView {
        let isLocal = conn.local == true
        let isOpen = revealed.contains(conn.id)

        // A type glyph so SSH servers and local terminal shortcuts read apart at a glance.
        let typeIcon = NSImageView()
        typeIcon.image = NSImage(systemSymbolName: isLocal ? "terminal" : "server.rack", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .regular))
        typeIcon.contentTintColor = .brand
        typeIcon.setContentHuggingPriority(.required, for: .horizontal)
        let name = NSTextField(labelWithString: conn.name)
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        let nameRow = NSStackView(views: [typeIcon, name])
        nameRow.orientation = .horizontal; nameRow.alignment = .centerY; nameRow.spacing = 6

        // Local shortcuts show their command outright (not a secret). SSH addresses stay
        // hidden behind the eye; strip a stray leading "ssh" so we never show "ssh ssh …".
        var raw = conn.command.trimmingCharacters(in: .whitespaces)
        if raw.hasPrefix("ssh ") { raw = String(raw.dropFirst(4)) }
        let cmdText = isLocal ? conn.command : (isOpen ? "ssh " + raw : "•••••••••  hidden")
        let cmd = NSTextField(labelWithString: cmdText)
        cmd.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        cmd.textColor = (isLocal || isOpen) ? .secondaryLabelColor : .tertiaryLabelColor
        cmd.lineBreakMode = .byTruncatingTail
        let text = NSStackView(views: [nameRow, cmd])
        text.orientation = .vertical; text.alignment = .leading; text.spacing = 2

        // The eye (reveal address) is SSH-only — a local command is already shown.
        let eye = icon(isOpen ? "eye.slash" : "eye", isOpen ? "Hide address" : "Show address") { [weak self] in
            if isOpen { self?.revealed.remove(conn.id) } else { self?.revealed.insert(conn.id) }
            self?.reloadSaved()
        }
        let connect = icon("arrow.right.circle.fill", isLocal ? "Run" : "Connect") { [weak self] in
            self?.onConnect(conn)
        }
        let rename = icon("pencil", "Edit") { [weak self] in self?.editServer(conn) }
        let isLocked = conn.lockHash != nil
        let lockBtn = icon(isLocked ? "lock.fill" : "lock",
                           isLocked ? "Locked — click to change or remove the password"
                                    : "Add a LiquidPad password") { [weak self] in self?.setLock(conn) }
        lockBtn.contentTintColor = isLocked ? .brand : .secondaryLabelColor
        var groupBtn: NSButton!
        groupBtn = icon("folder", "Move to group") { [weak self] in
            self?.showGroupMenu(for: conn, in: groupBtn)
        }
        let del = icon("trash", "Delete") { [weak self] in
            SSHStore.remove(conn.id); self?.revealed.remove(conn.id); self?.reloadSaved()
        }
        let actions = NSStackView(views: isLocal ? [connect, lockBtn, rename, groupBtn, del]
                                                 : [eye, connect, lockBtn, rename, groupBtn, del])
        actions.orientation = .horizontal; actions.alignment = .centerY; actions.spacing = 10

        let row = NSStackView(views: [text, NSView(), actions])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 10
        row.edgeInsets = NSEdgeInsets(top: 16, left: 14, bottom: 16, right: 14)
        row.translatesAutoresizingMaskIntoConstraints = false

        // A frosted-glass card per server: adapts to light (glass mode) and dark
        // (solid mode) automatically, with a hairline border for definition.
        let card = NSVisualEffectView()
        card.material = .menu
        card.blendingMode = .withinWindow
        card.state = .active
        card.wantsLayer = true
        card.layer?.cornerRadius = 10
        card.layer?.cornerCurve = .continuous
        card.layer?.masksToBounds = true
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor.separatorColor.cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: card.topAnchor),
            row.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        ])
        return card
    }

    /// Edit a saved connection: its name, command, and (SSH only) startup snippet.
    private func editServer(_ conn: SSHConnection) {
        let isLocal = conn.local == true
        let alert = NSAlert()
        alert.messageText = isLocal ? "Edit terminal shortcut" : "Edit server"
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        let W: CGFloat = 380
        let box = NSView(frame: NSRect(x: 0, y: 0, width: W, height: 196))

        let nameF = NSTextField(frame: NSRect(x: 0, y: 166, width: W, height: 24))
        nameF.stringValue = conn.name
        nameF.placeholderString = "Name"

        let cmdF = NSTextField(frame: NSRect(x: 0, y: 134, width: W, height: 24))
        cmdF.stringValue = conn.command
        cmdF.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        cmdF.placeholderString = isLocal ? "tmux attach   ·   cd ~/project && nvim" : "user@host   ·   -p 22 user@host"

        let label = NSTextField(labelWithString: isLocal ? "Startup commands — run before the command, when the terminal opens" : "Startup commands — run on connect")
        label.frame = NSRect(x: 0, y: 110, width: W, height: 16)
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor

        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: W, height: 100))
        tv.string = conn.startup ?? ""
        tv.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        tv.isRichText = false
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.minSize = NSSize(width: 0, height: 0)
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.containerSize = NSSize(width: W, height: CGFloat.greatestFiniteMagnitude)
        tv.textContainer?.widthTracksTextView = true
        let sc = NSScrollView(frame: NSRect(x: 0, y: 0, width: W, height: 100))
        sc.documentView = tv
        sc.hasVerticalScroller = true
        sc.borderType = .lineBorder

        box.addSubview(nameF); box.addSubview(cmdF); box.addSubview(label); box.addSubview(sc)
        alert.accessoryView = box

        if alert.runModal() == .alertFirstButtonReturn {
            let n = nameF.stringValue.trimmingCharacters(in: .whitespaces)
            let c = cmdF.stringValue.trimmingCharacters(in: .whitespaces)
            SSHStore.update(conn.id,
                            name: n.isEmpty ? conn.name : n,
                            command: c.isEmpty ? conn.command : c,
                            startup: tv.string.trimmingCharacters(in: .whitespacesAndNewlines),
                            mosh: conn.mosh ?? false)
            reloadSaved()
        }
    }

    private var actions: [NSButton: () -> Void] = [:]
    /// Pop the "move to group" menu for a server.
    private func showGroupMenu(for conn: SSHConnection, in view: NSView) {
        let menu = NSMenu()
        let groups = SSHStore.groups()
        for g in groups {
            let it = menu.addItem(withTitle: g, action: #selector(assignGroup(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = [conn.id.uuidString, g]; it.state = conn.group == g ? .on : .off
        }
        if !groups.isEmpty { menu.addItem(.separator()) }
        let nw = menu.addItem(withTitle: "New group…", action: #selector(newGroupFor(_:)), keyEquivalent: "")
        nw.target = self; nw.representedObject = conn.id.uuidString
        if conn.group != nil {
            let rm = menu.addItem(withTitle: "Remove from group", action: #selector(assignGroup(_:)), keyEquivalent: "")
            rm.target = self; rm.representedObject = [conn.id.uuidString, ""]
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.maxY + 4), in: view)
    }
    @objc private func assignGroup(_ sender: NSMenuItem) {
        guard let p = sender.representedObject as? [String], p.count == 2, let id = UUID(uuidString: p[0]) else { return }
        SSHStore.setGroup(id, p[1].isEmpty ? nil : p[1]); reloadSaved()
    }
    @objc private func newGroupFor(_ sender: NSMenuItem) {
        guard let s = sender.representedObject as? String, let id = UUID(uuidString: s) else { return }
        let alert = NSAlert()
        alert.messageText = "New group"
        alert.informativeText = "Folder name (e.g. Clients, Personal, Prod, Gaming)."
        let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        alert.accessoryView = tf
        alert.addButton(withTitle: "Create"); alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            SSHStore.setGroup(id, tf.stringValue); reloadSaved()
        }
    }

    private func icon(_ symbol: String, _ tip: String, _ action: @escaping () -> Void) -> NSButton {
        let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: tip) ?? NSImage(),
                         target: self, action: #selector(run(_:)))
        b.isBordered = false
        b.toolTip = tip
        b.contentTintColor = (symbol == "trash") ? .secondaryLabelColor : .brand
        actions[b] = action
        return b
    }
    @objc private func run(_ sender: NSButton) { actions[sender]?() }
}

/// One terminal session (shell or SSH). Adapts to light/dark; padding matches the
/// terminal background so the whole area is one uniform colour.
final class TerminalSessionView: NSView {
    let term: LocalProcessTerminalView = DropTerminalView(frame: .zero)
    /// Frosted-glass backing, shown only in "transparent / glass" mode so the
    /// terminal reads as Liquid Glass (with dark text) instead of dead-clear.
    private let glassBackdrop = NSVisualEffectView()
    /// Stable id for this tab — persisted so a per-tab keyboard shortcut keeps pointing here
    /// across relaunches.
    let id: UUID
    /// Whether this session currently runs SSH (vs a local shell). Mutable because the
    /// SSH connect screen can launch a saved LOCAL shortcut, flipping the session to local.
    private(set) var isSSH: Bool
    var title: String
    var onTitleChange: () -> Void = {}

    private var started = false
    private var connectView: SSHConnectView?
    private var reconnectBar: NSView?
    private var lastCommand = ""
    private var lastStartup = ""      // startup snippet for the current SSH session
    /// A local command this (non-SSH) tab runs on start, e.g. "tmux attach" — saved in the
    /// arrangement so reopening the terminal re-runs it (your tmux/rmux sessions come back).
    var localCommand: String?
    private var lastMosh = false      // connect via mosh instead of ssh
    /// Optional LiquidPad lock (salted hash + salt). When set and not yet unlocked, start()
    /// shows a password gate over the terminal instead of launching.
    var lock: (hash: String, salt: String)?
    private var unlocked = false
    private var lockOverlay: NSView?
    private weak var lockField: NSSecureTextField?

    init(isSSH: Bool, id: UUID = UUID()) {
        self.isSSH = isSSH
        self.id = id
        self.title = isSSH ? "ssh" : "Terminal"
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.masksToBounds = true

        // Frosted glass backing (behind the terminal) for transparent/glass mode.
        glassBackdrop.blendingMode = .behindWindow
        glassBackdrop.state = .inactive          // hidden by default → don't blur for nothing
        glassBackdrop.material = .underWindowBackground
        glassBackdrop.wantsLayer = true
        glassBackdrop.layer?.cornerRadius = 10
        glassBackdrop.layer?.masksToBounds = true
        glassBackdrop.isHidden = true
        glassBackdrop.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glassBackdrop)

        term.translatesAutoresizingMaskIntoConstraints = false
        term.processDelegate = self
        addSubview(term)
        NSLayoutConstraint.activate([
            glassBackdrop.topAnchor.constraint(equalTo: topAnchor),
            glassBackdrop.bottomAnchor.constraint(equalTo: bottomAnchor),
            glassBackdrop.leadingAnchor.constraint(equalTo: leadingAnchor),
            glassBackdrop.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        // Comfortable padding around the terminal text by default. It's removed for
        // full-screen TUIs (tmux/screen/vim/htop… — anything on the ALTERNATE screen
        // buffer) so those fill edge-to-edge. The uniform session background fills the
        // padding area, so it stays a clean rounded block either way.
        let p = TerminalSessionView.terminalPadding
        let t = term.topAnchor.constraint(equalTo: topAnchor, constant: p)
        let b = term.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -p)
        let l = term.leadingAnchor.constraint(equalTo: leadingAnchor, constant: p)
        let r = term.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -p)
        termInsets = (top: t, bottom: b, leading: l, trailing: r)
        NSLayoutConstraint.activate([t, b, l, r])

        if isSSH {
            showConnectForm()
        }
        // A non-SSH session is started by the board via boot(), AFTER localCommand / lock
        // are configured — starting here would race those and launch a bare shell.
        applyAppearance()
        applySavedFontSize()   // restore the user's saved ⌘+/− zoom level
        startAltScreenWatch()  // drop the padding while a full-screen TUI is up
    }

    /// Launch a non-SSH session once the board has set its command / lock. Safe to call
    /// once; start()'s own guard ignores a second call.
    func boot() { start() }

    required init?(coder: NSCoder) { fatalError() }

    /// Inner padding around the terminal text at the SHELL prompt (so text isn't glued to
    /// the edge). Full-screen TUIs drop it to 0 (alt-screen watch). The padding area shows
    /// the SESSION background, which now tracks the terminal's REAL background colour (see
    /// applyTerminalBackground), so it never reads as a black frame.
    static let terminalPadding: CGFloat = 8
    private var termInsets: (top: NSLayoutConstraint, bottom: NSLayoutConstraint,
                             leading: NSLayoutConstraint, trailing: NSLayoutConstraint)!
    private var currentPad: CGFloat = -1
    private var altWatch: Timer?

    private func setTerminalPadding(_ p: CGFloat) {
        guard currentPad != p, termInsets != nil else { return }
        currentPad = p
        termInsets.top.constant = p
        termInsets.bottom.constant = -p
        termInsets.leading.constant = p
        termInsets.trailing.constant = -p
    }

    /// Poll the alternate-screen flag: full-screen TUIs (tmux, vim, htop, less…) run
    /// on the alternate buffer — drop the padding so they fill the whole area; restore
    /// it at the shell prompt.
    private func startAltScreenWatch() {
        altWatch?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            guard let self else { return }
            // Idle while this terminal isn't actually on screen — no point forcing layout +
            // a background sniff 3×/s for nothing. `isHiddenOrHasHiddenAncestor` catches an
            // inactive TAB, but the panel being ordered-out/occluded leaves window != nil and
            // isHidden == false, so ALSO gate on the window genuinely being visible — that
            // (the panel-hidden case) was the real per-tab CPU drip behind a closed launcher.
            guard let win = self.window, win.occlusionState.contains(.visible),
                  !self.isHiddenOrHasHiddenAncestor else { return }
            let alt = self.term.getTerminal().isCurrentBufferAlternate
            self.setTerminalPadding(alt ? 0 : TerminalSessionView.terminalPadding)
            self.needsLayout = true   // re-sniff the TUI background as it repaints
        }
        t.tolerance = 0.1   // let macOS coalesce the wakeups (battery)
        altWatch = t
    }

    deinit { altWatch?.invalidate() }

    /// Show (or re-show) the SSH connect form on top of the terminal — used both at
    /// the start and after a session ends (auth denied / disconnect), so a dead
    /// terminal never strands you: the form comes back, pre-filled, ready to retry.
    private func showConnectForm(prefill: String = "", banner: String? = nil) {
        // Hide the (empty) terminal behind the form so its block cursor doesn't show
        // as a stray white square in the corner through the transparent form.
        term.isHidden = true
        connectView?.removeFromSuperview()
        let cv = SSHConnectView(prefill: prefill, banner: banner)
        cv.onConnect = { [weak self] conn in self?.connect(conn) }
        cv.translatesAutoresizingMaskIntoConstraints = false
        addSubview(cv)
        NSLayoutConstraint.activate([
            cv.topAnchor.constraint(equalTo: topAnchor),
            cv.bottomAnchor.constraint(equalTo: bottomAnchor),
            cv.leadingAnchor.constraint(equalTo: leadingAnchor),
            cv.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        connectView = cv
        DispatchQueue.main.async { cv.focusField() }
    }

    /// Connect from outside (e.g. a saved server picked in the “+” menu).
    func connectExternally(_ conn: SSHConnection) {
        SSHStore.remember(command: conn.command, name: conn.name, startup: conn.startup,
                          mosh: conn.mosh, local: conn.local == true)
        connect(conn)
    }

    private func connect(_ conn: SSHConnection) {
        term.isHidden = false            // bring the live terminal back for the session
        connectView?.removeFromSuperview()
        connectView = nil
        reconnectBar?.removeFromSuperview(); reconnectBar = nil
        title = conn.name
        onTitleChange()
        started = false                 // allow start() to (re)launch the process
        // Arm the LiquidPad lock if this connection carries one (don't clear a lock the
        // board already set when relaunching from a reconstructed, lockless connection).
        if let h = conn.lockHash, let s = conn.lockSalt { lock = (h, s); unlocked = false }
        if conn.local == true {
            // A local terminal shortcut launched from the SSH screen: run it as a local
            // shell command instead of ssh (startup setup first, then the command), and
            // flip this session to local so start() and the descriptor treat it as a shell.
            isSSH = false
            localCommand = SSHStore.localRun(conn)
            lastCommand = ""
        } else {
            isSSH = true
            localCommand = nil
            lastCommand = conn.command
            lastStartup = conn.startup ?? ""
            lastMosh = conn.mosh ?? false
        }
        start()
        window?.makeFirstResponder(term)
    }

    /// A slim status bar shown WHEN an SSH session ends, pinned over the top of the
    /// terminal so the ssh output (e.g. “Permission denied”, “Connection refused”)
    /// stays readable underneath — instead of being hidden by the full connect form.
    private func showReconnectBar(_ message: String) {
        reconnectBar?.removeFromSuperview()
        let bar = NSVisualEffectView()
        bar.material = .hudWindow; bar.blendingMode = .withinWindow; bar.state = .active
        bar.wantsLayer = true; bar.layer?.cornerRadius = 8
        bar.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: message)
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let reconnect = barButton("Reconnect", #selector(reconnectInPlace))
        let servers = barButton("Servers…", #selector(serversTapped))
        let row = NSStackView(views: [label, NSView(), reconnect, servers])
        row.orientation = .horizontal; row.alignment = .centerY; row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(row)
        addSubview(bar)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            bar.heightAnchor.constraint(equalToConstant: 36),
            row.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -8),
            row.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        ])
        reconnectBar = bar
    }

    private func barButton(_ title: String, _ action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action)
        b.bezelStyle = .rounded
        b.controlSize = .small
        b.font = .systemFont(ofSize: 11, weight: .medium)
        return b
    }

    /// Re-run the last command in the SAME terminal (its output/history stays).
    @objc private func reconnectInPlace() {
        reconnectBar?.removeFromSuperview(); reconnectBar = nil
        guard !lastCommand.isEmpty else { showConnectForm(); return }
        started = false
        start()
        window?.makeFirstResponder(term)
    }

    /// Open the full connect form to pick / type another server.
    @objc private func serversTapped() {
        reconnectBar?.removeFromSuperview(); reconnectBar = nil
        showConnectForm(prefill: lastCommand)
    }

    private func start() {
        // A locked connection asks for the LiquidPad password before anything launches.
        if lock != nil, !unlocked { showLockOverlay(); return }
        guard !started else { return }
        started = true
        terminated = false
        let env = Self.childEnvironment()
        if isSSH {
            let (exe, args) = sshInvocation()
            term.startProcess(executable: exe, args: args, environment: env, execName: nil)
        } else {
            let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
            if let cmd = localCommand?.trimmingCharacters(in: .whitespacesAndNewlines), !cmd.isEmpty {
                // Run the saved command, then drop into an interactive login shell so the tab
                // stays usable after it exits (e.g. after a tmux detach you're back at a prompt).
                term.startProcess(executable: shell, args: ["-l", "-c", "\(cmd); exec \(shell) -l"],
                                  environment: env, execName: nil)
            } else {
                term.startProcess(executable: shell, args: ["-l"], environment: env, execName: nil)
            }
        }
        // startProcess re-inits the terminal and resets the font to default — re-apply
        // the saved ⌘+/− zoom right after, and once more next runloop in case SwiftTerm
        // resets it again when the first output/layout lands. This is why the zoom
        // wasn't sticking across relaunches.
        applySavedFontSize()
        DispatchQueue.main.async { [weak self] in self?.applySavedFontSize() }
    }

    /// A password gate shown over the terminal for a locked connection. Unlocking removes
    /// it and launches the session; a wrong password just beeps and clears the field.
    private func showLockOverlay() {
        guard let lock, lockOverlay == nil else { return }
        term.isHidden = true
        connectView?.isHidden = true

        let dim = NSView()
        dim.wantsLayer = true
        dim.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.22).cgColor
        dim.translatesAutoresizingMaskIntoConstraints = false

        let card = NSVisualEffectView()
        card.material = .hudWindow; card.blendingMode = .withinWindow; card.state = .active
        card.wantsLayer = true
        card.layer?.cornerRadius = 16; card.layer?.cornerCurve = .continuous; card.layer?.masksToBounds = true
        card.layer?.borderWidth = 1; card.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false

        let glyph = NSImageView(image: NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 22, weight: .semibold)) ?? NSImage())
        glyph.contentTintColor = .brand
        let titleL = NSTextField(labelWithString: "Locked")
        titleL.font = .systemFont(ofSize: 14, weight: .semibold)
        titleL.alignment = .center
        let sub = NSTextField(labelWithString: "Enter the LiquidPad password to open “\(title)”.")
        sub.font = .systemFont(ofSize: 11); sub.textColor = .secondaryLabelColor
        sub.alignment = .center; sub.lineBreakMode = .byWordWrapping; sub.maximumNumberOfLines = 2
        sub.preferredMaxLayoutWidth = 240

        let field = NSSecureTextField()
        field.placeholderString = "Password"
        field.target = self; field.action = #selector(unlockSubmit)
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 240).isActive = true
        lockField = field

        let unlock = GlassCapsuleButton(title: "Unlock", accent: true)
        unlock.target = self; unlock.action = #selector(unlockSubmit)
        unlock.heightAnchor.constraint(equalToConstant: 30).isActive = true
        unlock.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true

        let stack = NSStackView(views: [glyph, titleL, sub, field, unlock])
        stack.orientation = .vertical; stack.alignment = .centerX; stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        addSubview(dim); addSubview(card)

        NSLayoutConstraint.activate([
            dim.topAnchor.constraint(equalTo: topAnchor),
            dim.bottomAnchor.constraint(equalTo: bottomAnchor),
            dim.leadingAnchor.constraint(equalTo: leadingAnchor),
            dim.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -22),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 26),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -26),
        ])
        // dim holds both; track them together for teardown.
        lockOverlay = dim
        lockCard = card
        DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(field) }
    }
    private var lockCard: NSView?

    @objc private func unlockSubmit() {
        guard let lock, let pw = lockField?.stringValue else { return }
        if LPLock.verify(pw, hash: lock.hash, salt: lock.salt) {
            unlocked = true
            lockOverlay?.removeFromSuperview(); lockOverlay = nil
            lockCard?.removeFromSuperview(); lockCard = nil
            connectView?.isHidden = false
            term.isHidden = false          // showLockOverlay hid it; start() won't un-hide on its own
            start()
            window?.makeFirstResponder(term)
        } else {
            NSSound.beep()
            lockField?.stringValue = ""
        }
    }

    /// Build (executable, argv) for the current SSH session, honouring the startup
    /// snippet and the mosh flag. argv goes straight to execve (no shell quoting).
    private func sshInvocation() -> (String, [String]) {
        let sshArgs = SSHStore.args(from: lastCommand)
        let snip = lastStartup.trimmingCharacters(in: .whitespacesAndNewlines)
        // Run the snippet, then drop into a login shell so the session stays interactive.
        let remote: String? = snip.isEmpty ? nil : snip + "\nexec \"${SHELL:-/bin/sh}\" -l"
        if Self.moshEnabled, lastMosh, let mosh = Self.moshPath() {
            // mosh: ssh-options via --ssh=, then user@host, then an optional command.
            let targetIdx = sshArgs.firstIndex(where: { $0.contains("@") })
                ?? (sshArgs.isEmpty ? -1 : sshArgs.count - 1)
            let target = sshArgs.indices.contains(targetIdx) ? sshArgs[targetIdx] : ""
            let opts = targetIdx > 0 ? Array(sshArgs[0..<targetIdx]) : []
            var m: [String] = []
            if !opts.isEmpty { m.append("--ssh=ssh " + opts.joined(separator: " ")) }
            if !target.isEmpty { m.append(target) }
            if let remote { m += ["--", "/bin/sh", "-c", remote] }
            return (mosh, m)
        }
        var a = sshArgs
        if let remote { a += ["-t", remote] }   // -t forces a TTY for the interactive shell
        return ("/usr/bin/ssh", a)
    }

    /// mosh is temporarily disabled while a connection bug is investigated; flip to
    /// true to re-enable the mosh launch path (and restore the form checkbox).
    private static let moshEnabled = false

    /// First installed mosh binary, if any (Homebrew arm64/Intel, then /usr/bin).
    private static func moshPath() -> String? {
        ["/opt/homebrew/bin/mosh", "/usr/local/bin/mosh", "/usr/bin/mosh"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// The environment handed to the shell / ssh. SwiftTerm's default omits PATH
    /// and SSH_AUTH_SOCK, which breaks Tailscale connections: ssh couldn't find the
    /// ssh-agent (your keys) or the `tailscale` CLI used by a ProxyCommand. We pass
    /// the user's FULL environment (so HOME, USER, SSH_AUTH_SOCK, etc. all carry
    /// through, exactly like Terminal.app), plus a PATH that includes Homebrew and
    /// the Tailscale app's CLI — since a Finder-launched app inherits only a minimal
    /// launchd PATH. Tailscale's IP routing itself is handled OS-wide by the daemon.
    private static func childEnvironment() -> [String] {
        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "LIQUIDPAD_PRO")           // don't leak our own flags
        env["TERM"] = "xterm-256color"
        env["COLORTERM"] = "truecolor"
        if env["LANG"] == nil { env["LANG"] = "en_US.UTF-8" }
        let extra = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin",
                     "/usr/sbin", "/sbin", "/Applications/Tailscale.app/Contents/MacOS"]
        var path = (env["PATH"]?.split(separator: ":").map(String.init)) ?? []
        for p in extra where !path.contains(p) { path.append(p) }
        env["PATH"] = path.joined(separator: ":")
        return env.compactMap { $0.key.hasPrefix("LIQUIDPAD_") ? nil : "\($0.key)=\($0.value)" }
    }

    func applyAppearance() {
        // No opaque slab: a translucent dark "liquid glass" terminal that lets the
        // panel's frosted glass (and the desktop behind it) show through, instead of
        // a flat black box. Light text keeps it readable. A remote TUI that sets its
        // own background (OSC 11) still overrides this via nativeBackgroundColor.
        let mode = TerminalMode.current
        let glass = mode.glass
        // Transparent → 100% clear (NO frosted slab — the user wants dead-clear so the
        // desktop shows straight through the panel glass), light text for readability.
        // Light → solid near-white, dark text. Dark → near-black, light text.
        appearance = NSAppearance(named: mode.lightText ? .darkAqua : .aqua)
        glassBackdrop.isHidden = true                       // never paint a frosted backing
        glassBackdrop.state = .inactive
        let bg: NSColor = glass ? .clear
            : (mode == .light ? TerminalSessionView.solidLightBackground : TerminalSessionView.glassBackground)
        let fg: NSColor = mode.lightText ? NSColor(calibratedWhite: 0.96, alpha: 1)
                                         : NSColor(calibratedWhite: 0.12, alpha: 1)
        layer?.isOpaque = false
        layer?.backgroundColor = bg.cgColor
        term.wantsLayer = true
        term.layer?.isOpaque = false
        term.layer?.backgroundColor = NSColor.clear.cgColor
        // Round the terminal's own layer too: when a full-screen TUI fills the view
        // edge-to-edge (padding 0), SwiftTerm's render escaped the session's rounded
        // clip and squared off the bottom corners — clipping here keeps them rounded.
        term.layer?.cornerRadius = 10
        term.layer?.cornerCurve = .continuous
        term.layer?.masksToBounds = true
        // The visible background comes from the SESSION layer (solid) or the glass
        // backdrop (glass) — uniform and rounded, exactly like the SSH screen. The
        // terminal itself paints NOTHING (clear), so the shell area matches it and
        // never shows a mismatched inner black box. A remote OSC-11 theme overrides
        // nativeBackgroundColor and layout() then tracks it.
        term.nativeBackgroundColor = .clear
        term.nativeForegroundColor = fg
        term.caretColor = fg
        hideScroller()
    }

    /// The default translucent terminal background (dark, ~half opacity) so the
    /// Liquid-Glass panel shows through.
    // Near-black with just a whisper of translucency: reads as a proper black
    // terminal (not the grey that a half-transparent layer became over the light
    // panel glass), while keeping a hint of frosted depth.
    static let glassBackground = NSColor(calibratedWhite: 0.02, alpha: 0.93)
    /// Solid LIGHT mode background — a clean near-white the dark text reads on.
    static let solidLightBackground = NSColor(calibratedWhite: 0.97, alpha: 1)

    /// SwiftTerm shows a legacy (grey) NSScroller; hide it for a clean look — the
    /// terminal still scrolls via trackpad/wheel.
    private func hideScroller() {
        for s in term.subviews.compactMap({ $0 as? NSScroller }) {
            s.isHidden = true
            s.alphaValue = 0
        }
    }

    /// The most common explicit background colour among the bottom visible rows — the
    /// colour a full-screen TUI is painting — or nil if cells use the default background.
    private func detectedBackground() -> NSColor? {
        let t = term.getTerminal()
        let rows = t.rows, cols = t.cols
        guard rows > 0, cols > 0 else { return nil }
        // Key by packed sRGB int, NOT by NSColor: NSColor is a class with pointer-identity
        // hashing, so two equal colours from separate nsColor(...) calls are different keys
        // and the tally never aggregates (max would then return an arbitrary colour).
        var tally: [Int: (count: Int, color: NSColor)] = [:]
        let step = max(1, cols / 10)
        for row in max(0, rows - 3)..<rows {
            var col = 0
            while col < cols {
                if let cd = t.getCharData(col: col, row: row), let c = nsColor(from: cd.attribute.bg),
                   let s = c.usingColorSpace(.sRGB) {
                    let key = (Int(s.redComponent * 255) << 16) | (Int(s.greenComponent * 255) << 8) | Int(s.blueComponent * 255)
                    tally[key] = ((tally[key]?.count ?? 0) + 1, c)
                }
                col += step
            }
        }
        return tally.max(by: { $0.value.count < $1.value.count })?.value.color
    }

    private func nsColor(from c: Attribute.Color) -> NSColor? {
        switch c {
        case .trueColor(let r, let g, let b):
            return NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
        case .ansi256(let code):
            return Self.ansi256(code)
        default:
            return nil   // default / inverted-default → let the session keep glassBackground
        }
    }

    /// The 16 base ANSI colours (hoisted to a static so it isn't rebuilt on every
    /// ansi256() call — detectedBackground() hits this per cell, per layout).
    private static let ansi16Base: [(Int, Int, Int)] = [
        (0,0,0),(205,0,0),(0,205,0),(205,205,0),(0,0,238),(205,0,205),(0,205,205),(229,229,229),
        (127,127,127),(255,0,0),(0,255,0),(255,255,0),(92,92,255),(255,0,255),(0,255,255),(255,255,255)]

    /// Standard xterm 256-colour palette → NSColor.
    private static func ansi256(_ code: UInt8) -> NSColor {
        let i = Int(code)
        func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
            NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
        }
        if i < 16 {
            let (r, g, b) = ansi16Base[i]; return rgb(r, g, b)
        } else if i < 232 {
            let n = i - 16, r = n / 36, g = (n % 36) / 6, b = n % 6
            func v(_ x: Int) -> Int { x == 0 ? 0 : 55 + x * 40 }
            return rgb(v(r), v(g), v(b))
        } else {
            let v = 8 + (i - 232) * 10; return rgb(v, v, v)
        }
    }

    override func layout() {
        super.layout()
        hideScroller()        // keep the scroller hidden across SwiftTerm's updates
        layer?.isOpaque = false
        // Default: our uniform session background. If a remote app set a theme via
        // OSC 11 (nativeBackgroundColor became opaque), match THAT so the whole area
        // takes the TUI's colour.
        let nb = term.nativeBackgroundColor
        let nbAlpha = nb.usingColorSpace(.deviceRGB)?.alphaComponent ?? nb.cgColor.alpha
        if nbAlpha > 0.05 {
            layer?.backgroundColor = nb.cgColor
        } else if TerminalMode.current.glass {
            // Glass: a plain shell stays fully transparent (shows the panel's glass). But if a
            // TUI painted a solid background per-cell (a status bar, an SSH session UI), match
            // it so the sub-cell strip at the bottom isn't a bright glass BAR in light mode
            // (it was only invisible in dark mode because the glass there is already dark).
            layer?.backgroundColor = (detectedBackground() ?? .clear).cgColor
        } else {
            // Solid (dark or light): match a TUI's painted background, else the mode's base.
            let base = TerminalMode.current == .light
                ? TerminalSessionView.solidLightBackground : TerminalSessionView.glassBackground
            layer?.backgroundColor = (detectedBackground() ?? base).cgColor
        }
        // Keep the terminal's corners rounded (SwiftTerm can reset its layer).
        if term.layer?.cornerRadius != 10 {
            term.layer?.cornerRadius = 10
            term.layer?.cornerCurve = .continuous
            term.layer?.masksToBounds = true
        }
    }

    override func viewDidChangeEffectiveAppearance() { applyAppearance() }

    func focus() {
        if let cv = connectView { cv.focusField() }
        else if started { window?.makeFirstResponder(term) }
    }

    func zoomFont(_ direction: CGFloat) {
        let size = max(8, min(28, term.font.pointSize + direction))
        term.font = NSFont(name: term.font.fontName, size: size)
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        TerminalFont.size = size            // remember the zoom for next time
    }

    func resetFont() {
        term.font = NSFont(name: term.font.fontName, size: TerminalFont.defaultSize)
            ?? NSFont.monospacedSystemFont(ofSize: TerminalFont.defaultSize, weight: .regular)
        TerminalFont.size = TerminalFont.defaultSize
    }

    /// Apply the user's saved zoom level to this session's terminal.
    func applySavedFontSize() {
        let size = TerminalFont.size
        term.font = NSFont(name: term.font.fontName, size: size)
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }

    /// What to persist so this tab can be recreated after a relaunch.
    var descriptor: TerminalSessionDesc {
        let cmd = isSSH ? (lastCommand.isEmpty ? nil : lastCommand)
                        : (localCommand?.isEmpty == false ? localCommand : nil)
        return TerminalSessionDesc(isSSH: isSSH, command: cmd, name: title,
                                   lockHash: lock?.hash, lockSalt: lock?.salt, id: id,
                                   startup: (isSSH && !lastStartup.isEmpty) ? lastStartup : nil,
                                   mosh: (isSSH && lastMosh) ? true : nil)
    }

    /// The process has exited (the session is idle at nothing, or showing the reconnect bar).
    private(set) var terminated = false

    /// Re-run this tab's command if its process has died — used when a per-tab shortcut
    /// jumps here and the session is no longer running (so "the command runs" every time).
    func relaunchIfDead() {
        guard terminated || !started else { return }
        if isSSH {
            reconnectInPlace()       // re-run the saved ssh command in place
        } else {
            started = false
            start()                  // re-run the local command (or a fresh shell)
        }
        window?.makeFirstResponder(term)
    }
}

extension TerminalSessionView: LocalProcessTerminalViewDelegate {
    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}
    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    /// The process ended (auth denied, timeout, or a normal logout). Keep the
    /// terminal output visible — so the user can READ why ssh failed — and offer a
    /// slim reconnect bar on top, instead of covering the error with the form.
    func processTerminated(source: TerminalView, exitCode: Int32?) {
        started = false
        terminated = true
        guard isSSH else { return }
        let code = exitCode.map { "exit \($0)" } ?? "disconnected"
        DispatchQueue.main.async { [weak self] in
            self?.showReconnectBar("Session ended (\(code)). The output above shows why.")
        }
    }
}

/// Dimmed backdrop behind the glass rename card: clicking outside the card (or
/// pressing Escape) cancels; clicks on the card pass through to its controls.
final class RenameBackdrop: NSView {
    var onClick: (() -> Void)?
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if subviews.contains(where: { $0.frame.contains(p) }) { return }
        onClick?()
    }
    override func cancelOperation(_ sender: Any?) { onClick?() }
    override var acceptsFirstResponder: Bool { true }
}

/// One terminal tab: click to switch, double-click (or right-click → Rename) to
/// rename, ✕ to close.
final class TermTabPill: NSView {
    var onClick: (() -> Void)?
    var onRename: (() -> Void)?
    var onClose: (() -> Void)?
    var onSetShortcut: (() -> Void)?
    /// The current per-tab shortcut glyphs (e.g. "⌘⌥1"), shown in the right-click menu.
    var shortcutDisplay: String?
    /// Drag-to-reorder: the session's index, and a commit callback fired on drop.
    var index = 0
    var onReorder: (() -> Void)?
    private var dragSnapshot: NSImageView?

    init(title: String, active: Bool) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.backgroundColor = active ? NSColor.white.withAlphaComponent(0.10).cgColor : .clear

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 12, weight: active ? .semibold : .regular)
        label.textColor = active ? .labelColor : .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail

        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .medium)) ?? NSImage(),
                             target: self, action: #selector(closeClicked))
        close.isBordered = false
        close.contentTintColor = .tertiaryLabelColor

        let row = NSStackView(views: [label, close])
        row.orientation = .horizontal; row.spacing = 2
        row.edgeInsets = NSEdgeInsets(top: 2, left: 8, bottom: 2, right: 4)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func closeClicked() { onClose?() }

    /// Click switches; double-click renames; a horizontal drag reorders the tabs
    /// live (siblings shift as you go), committing the new order on drop.
    override func mouseDown(with event: NSEvent) {
        guard let stack = superview as? NSStackView, let win = window, onReorder != nil else {
            if event.clickCount == 2 { onRename?() } else { onClick?() }
            return
        }
        let startX = event.locationInWindow.x
        let frameInWin = convert(bounds, to: nil)
        var dragging = false

        // Standard AppKit modal drag loop (returns on mouseUp). A finite timeout is just a
        // safety net so a lost mouseUp (e.g. a stuck trackpad) can't strand event tracking.
        win.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: 60,
                        mode: .eventTracking) { [weak self] e, stop in
            guard let self, let e else { stop.pointee = true; return }
            if e.type == .leftMouseUp { stop.pointee = true; return }
            let dx = e.locationInWindow.x - startX
            if !dragging && abs(dx) > 4 {
                dragging = true
                self.beginDragSnapshot(in: win, at: frameInWin)
                self.alphaValue = 0
            }
            if dragging {
                self.dragSnapshot?.frame.origin.x = frameInWin.origin.x + dx
                self.liveReorder(in: stack, cursorXInWindow: e.locationInWindow.x)
            }
        }
        alphaValue = 1
        dragSnapshot?.removeFromSuperview(); dragSnapshot = nil
        if dragging { onReorder?() }
        else if event.clickCount == 2 { onRename?() }
        else { onClick?() }
    }

    private func liveReorder(in stack: NSStackView, cursorXInWindow x: CGFloat) {
        let pills = stack.arrangedSubviews.compactMap { $0 as? TermTabPill }
        let others = pills.filter { $0 !== self }
        // Insertion index = how many OTHER tabs sit left of the cursor. Computed
        // against the others only, so removing self never shifts the target.
        let insert = others.reduce(0) { $0 + (($1.convert($1.bounds, to: nil).midX < x) ? 1 : 0) }
        guard let current = pills.firstIndex(of: self), current != insert else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12; ctx.allowsImplicitAnimation = true
            stack.removeArrangedSubview(self)
            stack.insertArrangedSubview(self, at: min(insert, others.count))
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
        iv.layer?.shadowOpacity = 0.3; iv.layer?.shadowRadius = 6; iv.layer?.shadowOffset = .zero
        win.contentView?.addSubview(iv)
        dragSnapshot = iv
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        let r = menu.addItem(withTitle: "Rename…", action: #selector(renameMenu), keyEquivalent: ""); r.target = self
        let sc = menu.addItem(withTitle: shortcutDisplay != nil ? "Shortcut: \(shortcutDisplay!) — change…" : "Set shortcut…",
                              action: #selector(setShortcutMenu), keyEquivalent: ""); sc.target = self
        let c = menu.addItem(withTitle: "Close", action: #selector(closeClicked), keyEquivalent: ""); c.target = self
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
    @objc private func renameMenu() { onRename?() }
    @objc private func setShortcutMenu() { onSetShortcut?() }
}

/// The "+" new-session button: left-click runs its action (open the launcher view),
/// right-click pops the quick-options menu.
final class TermPlusButton: NSButton {
    var onRightClick: (() -> Void)?
    override func rightMouseDown(with event: NSEvent) { onRightClick?() }
}

/// A multi-session terminal board (like Codex): tabs across the top, one active
/// session below. New shell or SSH sessions, light/dark aware, uniform colour.
final class TerminalApp: NSView {
    private var sessions: [TerminalSessionView] = []
    private var active = 0
    private let tabBar = NSStackView()
    private let content = NSView()
    /// Whether this board is an SSH terminal (vs a plain shell). Closing the last
    /// tab reopens the SAME kind, so an SSH terminal never silently turns into a
    /// shell you then can't get back out of.
    private let defaultSSH: Bool
    private let appID: UUID
    private var restoring = false        // suppress per-tab saves while restoring

    init(sshTarget: String?, appID: UUID = UUID()) {
        self.defaultSSH = (sshTarget != nil)
        self.appID = appID
        super.init(frame: .zero)
        wantsLayer = true
        build()
        // A sticky "home" arrangement (set via Set as home) wins on reopen; otherwise fall
        // back to the live "where you were last" auto-save. SSH tabs reconnect, local-command
        // tabs re-run their command. Falls back to one fresh session if there's nothing saved.
        let saved = TerminalSessionStore.loadHome(appID) ?? TerminalSessionStore.load(appID)
        if saved.isEmpty {
            addSession(ssh: defaultSSH)
        } else {
            restoring = true
            for d in saved {
                let lk: (String, String)? = (d.lockHash != nil && d.lockSalt != nil)
                    ? (d.lockHash!, d.lockSalt!) : nil
                if d.isSSH {
                    if let cmd = d.command, !cmd.trimmingCharacters(in: .whitespaces).isEmpty {
                        // Prefer the saved connection's CURRENT name + startup, so a connection you
                        // renamed (Vibe → fvps) follows AND its startup command (e.g. "omg") runs on
                        // reconnect. Fall back to the descriptor's own startup if the connection is gone.
                        let conn = SSHStore.load().first(where: { $0.command == cmd && $0.local != true })
                        let name = conn?.name ?? d.name
                        let startup = conn?.startup ?? d.startup
                        let mosh = conn?.mosh ?? d.mosh
                        addSession(ssh: true, connect: cmd, name: name, startup: startup, mosh: mosh, lock: lk, id: d.id)
                    } else {
                        // An unconnected SSH tab — bring back the SSH launcher, not a plain shell.
                        addSession(ssh: true, name: d.name, lock: lk, id: d.id)
                        sessions.last?.title = d.name
                    }
                } else {
                    // A non-SSH tab — re-run its saved command (tmux attach, omg, etc.) so the
                    // arrangement comes back exactly; a plain shell tab just keeps its name.
                    addSession(ssh: false, name: d.name, runCommand: d.command, lock: lk, id: d.id)
                    sessions.last?.title = d.name
                }
            }
            restoring = false
            active = 0; showActive(); rebuildTabs()
            persist()
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Explicitly snapshot the current tabs as the home arrangement (right-click → Set as home).
    /// The number of open tabs is returned so the caller can confirm in a HUD.
    /// Snapshot the current tabs as the STICKY home arrangement — restored on every reopen,
    /// independent of the live auto-save (so later tab changes can't erase it).
    @discardableResult func saveArrangement() -> Int {
        persist()   // also refresh the live state
        TerminalSessionStore.saveHome(sessions.map { $0.descriptor }, for: appID)
        return sessions.count
    }
    var hasHomeArrangement: Bool { TerminalSessionStore.hasHome(appID) }
    func clearHomeArrangement() { TerminalSessionStore.clearHome(appID) }

    private func persist() {
        guard !restoring else { return }
        TerminalSessionStore.save(sessions.map { $0.descriptor }, for: appID)
    }

    private let transparencyButton = NSButton()

    private func build() {
        tabBar.orientation = .horizontal
        tabBar.alignment = .centerY
        tabBar.spacing = 6
        tabBar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tabBar)

        // Far-right toggle: fully transparent terminal background on/off.
        transparencyButton.isBordered = false
        transparencyButton.bezelStyle = .regularSquare
        transparencyButton.target = self
        transparencyButton.action = #selector(toggleTransparency)
        transparencyButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(transparencyButton)
        updateTransparencyButton()

        content.wantsLayer = true
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)

        NSLayoutConstraint.activate([
            // Small top inset so the tabs aren't glued to the panel edge.
            tabBar.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            tabBar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            tabBar.trailingAnchor.constraint(lessThanOrEqualTo: transparencyButton.leadingAnchor, constant: -8),
            tabBar.heightAnchor.constraint(equalToConstant: 28),
            transparencyButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            transparencyButton.centerYAnchor.constraint(equalTo: tabBar.centerYAnchor),
            transparencyButton.widthAnchor.constraint(equalToConstant: 22),
            transparencyButton.heightAnchor.constraint(equalToConstant: 22),
            // Near edge-to-edge: the old 10pt inset left the panel glass showing as a
            // rounded "frame" around the terminal. Tight insets = no frame + more room.
            content.topAnchor.constraint(equalTo: tabBar.bottomAnchor, constant: 4),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 0),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: 0),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: 0),
        ])
    }

    @objc private func toggleTransparency() {
        TerminalMode.current = TerminalMode.current.next   // Dark → Light → Transparent → …
        sessions.forEach { $0.applyAppearance() }          // re-paint every tab
        updateTransparencyButton()
    }

    private func updateTransparencyButton() {
        let mode = TerminalMode.current
        let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        transparencyButton.image = NSImage(systemSymbolName: mode.symbol, accessibilityDescription: mode.label)?
            .withSymbolConfiguration(cfg)
        transparencyButton.contentTintColor = mode == .transparent ? .brand : .secondaryLabelColor
        transparencyButton.toolTip = "Terminal: \(mode.label) — click to cycle (Dark → Light → Transparent)"
    }

    private func addSession(ssh: Bool, connect command: String? = nil, name: String? = nil,
                            startup: String? = nil, mosh: Bool? = nil, runCommand: String? = nil,
                            lock: (String, String)? = nil, id: UUID? = nil) {
        let s = TerminalSessionView(isSSH: ssh, id: id ?? UUID())
        if let lock { s.lock = (hash: lock.0, salt: lock.1) }   // gate this tab before it launches
        // Configure a non-SSH tab BEFORE booting it, so start() actually runs the command
        // (and honours the lock) instead of racing into a bare shell.
        if !ssh {
            if let rc = runCommand, !rc.trimmingCharacters(in: .whitespaces).isEmpty {
                s.localCommand = rc
                if let name { s.title = name }
            }
            s.boot()
        }
        s.onTitleChange = { [weak self] in self?.rebuildTabs(); self?.persist() }
        sessions.append(s)
        active = sessions.count - 1
        showActive()
        rebuildTabs()
        if let command {
            s.connectExternally(SSHConnection(name: name ?? SSHStore.defaultName(for: command),
                                              command: command, startup: startup, mosh: mosh))
        }
        persist()
    }

    private func renameSession(_ i: Int) {
        guard sessions.indices.contains(i) else { return }
        let old = sessions[i].title
        glassRename(title: "Rename terminal", current: old) { [weak self] n in
            guard let self, self.sessions.indices.contains(i) else { return }
            self.sessions[i].title = n; self.rebuildTabs(); self.persist()
            // Carry any per-tab shortcut over to the new name so it keeps working.
            if TermTabShortcutStore.get(appID: self.appID, name: old) != nil {
                TermTabShortcutStore.rename(appID: self.appID, from: old, to: n)
                NotificationCenter.default.post(name: .lpTermTabShortcutsChanged, object: nil)
            }
        }
    }

    // MARK: - Per-tab keyboard shortcut

    /// Select the tab with this name and, if its process has died, re-run its command —
    /// invoked by the per-tab global shortcut so "the command runs" every time you jump.
    func focusTab(named name: String) {
        guard let i = sessions.firstIndex(where: { $0.title == name }) else { return }
        selectTab(i)
        sessions[i].relaunchIfDead()
    }

    /// Record (or remove) a global shortcut that jumps straight to this tab — presented as a
    /// glass card matching the app, over the terminal board.
    private func setTabShortcut(_ i: Int) {
        guard sessions.indices.contains(i) else { return }
        let name = sessions[i].title
        let existing = TermTabShortcutStore.get(appID: appID, name: name)
        let card = GlassShortcutCard(
            title: "Jump shortcut for tab “\(name)”",
            subtitle: "Press a combo with ⌘/⌥/⌃ to jump to this tab from anywhere — it re-runs the tab's command if the session has stopped.",
            icon: NSImage(systemSymbolName: "terminal", accessibilityDescription: nil),
            current: existing?.shortcut,
            onDone: { [weak self] sc in
                guard let self else { return }
                self.shortcutCard?.removeFromSuperview(); self.shortcutCard = nil
                if let sc, sc.modifiers != 0 {
                    TermTabShortcutStore.set(TermTabShortcut(appID: self.appID, name: name, shortcut: sc))
                    self.persist()
                    NotificationCenter.default.post(name: .lpTermTabShortcutsChanged, object: nil)
                    self.rebuildTabs()
                }
            },
            onRemove: existing == nil ? nil : { [weak self] in
                guard let self else { return }
                self.shortcutCard?.removeFromSuperview(); self.shortcutCard = nil
                TermTabShortcutStore.remove(appID: self.appID, name: name)
                NotificationCenter.default.post(name: .lpTermTabShortcutsChanged, object: nil)
                self.rebuildTabs()
            },
            onCancel: { [weak self] in self?.shortcutCard?.removeFromSuperview(); self?.shortcutCard = nil })
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        shortcutCard = card
    }
    private var shortcutCard: NSView?

    // MARK: - Glass rename prompt (matches the app, vs a system NSAlert)

    private var renameOverlay: NSView?
    private var renameField: LiquidTextField?
    private var renameCommit: ((String) -> Void)?

    private func glassRename(title: String, current: String, onSave: @escaping (String) -> Void) {
        renameOverlay?.removeFromSuperview()
        renameCommit = onSave

        let backdrop = RenameBackdrop()
        backdrop.onClick = { [weak self] in self?.dismissRename() }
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
        backdrop.addSubview(card)

        let heading = NSTextField(labelWithString: title)
        heading.font = .systemFont(ofSize: 15, weight: .semibold)

        let tf = LiquidTextField(placeholder: "Name")
        tf.stringValue = current
        tf.field.target = self; tf.field.action = #selector(renameSave)
        tf.onCancel = { [weak self] in self?.dismissRename() }   // Esc closes the modal
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.heightAnchor.constraint(equalToConstant: 36).isActive = true
        renameField = tf

        let cancel = GlassCapsuleButton(title: "Cancel", accent: false)
        cancel.target = self; cancel.action = #selector(renameCancel)
        cancel.heightAnchor.constraint(equalToConstant: 34).isActive = true
        let save = GlassCapsuleButton(title: "Save", accent: true)
        save.target = self; save.action = #selector(renameSave)
        save.heightAnchor.constraint(equalToConstant: 34).isActive = true
        let buttons = NSStackView(views: [cancel, save])
        buttons.orientation = .horizontal; buttons.distribution = .fillEqually; buttons.spacing = 10
        buttons.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [heading, tf, buttons])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 14
        stack.setCustomSpacing(18, after: tf)
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            backdrop.topAnchor.constraint(equalTo: topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: bottomAnchor),
            backdrop.leadingAnchor.constraint(equalTo: leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 320),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            tf.widthAnchor.constraint(equalTo: stack.widthAnchor),
            buttons.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
        renameOverlay = backdrop
        DispatchQueue.main.async { [weak self] in
            self?.window?.makeFirstResponder(tf.field)
            tf.field.currentEditor()?.selectAll(nil)
        }
    }

    @objc private func renameSave() {
        let n = (renameField?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
        let commit = renameCommit
        dismissRename()
        if !n.isEmpty { commit?(n) }
    }
    @objc private func renameCancel() { dismissRename() }
    private func dismissRename() {
        renameOverlay?.removeFromSuperview(); renameOverlay = nil
        renameField = nil; renameCommit = nil
    }

    private func showActive() {
        content.subviews.forEach { $0.removeFromSuperview() }
        guard sessions.indices.contains(active) else { return }
        let v = sessions[active]
        v.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(v)
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: content.topAnchor),
            v.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            v.trailingAnchor.constraint(equalTo: content.trailingAnchor),
        ])
        DispatchQueue.main.async { v.focus() }
    }

    private func closeSession(_ i: Int) {
        guard sessions.indices.contains(i) else { return }
        // Drop any per-tab shortcut bound to this tab so its hotkey is released.
        if TermTabShortcutStore.get(appID: appID, name: sessions[i].title) != nil {
            TermTabShortcutStore.remove(appID: appID, name: sessions[i].title)
            NotificationCenter.default.post(name: .lpTermTabShortcutsChanged, object: nil)
        }
        sessions[i].removeFromSuperview()
        sessions.remove(at: i)
        if sessions.isEmpty { addSession(ssh: defaultSSH); return }
        if active >= sessions.count { active = sessions.count - 1 }
        showActive()
        rebuildTabs()
        persist()
    }

    private func rebuildTabs() {
        tabBar.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (i, session) in sessions.enumerated() {
            let pill = TermTabPill(title: session.title, active: i == active)
            pill.index = i
            pill.shortcutDisplay = TermTabShortcutStore.get(appID: appID, name: session.title)?.shortcut.display
            pill.onClick = { [weak self] in self?.selectTab(i) }
            pill.onRename = { [weak self] in self?.renameSession(i) }
            pill.onClose = { [weak self] in self?.closeSession(i) }
            pill.onSetShortcut = { [weak self] in self?.setTabShortcut(i) }
            pill.onReorder = { [weak self] in self?.commitTabReorder() }
            tabBar.addArrangedSubview(pill)
        }
        let add = TermPlusButton(image: NSImage(systemSymbolName: "plus", accessibilityDescription: "New session") ?? NSImage(),
                                 target: self, action: #selector(newTapped(_:)))
        add.isBordered = false
        add.contentTintColor = .secondaryLabelColor
        add.toolTip = "New session (right-click for quick options)"
        add.onRightClick = { [weak self, weak add] in if let add { self?.newMenu(add) } }
        tabBar.addArrangedSubview(add)
    }

    /// After a drag, re-derive the session order from the tab pills' new positions.
    private func commitTabReorder() {
        let order = tabBar.arrangedSubviews.compactMap { ($0 as? TermTabPill)?.index }
        guard order.count == sessions.count, Set(order) == Set(sessions.indices) else { rebuildTabs(); return }
        let activeSession = sessions.indices.contains(active) ? sessions[active] : nil
        sessions = order.map { sessions[$0] }
        if let a = activeSession, let ni = sessions.firstIndex(of: a) { active = ni }
        rebuildTabs()
        persist()
    }

    private func selectTab(_ i: Int) {
        guard sessions.indices.contains(i) else { return }
        active = i
        showActive()
        rebuildTabs()
    }

    /// Left-click on "+" opens the full launcher view (SSH ↔ Local terminal + saved
    /// connections) in a new tab — what the user expects to see. The old quick menu
    /// stays available via right-click for power users.
    @objc private func newTapped(_ sender: NSButton) {
        addSession(ssh: true)
    }

    @objc private func newMenu(_ sender: NSButton) {
        let menu = NSMenu()
        menu.addItem(withTitle: "New terminal", action: #selector(newTerminal), keyEquivalent: "")
        menu.addItem(withTitle: "New command…", action: #selector(newCommand), keyEquivalent: "")
        menu.addItem(withTitle: "New SSH / launcher", action: #selector(newSSH), keyEquivalent: "")

        // Saved connections: click the name to launch; submenu to rename / delete.
        // Both SSH servers and local terminal shortcuts show here.
        let saved = SSHStore.load()
        if !saved.isEmpty {
            menu.addItem(.separator())
            let header = menu.addItem(withTitle: "SAVED CONNECTIONS", action: nil, keyEquivalent: "")
            header.isEnabled = false
            for conn in saved {
                let isLocal = conn.local == true
                let it = menu.addItem(withTitle: conn.name, action: #selector(savedConnect(_:)), keyEquivalent: "")
                it.image = NSImage(systemSymbolName: isLocal ? "terminal" : "server.rack", accessibilityDescription: nil)
                it.toolTip = isLocal ? conn.command : "ssh " + conn.command
                it.representedObject = conn

                let sub = NSMenu()
                func add(_ title: String, _ symbol: String, _ action: Selector) {
                    let m = sub.addItem(withTitle: title, action: action, keyEquivalent: "")
                    m.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                    m.representedObject = conn
                    m.target = self
                }
                add(isLocal ? "Run" : "Connect", "arrow.right.circle", #selector(savedConnect(_:)))
                add("Rename…", "pencil", #selector(savedRename(_:)))
                add("Delete", "trash", #selector(savedDelete(_:)))
                it.submenu = sub
            }
        }
        menu.items.forEach { if $0.action != nil { $0.target = self } }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }

    @objc private func newTerminal() { addSession(ssh: false) }
    @objc private func newSSH() { addSession(ssh: true) }
    @objc private func newCommand() {
        // A tab that runs a local command on open (e.g. "tmux attach"), saved in the
        // arrangement so it comes back on reopen. Drops to a shell after the command exits.
        glassRename(title: "Run a command (e.g. tmux attach)", current: "") { [weak self] cmd in
            let c = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let self, !c.isEmpty else { return }
            self.addSession(ssh: false, name: SSHStore.defaultName(for: c), runCommand: c)
        }
    }

    private func conn(from sender: NSMenuItem) -> SSHConnection? { sender.representedObject as? SSHConnection }
    @objc private func savedConnect(_ sender: NSMenuItem) {
        guard let c = conn(from: sender) else { return }
        let lk: (String, String)? = (c.lockHash != nil && c.lockSalt != nil) ? (c.lockHash!, c.lockSalt!) : nil
        if c.local == true {
            addSession(ssh: false, name: c.name, runCommand: SSHStore.localRun(c), lock: lk)
        } else {
            addSession(ssh: true, connect: c.command, name: c.name, startup: c.startup, mosh: c.mosh, lock: lk)
        }
    }

    @objc private func savedRename(_ sender: NSMenuItem) {
        guard let c = conn(from: sender) else { return }
        glassRename(title: "Rename server", current: c.name) { n in SSHStore.rename(c.id, to: n) }
    }
    @objc private func savedDelete(_ sender: NSMenuItem) {
        guard let c = conn(from: sender) else { return }
        SSHStore.remove(c.id)
    }

    func zoomFont(_ direction: CGFloat) {
        guard sessions.indices.contains(active) else { return }
        sessions[active].zoomFont(direction)
    }
    func resetFont() {
        guard sessions.indices.contains(active) else { return }
        sessions[active].resetFont()
    }
}

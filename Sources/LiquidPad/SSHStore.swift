import Foundation
import CryptoKit

/// A LiquidPad-only soft lock for a saved connection: an extra password asked
/// before the terminal/SSH session opens. We never store the password — only a
/// random salt and the SHA-256 of (salt + password), so the on-disk record can't
/// reveal it. It's a convenience gate ("au cas où"), not the SSH/remote password.
enum LPLock {
    static func makeSalt() -> String {
        SymmetricKey(size: .bits128).withUnsafeBytes { Data(Array($0)).base64EncodedString() }
    }
    static func hash(_ password: String, salt: String) -> String {
        SHA256.hash(data: Data((salt + password).utf8)).map { String(format: "%02x", $0) }.joined()
    }
    static func verify(_ password: String, hash: String, salt: String) -> Bool {
        LPLock.hash(password, salt: salt) == hash
    }
}

/// A saved SSH connection. `command` is whatever you'd type after `ssh`,
/// e.g. "-p 42820 lab@station.example.com" or "-i ~/.ssh/key user@10.0.0.5".
struct SSHConnection: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var command: String
    /// Commands run on the remote right after connecting (the "startup snippet").
    var startup: String? = nil
    /// Connect via `mosh` instead of `ssh` (roaming, low-latency).
    var mosh: Bool? = nil
    /// Optional folder this server lives in (Clients, Personal, Prod, Gaming…). nil = ungrouped.
    var group: String? = nil
    /// A LOCAL terminal shortcut instead of an SSH server: `command` is a shell
    /// command to run locally (e.g. "tmux attach", "cd ~/proj && nvim"), not ssh
    /// args. nil/false = a normal SSH connection. Lets the SSH screen double as a
    /// quick-launcher for local terminals (merged), while a plain Terminal stays available.
    /// For a local shortcut, `startup` runs first (setup), then `command` (see SSHStore.localRun).
    var local: Bool? = nil
    /// Optional LiquidPad lock — salted SHA-256 of the password (never the password itself).
    /// When set, the password is asked before this connection opens. See LPLock.
    var lockHash: String? = nil
    var lockSalt: String? = nil
}

/// Discovers SSH keys on this Mac for the connect-screen picker: private key files in
/// ~/.ssh (those with a matching .pub) and keys loaded in the ssh-agent (which includes
/// Touch-ID / Secure-Enclave keys via agents like Secretive, and FIDO security keys).
enum SSHKeys {
    struct KeyFile { let name: String; let path: String; let touchID: Bool }

    /// Private key FILES in ~/.ssh — identified by a matching `<name>.pub`. Selecting one
    /// connects with `-i <path>`. Flags sk-/Touch-ID keys for a clearer label.
    static func files() -> [KeyFile] {
        let dir = (NSHomeDirectory() as NSString).appendingPathComponent(".ssh")
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return [] }
        let pubs = Set(names.filter { $0.hasSuffix(".pub") })
        return names.sorted().compactMap { f -> KeyFile? in
            guard !f.hasSuffix(".pub"), pubs.contains(f + ".pub") else { return nil }
            let pub = (try? String(contentsOfFile: (dir as NSString).appendingPathComponent(f + ".pub"),
                                   encoding: .utf8)) ?? ""
            let touch = pub.contains("sk-") || f.contains("_sk")
            return KeyFile(name: f, path: (dir as NSString).appendingPathComponent(f), touchID: touch)
        }
    }

    /// Comments of public keys currently loaded in the ssh-agent (best effort). These keys
    /// are used automatically — Touch-ID / Secretive / FIDO keys show up here.
    static func agentKeyLabels() -> [String] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ssh-add")
        p.arguments = ["-L"]
        let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
        do { try p.run() } catch { return [] }
        p.waitUntilExit()
        let text = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 2).map(String.init)
            guard parts.count >= 1 else { return nil }
            return parts.count >= 3 ? parts[2] : "key"
        }
    }
}

enum SSHStore {
    private static let key = "liquidpad.ssh.connections.v1"

    static func load() -> [SSHConnection] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([SSHConnection].self, from: data) else { return [] }
        return list
    }

    static func save(_ list: [SSHConnection]) {
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }

    /// Remember a connection (deduped by command). If it already exists, updates its
    /// startup snippet / mosh flag when those are supplied. Returns the saved list.
    @discardableResult
    static func remember(command: String, name: String, startup: String? = nil, mosh: Bool? = nil,
                         local: Bool = false) -> [SSHConnection] {
        var list = load()
        // Dedup a local shortcut against locals and an SSH server against SSH servers — the
        // same string can legitimately be both a host alias and a local command.
        if let i = list.firstIndex(where: { $0.command == command && ($0.local == true) == local }) {
            if startup != nil { list[i].startup = (startup?.isEmpty == false) ? startup : nil }
            if mosh != nil { list[i].mosh = (mosh == true) ? true : nil }
        } else {
            list.insert(SSHConnection(name: name, command: command,
                                      startup: (startup?.isEmpty == false) ? startup : nil,
                                      mosh: (mosh == true) ? true : nil,
                                      local: local ? true : nil), at: 0)
        }
        save(list)
        return list
    }

    static func rename(_ id: UUID, to name: String) {
        var list = load()
        if let i = list.firstIndex(where: { $0.id == id }) { list[i].name = name; save(list) }
    }

    /// Update every editable field of a saved server.
    static func update(_ id: UUID, name: String, command: String, startup: String?, mosh: Bool) {
        var list = load()
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        list[i].name = name
        list[i].command = command
        list[i].startup = (startup?.isEmpty == false) ? startup : nil
        list[i].mosh = mosh ? true : nil
        save(list)
    }

    static func remove(_ id: UUID) {
        save(load().filter { $0.id != id })
    }

    /// Set (or, on an empty password, clear) the LiquidPad lock for a connection.
    static func setLock(_ id: UUID, password: String?) {
        var list = load()
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        let p = (password ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if p.isEmpty {
            list[i].lockHash = nil; list[i].lockSalt = nil
        } else {
            let salt = LPLock.makeSalt()
            list[i].lockSalt = salt
            list[i].lockHash = LPLock.hash(p, salt: salt)
        }
        save(list)
    }

    /// The effective command a LOCAL shortcut runs: its startup setup first, then the
    /// main command (either may be empty — both empty = a plain shell).
    static func localRun(_ conn: SSHConnection) -> String {
        var parts: [String] = []
        if let s = conn.startup?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty { parts.append(s) }
        let c = conn.command.trimmingCharacters(in: .whitespacesAndNewlines)
        if !c.isEmpty { parts.append(c) }
        return parts.joined(separator: "\n")
    }

    /// Assign a server to a group/folder (nil or "" = ungrouped).
    static func setGroup(_ id: UUID, _ group: String?) {
        var list = load()
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        let g = group?.trimmingCharacters(in: .whitespaces)
        list[i].group = (g?.isEmpty == false) ? g : nil
        save(list)
    }

    /// Rename a folder: move every server in `old` to `new` (keeps order). No-op on empty `new`.
    static func renameGroup(_ old: String, to new: String) {
        let n = new.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, n != old else { return }
        var list = load()
        for i in list.indices where list[i].group == old { list[i].group = n }
        save(list)
    }

    /// Distinct, non-empty group names in first-seen order.
    static func groups() -> [String] {
        var seen = Set<String>(), out: [String] = []
        for c in load() { if let g = c.group, !g.isEmpty, !seen.contains(g) { seen.insert(g); out.append(g) } }
        return out
    }

    /// Split an ssh command into argv, dropping a leading "ssh" and expanding ~.
    static func args(from command: String) -> [String] {
        var s = command.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("ssh ") { s = String(s.dropFirst(4)) }
        return s.split(whereSeparator: { $0 == " " || $0 == "\t" }).map { part in
            let a = String(part)
            return a.hasPrefix("~") ? NSHomeDirectory() + a.dropFirst() : a
        }
    }

    /// A readable default name from a command (the user@host part, or the host).
    static func defaultName(for command: String) -> String {
        let parts = args(from: command)
        if let target = parts.first(where: { $0.contains("@") }) { return target }
        return parts.last ?? "SSH"
    }

    /// A readable default name for a LOCAL command shortcut — the command itself,
    /// whitespace-collapsed and trimmed to a tab-friendly length.
    static func localName(for command: String) -> String {
        let s = command.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).joined(separator: " ")
        return s.count > 28 ? String(s.prefix(27)) + "…" : (s.isEmpty ? "Terminal" : s)
    }
}

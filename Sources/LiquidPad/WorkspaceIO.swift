import AppKit

/// Workspace import / export (Pro).
///
/// A `WorkspaceSnapshot` is a versioned, self-contained JSON document holding the
/// user's whole setup: every `WebApp` (standalone apps, native tools, boards) plus
/// the relevant `"liquidpad.*"` UserDefaults (panel size, zoom, glass, icon size,
/// behavior toggles, focus timer, paused / muted sets, current selection).
///
/// It deliberately does NOT carry the `pro` flag, the install date, the global
/// shortcut, or per-tool state (`tasks.<uuid>` / `habits.<uuid>` / SSH hosts) so an
/// imported file can never silently grant Pro or clobber machine-specific bindings.
struct WorkspaceSnapshot: Codable {
    /// Bump if the on-disk shape changes incompatibly. v2 added `workspaces`.
    static let currentVersion = 2

    var version: Int
    var exportedAt: Date
    /// Back-compat: the first workspace's apps (so v1 readers still work).
    var apps: [WebApp]
    /// v2: every top-level workspace. Nil in v1 files → treated as one workspace.
    var workspaces: [Workspace]?
    /// Whitelisted preferences, keyed by their full `"liquidpad.*"` key.
    var settings: [String: SettingValue]
    /// Persisted as plain strings; decoded back into `Set<UUID>`.
    var paused: [String]
    var muted: [String]
    var current: String?

    /// A tiny JSON-friendly union for the preference values we round-trip.
    enum SettingValue: Codable, Equatable {
        case bool(Bool)
        case int(Int)
        case double(Double)
        case string(String)
        case doubles([Double])

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let v = try? c.decode(Bool.self)      { self = .bool(v); return }
            if let v = try? c.decode(Int.self)       { self = .int(v); return }
            if let v = try? c.decode(Double.self)    { self = .double(v); return }
            if let v = try? c.decode([Double].self)  { self = .doubles(v); return }
            if let v = try? c.decode(String.self)    { self = .string(v); return }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unsupported setting value")
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            switch self {
            case .bool(let v):    try c.encode(v)
            case .int(let v):     try c.encode(v)
            case .double(let v):  try c.encode(v)
            case .string(let v):  try c.encode(v)
            case .doubles(let v): try c.encode(v)
            }
        }
    }
}

/// Pure (UI-free) encode / decode + UserDefaults capture / apply.
enum WorkspaceIO {
    /// Preference keys carried by an export. Order is irrelevant; presence is.
    /// NOTE: keep this in sync with the keys reset in `SettingsOverlay.resetDefaults()`.
    static let boolKeys   = ["liquidpad.autohide", "liquidpad.stats",
                             "liquidpad.openLinksInBrowser", "liquidpad.hideAppHeaders"]
    static let intKeys    = ["liquidpad.weekstart", "liquidpad.focus.work", "liquidpad.focus.break"]
    static let doubleKeys = ["liquidpad.zoom", "liquidpad.glass"]
    static let stringKeys = ["liquidpad.iconsize"]
    static let doublesKeys = ["liquidpad.size"]   // [w, h]

    static let fileExtension = "liquidpad"

    // MARK: - Build a snapshot from current state

    static func currentSnapshot() -> WorkspaceSnapshot {
        let d = UserDefaults.standard
        var settings: [String: WorkspaceSnapshot.SettingValue] = [:]

        for k in boolKeys   where d.object(forKey: k) != nil { settings[k] = .bool(d.bool(forKey: k)) }
        for k in intKeys    where d.object(forKey: k) != nil { settings[k] = .int(d.integer(forKey: k)) }
        for k in doubleKeys where d.object(forKey: k) != nil { settings[k] = .double(d.double(forKey: k)) }
        for k in stringKeys { if let s = d.string(forKey: k) { settings[k] = .string(s) } }
        for k in doublesKeys { if let a = d.array(forKey: k) as? [Double] { settings[k] = .doubles(a) } }

        let paused = (d.array(forKey: "liquidpad.paused.v1") as? [String]) ?? []
        let muted  = (d.array(forKey: "liquidpad.muted.v1") as? [String]) ?? []
        let current = d.string(forKey: "liquidpad.current")

        let ws = WorkspacesStore.load()
        return WorkspaceSnapshot(
            version: WorkspaceSnapshot.currentVersion,
            exportedAt: Date(),
            apps: ws.first?.apps ?? AppStore.load(),
            workspaces: ws,
            settings: settings,
            paused: paused,
            muted: muted,
            current: current)
    }

    static func encode(_ snap: WorkspaceSnapshot) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return try enc.encode(snap)
    }

    static func decode(_ data: Data) throws -> WorkspaceSnapshot {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let snap = try dec.decode(WorkspaceSnapshot.self, from: data)
        guard snap.version <= WorkspaceSnapshot.currentVersion else {
            throw NSError(domain: "WorkspaceIO", code: 2, userInfo: [
                NSLocalizedDescriptionKey:
                    "This setup was exported by a newer version of LiquidPad. Please update."])
        }
        return snap
    }

    // MARK: - Apply the whitelisted preferences from a snapshot

    /// Writes only the whitelisted `"liquidpad.*"` preference keys. Apps / paused /
    /// muted / current are handled by the controller so it can rebuild live views.
    static func applySettings(_ snap: WorkspaceSnapshot) {
        let d = UserDefaults.standard
        for (key, value) in snap.settings {
            // Defend against a hand-edited file injecting arbitrary keys.
            guard boolKeys.contains(key) || intKeys.contains(key) || doubleKeys.contains(key)
                    || stringKeys.contains(key) || doublesKeys.contains(key) else { continue }
            switch value {
            case .bool(let v):    d.set(v, forKey: key)
            case .int(let v):     d.set(v, forKey: key)
            case .double(let v):  d.set(v, forKey: key)
            case .string(let v):  d.set(v, forKey: key)
            case .doubles(let v): d.set(v, forKey: key)
            }
        }
    }

    // MARK: - Merge helper

    /// Dedup a list of apps against `used` — the set of ids ALREADY taken, carried
    /// forward across a whole multi-workspace import. Any colliding id gets a fresh UUID
    /// and board memberIDs are rewritten through the same table. Mutates `apps` + `used`
    /// and returns the remap so paused/muted/current references can follow.
    @discardableResult
    static func dedup(_ apps: inout [WebApp], against used: inout Set<UUID>) -> [UUID: UUID] {
        var remap: [UUID: UUID] = [:]
        for i in apps.indices {
            if used.contains(apps[i].id) {
                let fresh = UUID()
                remap[apps[i].id] = fresh
                apps[i].id = fresh
            }
            used.insert(apps[i].id)
        }
        for i in apps.indices where apps[i].isBoard {
            apps[i].members = apps[i].memberIDs.map { remap[$0] ?? $0 }
        }
        return remap
    }

    /// Merge imported apps into existing apps without colliding UUIDs. Thin wrapper over
    /// `dedup` so the collision/remap logic lives in exactly one place.
    static func merge(existing: [WebApp], importing: [WebApp]) -> (apps: [WebApp], remap: [UUID: UUID]) {
        var used = Set(existing.map(\.id))
        var incoming = importing
        let remap = dedup(&incoming, against: &used)
        return (existing + incoming, remap)
    }
}

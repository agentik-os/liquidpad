import Foundation

/// A single pinned web app shown in the slide-over rail.
struct WebApp: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var url: String
    /// nil/false = shared session (Google logins reused across apps);
    /// true = its own isolated login (e.g. a second account).
    var isolated: Bool?
    /// Optional explicit icon URL, used before the automatic favicon lookup.
    var icon: String?
    /// nil = web app. Otherwise a built-in native tool: "terminal", "ssh",
    /// "pomodoro", "habits".
    var kind: String?
    /// Optional custom home page (the page the home button returns to).
    var home: String?
    /// For a board (kind == "board"): the member app ids shown as columns.
    var members: [UUID]?
    /// Optional affiliate / referral URL. When present, this is the link to
    /// open instead of `url` for referral-aware launches (e.g. signing up via
    /// our partner link). Defaults to nil; `launchURL` falls back to `requestURL`.
    var affiliateURL: String?
    /// When set, this app shares ANOTHER app's session store (a "same session"
    /// duplicate): both stay logged into the same account, side by side. nil = the
    /// app uses its own store (its id), or the shared/default store when not isolated.
    var sessionSource: UUID?
    /// Optional global keyboard shortcut that jumps straight to this app (e.g. a
    /// terminal) from anywhere — switches to its workspace, reveals the panel, selects it.
    var shortcut: Shortcut?

    init(id: UUID = UUID(), name: String, url: String,
         isolated: Bool? = nil, icon: String? = nil, kind: String? = nil,
         home: String? = nil, members: [UUID]? = nil, affiliateURL: String? = nil,
         sessionSource: UUID? = nil, shortcut: Shortcut? = nil) {
        self.id = id
        self.name = name
        self.url = url
        self.isolated = isolated
        self.icon = icon
        self.kind = kind
        self.home = home
        self.members = members
        self.affiliateURL = affiliateURL
        self.sessionSource = sessionSource
        self.shortcut = shortcut
    }

    /// The identifier of the data store this app should use when isolated — its own
    /// id, or the source app's id when it's a same-session duplicate.
    var sessionStoreID: UUID { sessionSource ?? id }

    /// The page the home button goes to.
    var homeURL: URL? {
        if let h = home, let u = WebApp(name: "", url: h).requestURL { return u }
        return requestURL
    }

    /// A board never behaves like a native tool.
    var nativeKind: NativeKind? { isBoard ? nil : kind.flatMap(NativeKind.init(rawValue:)) }
    var isBoard: Bool { kind == "board" }
    var memberIDs: [UUID] { members ?? [] }

    static func board(name: String, members: [UUID]) -> WebApp {
        WebApp(name: name, url: "", kind: "board", members: members)
    }

    var usesIsolatedSession: Bool { isolated ?? false }

    var host: String {
        URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? name.lowercased()
    }

    var requestURL: URL? {
        var s = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "https://" + s }
        return URL(string: s)
    }

    /// The URL to use when explicitly launching via a referral/affiliate link.
    /// Falls back to `requestURL` when no affiliate link is set.
    var launchURL: URL? {
        if let a = affiliateURL?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty,
           let u = WebApp(name: "", url: a).requestURL {
            return u
        }
        return requestURL
    }
}

/// Persistence for the user's app list (UserDefaults-backed JSON).
enum AppStore {
    private static let key = "liquidpad.apps.v2"

    static let defaults: [WebApp] = [
        WebApp(name: "ChatGPT",    url: "https://chatgpt.com"),
        WebApp(name: "Claude",     url: "https://claude.ai"),
        WebApp(name: "Gemini",     url: "https://gemini.google.com"),
        WebApp(name: "Perplexity", url: "https://www.perplexity.ai"),
    ]

    static func load() -> [WebApp] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let apps = try? JSONDecoder().decode([WebApp].self, from: data),
              !apps.isEmpty
        else { return defaults }

        // Heal any duplicate IDs from older builds so each instance is distinct.
        var seen = Set<UUID>()
        var changed = false
        var unique = apps.map { app -> WebApp in
            if seen.contains(app.id) {
                changed = true
                return WebApp(name: app.name, url: app.url, isolated: app.isolated,
                              icon: app.icon, kind: app.kind, home: app.home, members: app.members,
                              sessionSource: app.sessionSource, shortcut: app.shortcut)
            }
            seen.insert(app.id)
            return app
        }

        // The Task Manager tool was removed; drop any leftover instances.
        if unique.contains(where: { $0.kind == "tasks" }) {
            unique.removeAll { $0.kind == "tasks" }
            changed = true
        }

        // Board integrity: drop dead member ids; dissolve boards with < 2 members.
        let validIDs = Set(unique.map(\.id))
        unique = unique.compactMap { app -> WebApp? in
            guard app.isBoard else { return app }
            let live = app.memberIDs.filter { validIDs.contains($0) }
            if live.count < 2 { changed = true; return nil }
            if live.count != app.memberIDs.count { changed = true; var a = app; a.members = live; return a }
            return app
        }

        // Heal WhatsApp's icon to a real brand logo. Catches the original
        // invisible favicon AND the dead Clearbit URL a previous build set, then
        // drops the stale cached icon so it re-fetches the green logo.
        let whatsappGood = "https://icons.duckduckgo.com/ip3/whatsapp.com.ico"
        for i in unique.indices {
            let ic = unique[i].icon ?? ""
            if ic == "https://web.whatsapp.com/favicon.ico" || ic.contains("clearbit.com/whatsapp") {
                unique[i].icon = whatsappGood
                IconLoader.shared.clearCustomIcon(for: unique[i].id, host: unique[i].host)
                changed = true
            }
        }

        if changed { save(unique) }
        return unique
    }

    static func save(_ apps: [WebApp]) {
        if let data = try? JSONEncoder().encode(apps) {
            UserDefaults.standard.set(data, forKey: key)
        }
        CloudSync.shared.localChanged()
    }
}

/// Tracks which apps are "paused" (web view fully unloaded to free RAM).
enum PausedStore {
    private static let key = "liquidpad.paused.v1"

    static func load() -> Set<UUID> {
        let arr = UserDefaults.standard.array(forKey: key) as? [String] ?? []
        return Set(arr.compactMap(UUID.init))
    }

    static func save(_ ids: Set<UUID>) {
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: key)
        CloudSync.shared.localChanged()
    }
}

/// Tracks which apps are muted (audio silenced via injected JS).
enum MutedStore {
    private static let key = "liquidpad.muted.v1"

    static func load() -> Set<UUID> {
        let arr = UserDefaults.standard.array(forKey: key) as? [String] ?? []
        return Set(arr.compactMap(UUID.init))
    }

    static func save(_ ids: Set<UUID>) {
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: key)
        CloudSync.shared.localChanged()
    }
}

/// Apps the user pinned to stay loaded in the background (so they keep their live
/// connection — e.g. WhatsApp to ring on incoming calls), exempt from eviction.
enum KeepAliveStore {
    private static let key = "liquidpad.keepalive.v1"

    static func load() -> Set<UUID> {
        let arr = UserDefaults.standard.array(forKey: key) as? [String] ?? []
        return Set(arr.compactMap(UUID.init))
    }

    static func save(_ ids: Set<UUID>) {
        UserDefaults.standard.set(ids.map(\.uuidString), forKey: key)
        CloudSync.shared.localChanged()
    }
}

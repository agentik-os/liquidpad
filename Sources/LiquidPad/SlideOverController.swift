import AppKit
import WebKit
import ServiceManagement
import UniformTypeIdentifiers
import AVKit

/// Borderless, non-activating panel that can still become key so you can type
/// inside the web views (e.g. the ChatGPT prompt box).
/// A click-through hover zone (top-left of an app-mode window): reveals the traffic-light
/// buttons only while the pointer is near them, so they stay hidden and out of the way the
/// rest of the time. Tracking fires regardless of hitTest, so clicks pass to the buttons.
final class HoverZone: NSView {
    var onEnter: (() -> Void)?
    var onExit: (() -> Void)?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: bounds,
            options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { onEnter?() }
    override func mouseExited(with event: NSEvent) { onExit?() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }   // never steal clicks
}

final class SlideOverPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// A WKWebView relies on `copy:`/`paste:`/… being dispatched to it — but the
    /// main menu only processes those key equivalents while the app is *active*,
    /// and this is a non-activating panel, so in a web view ⌘C/⌘V silently do
    /// nothing. NSTextFields handle clipboard editing internally, which is why
    /// the search field worked but web pages didn't. We route the standard edit
    /// commands down the key window's responder chain ourselves, so they work
    /// regardless of whether LiquidPad is the active app.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if mods == .command {
            let sel: Selector?
            switch key {
            case "c": sel = #selector(NSText.copy(_:))
            case "v": sel = #selector(NSText.paste(_:))
            case "x": sel = #selector(NSText.cut(_:))
            case "a": sel = #selector(NSText.selectAll(_:))
            case "z": sel = Selector(("undo:"))
            default:  sel = nil
            }
            if let sel, NSApp.sendAction(sel, to: nil, from: self) { return true }
        } else if mods == [.command, .shift], key == "z" {
            if NSApp.sendAction(Selector(("redo:")), to: nil, from: self) { return true }
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// The window's contentView. It lays out its single child (the chrome `container`)
/// to fill its bounds MANUALLY (frame-based, no Auto Layout constraints between
/// them). This is the key to a stable window: because no constraint connects the
/// chrome to the window, AppKit never resizes the window to fit the content
/// (_changeWindowFrameFromConstraintsIfNecessary), yet the chrome still uses Auto
/// Layout internally. The window owns its size; the user can resize it freely.
final class ContentWrapper: NSView {
    override func layout() {
        super.layout()
        subviews.first?.frame = bounds
    }
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        subviews.first?.frame = bounds
    }
}

/// A layer-backed bar whose background colour follows the active appearance.
/// A plain `someDynamicColor.cgColor` is resolved ONCE at the appearance that
/// was current when it was set, and never updates — which is why the app-card
/// header stayed light after switching to dark mode. Resolving it in
/// `updateLayer()` (run by AppKit inside the view's effective appearance) and
/// re-triggering it on appearance change keeps it correct in light AND dark.
final class DynamicBar: NSView {
    var color: NSColor = .windowBackgroundColor { didSet { needsDisplay = true } }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = color.cgColor }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// Breaks the retain cycle WKUserContentController → handler → controller.
final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(ucc, didReceive: message)
    }
}

/// Flipped document for the rail scroll view, so its content is top-aligned and scrolls
/// downward naturally as more app icons are added.
final class RailDocView: NSView {
    override var isFlipped: Bool { true }
}

/// Owns the slide-over window: glass chrome, rail, header, and a RAM-frugal pool
/// of WKWebViews (created lazily, suspended when hidden, evicted when idle,
/// fully unloaded when the user pauses an app).
final class SlideOverController: NSObject, NSWindowDelegate {

    private let panel: SlideOverPanel
    private let railStack = NSStackView()
    /// Vertical scroll host so the app rail scrolls when there are more icons than fit.
    /// Its flipped document holds the selection highlight + the railStack so the highlight
    /// scrolls with the icons.
    private let railScroll = NSScrollView()
    private let railDoc = RailDocView()
    /// Horizontal top header listing the top-level workspaces (left → right).
    private let workspaceBar = NSStackView()
    private let barScroll = NSScrollView()          // horizontal scroll host for the bar
    private var workspaceBarHeight: NSLayoutConstraint!
    private var wsTabs: [WorkspaceTab] = []      // live tab views, for drag-reorder hit-testing
    private let webContainer = NSView()
    private let webCard = NSView()        // rounded, padded card that holds the web view
    // A hidden, zero-visibility holder that stays attached to the window. Loaded web
    // views that aren't the current app are *parked* here instead of being detached,
    // so they keep running in the background (background-tab state) — WhatsApp /
    // Telegram stay connected and keep firing notifications even on another app or
    // with the panel closed. [[liquidpad-build-release-sync]]
    private let keepAliveHolder = NSView()
    private var keepAliveActivity: NSObjectProtocol?   // App Nap opt-out while comms apps live
    private let glass = NSVisualEffectView()
    private let glassBlur = GlassBlurView()      // adjustable extra-blur (the "more glass" intensity)
    private weak var chromeContainer: NSView?   // the rounded chrome, ret-radius'd live

    private var zoom: Double { let z = UserDefaults.standard.double(forKey: "liquidpad.zoom"); return z > 0 ? z : 0.8 }

    /// Per-app page zoom, persisted so a custom zoom survives reloads/relaunch
    /// (so you never have to re-zoom an app to the same level). Falls back to the
    /// global `zoom` when an app has no override.
    private static let appZoomKey = "liquidpad.appzoom.v1"
    private func appZoom(for id: UUID) -> Double {
        let map = UserDefaults.standard.dictionary(forKey: Self.appZoomKey) as? [String: Double] ?? [:]
        return map[id.uuidString] ?? zoom
    }
    private func setAppZoom(_ value: Double?, for id: UUID) {
        var map = UserDefaults.standard.dictionary(forKey: Self.appZoomKey) as? [String: Double] ?? [:]
        if let value { map[id.uuidString] = value } else { map[id.uuidString] = nil }
        UserDefaults.standard.set(map, forKey: Self.appZoomKey)
    }
    private var glassOpacity: Double { let g = UserDefaults.standard.double(forKey: "liquidpad.glass"); return g > 0 ? g : 1.0 }
    private let titleLabel = NSTextField(labelWithString: "")
    private let hostLabel = NSTextField(labelWithString: "")
    private var pauseButton: NSButton!
    private var muteButton: NSButton!

    /// Top-level workspaces (Rambox-style). The rail shows the active one's apps.
    private var workspaces: [Workspace] = WorkspacesStore.load()
    private var groups: [WorkspaceGroup] = WorkspaceGroupsStore.load()
    private var contextGroupID: UUID?            // group whose header was right-clicked
    private var activeWS = 0

    /// The active workspace's apps. Reads/writes go through the workspace so every
    /// existing `apps`-mutation site persists to the right workspace automatically.
    private var apps: [WebApp] {
        get { workspaces.indices.contains(activeWS) ? workspaces[activeWS].apps : [] }
        set {
            guard workspaces.indices.contains(activeWS) else { return }
            workspaces[activeWS].apps = newValue
            WorkspacesStore.save(workspaces)
        }
    }

    private var paused: Set<UUID> = PausedStore.load()
    private var muted: Set<UUID> = MutedStore.load()
    private var keepAlive: Set<UUID> = KeepAliveStore.load()
    private var webViews: [UUID: WKWebView] = [:]
    private var nativeViews: [UUID: NSView] = [:]
    /// User preference (default ON): open links the user CLICKS in the system default
    /// browser instead of in-app. Programmatic popups (OAuth) ignore this and stay in-app.
    private var openLinksInBrowser: Bool {
        UserDefaults.standard.object(forKey: "liquidpad.openLinksInBrowser") as? Bool ?? true
    }
    /// Hide the per-app title headers atop board columns (default: shown).
    private var hideAppHeaders: Bool { UserDefaults.standard.bool(forKey: "liquidpad.hideAppHeaders") }
    /// Cache of isolated/workspace data stores, kept alive for the whole session.
    /// A `WKWebsiteDataStore(forIdentifier:)` only retains SESSION cookies (no
    /// explicit expiry — e.g. YouTube's "SOCS" consent cookie and parts of a Google
    /// login) while the store object is alive. Because we aggressively discard and
    /// rebuild web views, creating a fresh store each time dropped those cookies, so
    /// YouTube re-asked for cookie consent on every reload. Caching keeps the store
    /// (and its cookies) alive across discards. [[liquidpad-build-release-sync]]
    private var dataStores: [UUID: Any] = [:]
    @available(macOS 14.0, *)
    private func persistentStore(for id: UUID) -> WKWebsiteDataStore {
        if let s = dataStores[id] as? WKWebsiteDataStore { return s }
        let s = WKWebsiteDataStore(forIdentifier: id)
        dataStores[id] = s
        return s
    }

    /// One-time: while YouTube views claimed Safari, YouTube persisted an
    /// "UNPLAYABLE / Video unavailable" botguard verdict in cookies — and it's sticky,
    /// so even after switching YouTube to the default UA the old flag keeps blocking
    /// video. Clear youtube.com / googlevideo site data once across every store the app
    /// uses (default + workspace profiles + isolated app sessions) so existing installs
    /// can play video again.
    private func purgeYouTubeDataOnce() {
        let key = "liquidpad.ytUAReset.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        var stores: [WKWebsiteDataStore] = [.default()]
        if #available(macOS 14.0, *) {
            var ids = Set(workspaces.compactMap { $0.profileID })
            ids.formUnion(workspaces.flatMap { $0.apps }.filter { $0.usesIsolatedSession }.map { $0.sessionStoreID })
            for id in ids { stores.append(persistentStore(for: id)) }
        }
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        for store in stores {
            store.fetchDataRecords(ofTypes: types) { records in
                let yt = records.filter { $0.displayName.contains("youtube") || $0.displayName.contains("googlevideo") }
                if !yt.isEmpty { store.removeData(ofTypes: types, for: yt) { } }
            }
        }
    }
    private var railItems: [UUID: RailItemView] = [:]
    private var currentID: UUID?

    private var placeholder: NSView?
    private var currentBoardSignature: [UUID] = []
    private let boardColumnWidth: CGFloat = 360       // min / default auto width
    private let boardColumnMaxWidth: CGFloat = 1600
    // Per-member manual widths (override the automatic equal-fill). Persisted across
    // restarts so a hand-tuned board layout is restored on next launch.
    private var boardColumnWidths: [UUID: CGFloat] = BoardWidthsStore.load()
    private var boardColumnConstraints: [(id: UUID, c: NSLayoutConstraint)] = []
    private weak var boardScrollView: BoardScrollView?
    private weak var boardColumnsStack: NSStackView?
    private var boardResizeStart: CGFloat = 0
    private var isVisible = false
    private var evictionTimer: Timer?
    /// Sleeps background web views that haven't been viewed for a while, even while
    /// the panel stays open (Arc-style "sleep inactive tabs").
    private var idleTimer: Timer?
    private var lastActive: [UUID: Date] = [:]
    /// Most-recently-used order of app ids, to cap how many web views stay live.
    private var lruOrder: [UUID] = []
    /// Apps the user has ACTUALLY opened this session. These are kept resident (never
    /// reloaded) through the live cap and normal memory pressure — only genuine critical
    /// OOM may free them, oldest first. Speculative pre-warms (never opened) stay capped.
    private var visited: Set<UUID> = []
    private var memoryPressureSource: DispatchSourceMemoryPressure?
    /// When the system last hit CRITICAL memory pressure — used to back off the proactive
    /// preload burst so we don't immediately re-spawn everything we just freed.
    private var lastCriticalPressureAt: Date?
    /// Last rendered frame of each web app, captured when you switch away. Shown
    /// instantly when you return to an app whose web view was discarded, so a
    /// reloaded app *looks* instant (Arc-style "sleeping tab" restore).
    private var snapshots: [UUID: NSImage] = [:]
    private weak var restoreOverlay: NSImageView?
    private var restoreOverlayID: UUID?
    private var zoomMonitor: Any?
    private var quickSwitchMonitor: Any?
    private var termTabObserver: NSObjectProtocol?   // block-based NotificationCenter token, removed in deinit
    private var quickSwitch: QuickSwitchView?
    private var quickSwitchOrder: [UUID] = []
    /// Polls the REAL Option-key state while the switcher is up. A WKWebView with focus
    /// can swallow the flagsChanged for the Option RELEASE so the local monitor never sees
    /// it (cycling via keyDown still works) — this guarantees the release commits the app.
    private var quickSwitchPoll: Timer?
    private var envSize: NSSize?           // debug-only fixed size from LIQUIDPAD_SIZE

    var onSettingsChanged: (() -> Void)?
    var autoHideOnResignKey = true

    private var activeOverlay: NSView?
    private var popupWindows: [ObjectIdentifier: NSPanel] = [:]

    // Universal Float (PiP for ANY app): one detached view at a time.
    private let floatController = FloatController()
    private var floatedAppID: UUID?
    // Video PiP uses a FRESH, dedicated web view in the float — we never re-parent
    // the live page view (moving a live WKWebView between windows corrupts the GPU
    // compositing: other live web views' video surfaces bleed into it). The original
    // app stays put in the panel, just paused.
    private var pipWebView: WKWebView?
    private var pipSourceID: UUID?
    private var pipSourceURL: URL?     // original page URL, for the embed→full-page fallback
    private var pipStartAt: Double = 0
    private var pipFellBack = false    // guard so we only fall back once

    // Vault: apps unlocked for this session (cleared on hide() / relaunch).
    private var vaultUnlocked: Set<UUID> = []

    private var panelWidth: CGFloat = 430
    private var panelHeight: CGFloat = 800
    private var iconSize = IconSize.current
    private var railWidthConstraint: NSLayoutConstraint!
    private var railBandConstraint: NSLayoutConstraint!   // fixed content start (rail-card floats inside)
    /// Real translucent "glass" highlight behind the selected rail icon.
    private let selectionGlass = NSVisualEffectView()
    private let selectionFill = NSView()            // glow / solid / outline layer behind the active icon
    private let selectionHalo = CAGradientLayer()   // soft accent glow behind the active icon
    private let cornerRadius: CGFloat = 20
    private let edgeMargin: CGFloat = 12
    static let railInset: CGFloat = 11      // floating-card margin (left/top): tighter gap to
                                            // the panel edge while keeping the rail card wide
    static let railRightGap: CGFloat = 0    // rail→content gap is exactly cardPad — the SAME
                                            // gap as content→player, so every seam matches
    /// Inner width of the floating rail card — rail items size to THIS (not the full
    /// band), so they're never clipped/overflowed by the narrower card.
    private var railCardWidth: CGFloat { iconSize.railWidth - Self.railInset - Self.railRightGap }

    // Music mini-player
    private let musicBar = NSView()
    private let musicArt = NSImageView()
    private let musicTitle = NSTextField(labelWithString: "")
    private let musicArtist = NSTextField(labelWithString: "")
    private var musicPlayButton: NSButton!
    private weak var musicVolumeSlider: NSSlider?
    // Album art by URL. NSCache gives real LRU + memory-pressure eviction, instead of a
    // dictionary that wiped ALL entries the moment it passed a count threshold.
    private static let artCache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>(); c.countLimit = 40; return c
    }()
    private var musicHeightConstraint: NSLayoutConstraint!
    private var musicBottomConstraint: NSLayoutConstraint!   // float margin, collapses when hidden
    private var contentInset: CGFloat = 18                   // = the content card's margin (cardPad)

    /// Show/hide the now-playing card, floating it with the SAME margin as the content card
    /// when shown and collapsing the margin to 0 when hidden (so it leaves no empty strip).
    private func showMusicBar(_ shown: Bool) {
        // The now-playing bar's HEIGHT matches the rail card's WIDTH, so the two panels share
        // one dimension and read as a consistent set (min 50 so the artwork always fits).
        musicHeightConstraint.constant = shown ? max(50, railCardWidth) : 0
        musicBottomConstraint?.constant = shown ? -contentInset : 0
    }
    private var musicSourceID: UUID?
    private var playingApps: Set<UUID> = []   // apps with AUDIBLE media playing (kept alive)
    private var lastLeftID: UUID?             // app most recently switched away from…
    private var lastLeftAt = Date.distantPast //   …and when, for the media-startup grace window
    private var lastPlayingAt: [UUID: Date] = [:]   // last time each app reported audible media (hysteresis)
    private var musicArtURL: String = ""

    // System monitor (opt-in)
    private let statsBar = NSView()
    private let statsLabel = NSTextField(labelWithString: "")
    private var statsHeightConstraint: NSLayoutConstraint!
    private var statsTimer: Timer?
    private let monitor = SystemMonitor()
    private var statsEnabled: Bool { UserDefaults.standard.bool(forKey: "liquidpad.stats") }

    private let safariUA = UserAgent.safari

    /// YouTube serves an UNPLAYABLE "Video unavailable" captcha to web views that CLAIM to
    /// be Safari (its botguard detects the non-Safari environment), so the <video> never
    /// gets a src and nothing plays. Use WebKit's DEFAULT UA (nil) on YouTube video hosts;
    /// keep the Safari UA everywhere else. music.youtube.com keeps Safari — no botguard
    /// there, and it's audio that already works.
    /// Third-party sites that EMBED the YouTube player (Discogs track/video sections,
    /// etc.). The custom UA is webview-global — it also rides the requests its iframes
    /// make — so a Safari-UA host hands its embedded YouTube the same botguard captcha
    /// described above and the video never plays. Give these the default WebKit UA so
    /// the embed plays, exactly like the YouTube apps themselves. (These sites work
    /// fine under the default UA; only Safari-sniffing apps need the spoof.)
    private static let youTubeEmbedHosts: Set<String> = ["discogs.com"]

    private func youTubeFriendlyUA(for app: WebApp) -> String? {
        let host = app.requestURL?.host?.lowercased() ?? ""
        if host == "music.youtube.com" { return safariUA }
        if host == "youtube.com" || host.hasSuffix(".youtube.com") || host == "youtu.be" { return nil }
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        if Self.youTubeEmbedHosts.contains(bare) { return nil }
        return safariUA
    }

    /// Secondary windows (⌘N "new window" in app mode): each is a full, independent
    /// LiquidPad window with its own web views. They render as real app windows and never
    /// write the shared "current app / active workspace" persistence, nor re-wire the app-
    /// level singletons (account / cloud-sync callbacks) — so the primary stays untouched.
    let isSecondary: Bool
    /// The window this controller drives (for the app delegate's key-window routing).
    var window: NSWindow { panel }
    var ownsKeyWindow: Bool { panel.isKeyWindow }
    /// Fired when a secondary window closes, so the app delegate can release this controller.
    var onClose: (() -> Void)?
    private var trafficButtons: [NSButton] = []   // app-mode close/min/zoom, hidden until hover
    private var notifTimes: [UUID: [Date]] = [:]   // per-app delivery timestamps (rate limit)
    private var recentNotifKeys: [String: Date] = [:]   // dedup identical notifications
    private var lastWebLoadAt: [UUID: Date] = [:]  // when each app last (re)loaded — backlog-replay guard

    /// Throttle native notifications so a chatty (or misbehaving) web app can't carpet-bomb
    /// the user: drop an IDENTICAL notification seen in the last 6s, and cap each app to ~6
    /// per 30s. Returns false → don't present.
    private func allowNotification(appID: UUID?, title: String, body: String, tag: String) -> Bool {
        let now = Date()
        // Backlog-replay guard: a page replays ALL its unread as notifications right after a
        // (re)connect/reload — that's the loop. Drop anything within 5s of the app's last load;
        // genuine live messages arrive after the page has settled and still ring.
        if let id = appID, let t = lastWebLoadAt[id], now.timeIntervalSince(t) < 5 { return false }
        // Browser-style coalescing: a notification with the same tag (or, lacking a tag, the
        // same title+body) is the SAME alert. Suppress it for an hour so an app that REPLAYS
        // its whole unread backlog on every reconnect/reload (Telegram's 28 unread, etc.)
        // doesn't re-ring the same ones every single time.
        let aid = appID?.uuidString ?? "?"
        let key = tag.isEmpty ? "\(aid)|\(title)|\(body)" : "\(aid)|tag:\(tag)"
        if let t = recentNotifKeys[key], now.timeIntervalSince(t) < 3600 {
            recentNotifKeys[key] = now   // keep sliding while it keeps replaying
            return false
        }
        recentNotifKeys[key] = now
        if recentNotifKeys.count > 1000 {   // bound the dedup map
            recentNotifKeys = recentNotifKeys.filter { now.timeIntervalSince($0.value) < 3600 }
        }
        guard let id = appID else { return true }
        // Burst brake: even brand-new alerts are hard-capped per app, so a reconnect loop or a
        // backlog replay can never fire a wall of banners — at most 3 per minute per app.
        var times = (notifTimes[id] ?? []).filter { now.timeIntervalSince($0) < 60 }
        guard times.count < 3 else { notifTimes[id] = times; return false }
        times.append(now); notifTimes[id] = times
        return true
    }

    init(secondary: Bool = false) {
        self.isSecondary = secondary
        var saved = Self.savedSize()
        if let env = ProcessInfo.processInfo.environment["LIQUIDPAD_SIZE"] {
            let parts = env.split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 {
                saved = NSSize(width: parts[0], height: parts[1])
                envSize = saved
            }
        }
        panelWidth = saved.width
        panelHeight = saved.height

        panel = SlideOverPanel(
            contentRect: NSRect(x: 0, y: 0, width: saved.width, height: saved.height),
            styleMask: [.borderless, .nonactivatingPanel, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        super.init()
        activeWS = min(max(0, WorkspacesStore.activeIndex), workspaces.count - 1)
        configurePanel()
        buildChrome()
        // Restore the last app the user was on, before building the rail so the
        // right icon shows selected. (Lazy: no web view until first shown.)
        let memberSet = Set(apps.filter { $0.isBoard }.flatMap { $0.memberIDs })
        if let saved = UserDefaults.standard.string(forKey: Self.currentKey),
           let uid = UUID(uuidString: saved), apps.contains(where: { $0.id == uid }) {
            currentID = memberSet.contains(uid)
                ? (apps.first { $0.isBoard && $0.memberIDs.contains(uid) }?.id
                   ?? apps.first { !memberSet.contains($0.id) }?.id)
                : uid
        } else {
            currentID = apps.first { !memberSet.contains($0.id) }?.id
        }
        // Auto-refresh brand icons (≤ once/day) so they stay current — keeps
        // custom icons and WhatsApp untouched. Runs before the rail re-fetches.
        // Defer the (≤daily) brand-icon refresh off the launch path so cold start is
        // snappier; icons still refresh, just a few seconds in.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self else { return }
            IconLoader.shared.autoRefresh(self.workspaces.flatMap { $0.apps })
            self.purgeYouTubeDataOnce()
        }
        rebuildRail()
        updateHeader()

        // App-level singleton callbacks belong to the PRIMARY window only — a secondary
        // window must not clobber them (it would break the primary's account/sync updates).
        if !isSecondary {
            // Reflect Clerk sign-in: the avatar + Pro state update when it changes.
            AccountSession.shared.onChange = { [weak self] in
                guard let self else { return }
                self.rebuildRail()
                // Plan may have changed → refresh the bar (Free nudge + lock states) and
                // bail out of any now-locked workspace so a lapsed user isn't stranded.
                if self.isWorkspaceLocked(self.activeWS) { self.switchWorkspace(to: 0) }
                self.rebuildWorkspaceBar()
            }
            // Cloud sync (Pro) hands us a newer setup pulled from the account.
            CloudSync.shared.applySnapshot = { [weak self] snap in self?.applyRemoteSnapshot(snap) }
            // Per-account interface: signing out stashes the account's setup and
            // resets the panel; signing in restores that account's setup (then the
            // cloud pull, when Pro and newer, overrides).
            AccountSession.shared.onWillSignOut = { [weak self] email in self?.handleAccountSignOut(email) }
            AccountSession.shared.onSignedIn = { [weak self] email in self?.handleAccountSignIn(email) }
            AccountSession.shared.refresh(force: true)   // first launch: always check
            // Bring back the music that was playing when LiquidPad last quit.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in self?.restoreMusicSession() }
            installMaintenanceTimer()   // daily leak-hygiene reload of keep-alive pages
        }
        // One-time: auto-keep-alive any messaging app that was added before this
        // existed, so WhatsApp/Telegram start staying connected without re-adding.
        // After this the user's per-app "Keep active" toggle is respected.
        if !UserDefaults.standard.bool(forKey: "liquidpad.commsKeepAliveMigrated") {
            for a in workspaces.flatMap({ $0.apps }) where CommsApps.isComms(a.url) { keepAlive.insert(a.id) }
            KeepAliveStore.save(keepAlive)
            UserDefaults.standard.set(true, forKey: "liquidpad.commsKeepAliveMigrated")
        }
        updateKeepAliveActivity()
        if !isSecondary {
            rebindAppShortcuts()   // register per-app + per-tab global jump hotkeys
            termTabObserver = NotificationCenter.default.addObserver(forName: .lpTermTabShortcutsChanged, object: nil, queue: .main) {
                [weak self] _ in self?.rebindAppShortcuts()
            }
        }
        // Connect messaging apps in the background a moment after launch so they
        // start receiving without the user opening the panel first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.preloadAll() }
        installMemoryPressureMonitor()
        downloadHandler.onFinished = { [weak self] url in self?.showHUD("Downloaded \(url.lastPathComponent)") }
        downloadHandler.onFailed = { [weak self] msg in self?.showHUD("Download failed") }
    }

    // MARK: - Panel chrome

    /// Opt-in (Settings): open as a normal Dock app window instead of an edge slide-over.
    /// Secondary windows (incl. the multi-view desktop companion) are ALWAYS real windows.
    /// In multi-view the PRIMARY is forced back to the slide-over (so the shortcut summons it
    /// and the desktop companion stays put), regardless of the window-mode pref.
    var windowMode: Bool {
        if isSecondary { return true }
        if UserDefaults.standard.bool(forKey: "liquidpad.multiview") { return false }
        return UserDefaults.standard.bool(forKey: "liquidpad.windowmode")
    }

    private func configurePanel() {
        if windowMode {
            // A real, standard app window: title bar, lives in the Dock, stays put,
            // doesn't auto-hide. Same content, just framed like an app.
            // `.nonactivatingPanel` keeps FIRST clicks live: without it, clicking LiquidPad
            // while another app is frontmost only activates the window, and the user has to
            // click a second time to actually press the button ("double-click to click").
            // BORDERLESS (no title bar): a 28pt titlebar drag-strip would either eat the
            // workspace tabs' drag (window moves instead of grouping) or force an ugly empty
            // band above them. Borderless removes the strip entirely — tabs sit at the very
            // top and keep their own drag; the window moves by dragging empty background.
            panel.styleMask = [.borderless, .resizable, .fullSizeContentView, .nonactivatingPanel]
            panel.titlebarAppearsTransparent = true
            panel.titleVisibility = .hidden
            panel.title = "LiquidPad"
            panel.isFloatingPanel = false
            panel.level = .normal
            panel.collectionBehavior = [.fullScreenPrimary]
            panel.isMovableByWindowBackground = true   // drag empty areas to move (tabs opt out)
            panel.hidesOnDeactivate = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = Appr.hasShadow
            panel.appearance = Appr.colorMode.nsAppearance
            panel.minSize = NSSize(width: 360, height: 380)
            panel.maxSize = NSSize(width: 100000, height: 100000)
            panel.delegate = self
            return
        }
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = Appr.hasShadow
        panel.appearance = Appr.colorMode.nsAppearance
        panel.isMovableByWindowBackground = false
        // Overlay recipe: join the CURRENT Space (incl. a full-screen app's Space)
        // and float above full-screen windows — WITHOUT `.fullScreenPrimary`, which
        // marks the panel as its own full-screen-capable window and makes macOS
        // switch you back to the desktop Space when the panel appears. We add
        // `.fullScreenPrimary` only transiently for the explicit "native full screen"
        // command (the two flags are mutually exclusive). [[liquidpad-project]]
        panel.collectionBehavior = Self.overlayBehavior
        panel.minSize = NSSize(width: 340, height: 360)
        // Hard cap at the screen size so the panel can NEVER exceed the display —
        // and so content (e.g. the terminal's min width) can never auto-grow the
        // window past the edge. Kept in sync on show() and screen changes.
        panel.maxSize = screenMax()
        panel.delegate = self
    }

    /// App mode: hide the close/min/zoom buttons and only reveal them when the pointer is
    /// near the top-left, so they don't clash with the rail or sit on the design. Full screen
    /// is unaffected (macOS manages them there, which the user wants kept).
    private func installTrafficLightHover() {
        guard windowMode else { return }
        trafficButtons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
            .compactMap { panel.standardWindowButton($0) }
        setTrafficLights(visible: false)
        guard let content = panel.contentView else { return }
        let hover = HoverZone(frame: NSRect(x: 0, y: content.bounds.height - 46, width: 112, height: 46))
        hover.autoresizingMask = [.maxXMargin, .minYMargin]   // pinned to the top-left on resize
        hover.onEnter = { [weak self] in self?.setTrafficLights(visible: true) }
        hover.onExit = { [weak self] in self?.setTrafficLights(visible: false) }
        content.addSubview(hover, positioned: .above, relativeTo: nil)
    }
    private func setTrafficLights(visible: Bool) {
        trafficButtons.forEach { $0.isHidden = !visible }
    }

    /// The largest the panel may ever be: the current screen's visible area.
    private func screenMax() -> NSSize {
        let vf = (panel.screen ?? screenForMouse() ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSSize(width: vf.width, height: vf.height)
    }

    private func buildChrome() {
        let container = NSView()
        chromeContainer = container
        container.wantsLayer = true
        // Both modes are borderless now, so the content layer provides the rounded corners.
        container.layer?.cornerRadius = Appr.cornerRadius
        container.layer?.cornerCurve = .continuous
        container.layer?.masksToBounds = true
        // Bright hairline rim — the Liquid-Glass specular edge around the panel.
        // A fine, delicate glass rim — closer to the macOS Liquid-Glass edge than a
        // bright outline. Subtle alpha so it reads as a specular hairline, not a border.
        container.layer?.borderWidth = windowMode ? 0 : 0.5
        container.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
        // Isolate the chrome from the window: a frame-based ContentWrapper is the
        // contentView and lays out `container` manually, so NO constraint connects
        // the chrome to the window. AppKit therefore never resizes the window to
        // fit its content, and the user can resize it freely. (Earlier attempts —
        // springs-and-struts, content-size lock, snap-back — all fought the same
        // _changeWindowFrameFromConstraintsIfNecessary behaviour; this removes it.)
        let wrapper = ContentWrapper()
        panel.contentView = wrapper
        container.translatesAutoresizingMaskIntoConstraints = true
        container.frame = wrapper.bounds
        wrapper.addSubview(container)

        glass.material = Appr.material.nsMaterial
        glass.blendingMode = .behindWindow
        // Always-active vibrancy: the panel must look identical whether or not it is
        // the focused window — AppKit's inactive material reads as a different theme.
        // (Perf when unfocused is handled by refreshGlassActivity gating the extra-blur
        // layer on occlusion, not by degrading the base material.)
        glass.state = .active
        glass.alphaValue = glassOpacity
        glass.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(glass)

        // Adjustable extra-blur layer (the "more glass" intensity). Sits right on top
        // of the base glass and over the desktop backdrop; transparent when blur = 0.
        glassBlur.translatesAutoresizingMaskIntoConstraints = false
        glassBlur.blurRadius = Appr.blur
        container.addSubview(glassBlur)

        // Rail: a floating rounded CARD over the main glass (inset on top/left/bottom
        // + a gap before the content), so the icon menu reads as its own panel. A
        // faint wash keeps it see-through; a hairline rim defines the card edge.
        let rail = NSView()
        rail.wantsLayer = true
        rail.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
        rail.layer?.cornerRadius = 18   // same radius as the content + now-playing cards
        rail.layer?.cornerCurve = .continuous
        rail.layer?.borderWidth = 0.5
        rail.layer?.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        rail.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(rail)

        railStack.orientation = .vertical
        railStack.alignment = .centerX
        railStack.spacing = 4
        // Symmetric inset: the avatar's top padding equals its left/right padding (the icons
        // are centerX'd with (cardWidth - tile)/2 on each side), so it sits perfectly square
        // in the card's corner. (cardWidth 60, tile 40 → 10 all around at the default size.)
        let railPad = max(8, (railCardWidth - iconSize.tile) / 2)   // exact left/right padding
        railStack.edgeInsets = NSEdgeInsets(top: railPad, left: 0, bottom: railPad, right: 0)
        railStack.translatesAutoresizingMaskIntoConstraints = false

        // Selection highlight sits BEHIND the icons. Two sibling layers, switched by
        // the user's "Selection background" style: `selectionGlass` is the frosted
        // material (Frosted / Halo); `selectionFill` carries the soft glow (Halo),
        // a solid accent fill (Solid), or an outline (Outline). Neutral frosted
        // material (NOT .selection, which tints it system-blue).
        selectionGlass.material = Appr.material.nsMaterial
        selectionGlass.blendingMode = .withinWindow
        selectionGlass.state = .inactive
        selectionGlass.wantsLayer = true
        selectionGlass.layer?.cornerRadius = 17
        selectionGlass.layer?.cornerCurve = .continuous
        selectionGlass.layer?.masksToBounds = true
        selectionGlass.layer?.borderWidth = 0
        selectionGlass.isHidden = true

        // The rail scrolls vertically when the icons overflow. Its flipped document holds the
        // selection highlight + the railStack, so the highlight tracks its icon while scrolling.
        railScroll.drawsBackground = false
        railScroll.hasVerticalScroller = false   // no visible scrollbar — still scrolls via trackpad/wheel
        railScroll.scrollerStyle = .overlay
        railScroll.autohidesScrollers = true
        railScroll.verticalScrollElasticity = .allowed
        railScroll.horizontalScrollElasticity = .none
        railScroll.translatesAutoresizingMaskIntoConstraints = false
        railDoc.translatesAutoresizingMaskIntoConstraints = false
        railScroll.documentView = railDoc
        rail.addSubview(railScroll)

        railDoc.addSubview(selectionGlass)

        selectionFill.wantsLayer = true
        selectionFill.layer?.cornerRadius = 17
        selectionFill.layer?.cornerCurve = .continuous
        selectionFill.layer?.masksToBounds = true
        selectionHalo.cornerRadius = 17
        selectionHalo.startPoint = CGPoint(x: 0.5, y: 0.5)
        selectionHalo.endPoint = CGPoint(x: 1, y: 1)
        selectionFill.layer?.addSublayer(selectionHalo)
        selectionFill.isHidden = true
        railDoc.addSubview(selectionFill)
        railDoc.addSubview(railStack)

        let separator = NSBox()
        separator.boxType = .custom
        separator.borderWidth = 0
        separator.fillColor = NSColor.white.withAlphaComponent(0.07)
        separator.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(separator)

        // No top toolbar — its actions live in the rail "…" menu, and the app view
        // fills the panel from the top. These two stay as state holders for the menu.
        muteButton = chromeButton("speaker.wave.2", "Mute", #selector(toggleMuteCurrent))
        pauseButton = chromeButton("pause.circle", "Pause", #selector(togglePauseCurrent))

        workspaceBar.orientation = .horizontal
        workspaceBar.alignment = .centerY
        workspaceBar.spacing = 3
        workspaceBar.edgeInsets = NSEdgeInsets(top: 16, left: 14, bottom: 8, right: 10)
        workspaceBar.translatesAutoresizingMaskIntoConstraints = false
        // The bar scrolls horizontally inside barScroll when there are more
        // workspaces/groups than fit — nothing gets clipped or squashed and the
        // right-side controls stay reachable. Below the clip width the bar still
        // fills it (width ≥ clip), so the trailing spacer right-aligns the controls.
        workspaceBar.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        workspaceBar.setHuggingPriority(.init(1), for: .horizontal)
        barScroll.translatesAutoresizingMaskIntoConstraints = false
        barScroll.drawsBackground = false
        barScroll.hasHorizontalScroller = false
        barScroll.hasVerticalScroller = false
        barScroll.horizontalScrollElasticity = .allowed
        barScroll.verticalScrollElasticity = .none
        barScroll.automaticallyAdjustsContentInsets = false
        barScroll.contentInsets = NSEdgeInsetsZero
        barScroll.documentView = workspaceBar
        container.addSubview(barScroll)
        workspaceBarHeight = barScroll.heightAnchor.constraint(equalToConstant: 0)
        // When Sparkle finds (or clears) an update, refresh the bar so the blue
        // "tap to update" button appears/disappears. PRIMARY-only: this is an app-level
        // singleton callback — a secondary window must not clobber it (and leave a stale
        // closure pointing at a closed window behind), matching the account/sync callbacks.
        if !isSecondary {
            Updater.shared.onAvailabilityChanged = { [weak self] in self?.rebuildWorkspaceBar() }
        }

        webContainer.wantsLayer = true
        webContainer.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(webContainer)

        // Discrete system-monitor bar (height 0 unless enabled in Settings).
        statsBar.translatesAutoresizingMaskIntoConstraints = false
        statsBar.wantsLayer = true
        statsBar.layer?.masksToBounds = true
        statsBar.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.03).cgColor
        container.addSubview(statsBar)
        let statsSeparator = NSBox()
        statsSeparator.boxType = .custom
        statsSeparator.borderWidth = 0
        statsSeparator.fillColor = NSColor.white.withAlphaComponent(0.06)
        statsSeparator.translatesAutoresizingMaskIntoConstraints = false
        statsBar.addSubview(statsSeparator)
        statsLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        statsLabel.textColor = .secondaryLabelColor
        statsLabel.alignment = .center
        statsLabel.translatesAutoresizingMaskIntoConstraints = false
        statsBar.addSubview(statsLabel)
        NSLayoutConstraint.activate([
            statsSeparator.topAnchor.constraint(equalTo: statsBar.topAnchor),
            statsSeparator.leadingAnchor.constraint(equalTo: statsBar.leadingAnchor),
            statsSeparator.trailingAnchor.constraint(equalTo: statsBar.trailingAnchor),
            statsSeparator.heightAnchor.constraint(equalToConstant: 1),
        ])

        buildMusicBar(in: container)

        // Rounded, padded card so the web preview has clean corners + breathing room.
        webCard.wantsLayer = true
        webCard.layer?.cornerRadius = 18          // softer, Liquid-Glass 2026 radius
        webCard.layer?.cornerCurve = .continuous
        webCard.layer?.masksToBounds = true
        webCard.layer?.borderWidth = 1          // crisp Liquid-Glass rim around the content
        webCard.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
        webCard.translatesAutoresizingMaskIntoConstraints = false
        webContainer.addSubview(webCard)

        // Parked-but-alive web views live here: in the window (so WebKit keeps their
        // process running), behind the card and hidden (so nothing bleeds through,
        // even under a transparent terminal). Same full frame as the card so a parked
        // view keeps a real viewport size.
        keepAliveHolder.isHidden = true
        keepAliveHolder.translatesAutoresizingMaskIntoConstraints = false
        webContainer.addSubview(keepAliveHolder, positioned: .below, relativeTo: webCard)

        // Auto-close dot, fixed at the very bottom of the rail (centred like the icons).
        let dot = AutoCloseDot(isOn: autoCloseEnabled)
        dot.onToggle = { [weak self] in self?.toggleAutoClose() }
        dot.translatesAutoresizingMaskIntoConstraints = false
        rail.addSubview(dot)
        autoCloseDot = dot

        // Light / dark quick toggle, pinned just ABOVE the keep-active dot.
        let cmBtn = colorModeButton()
        rail.addSubview(cmBtn)
        colorModeBtn = cmBtn

        // Full-screen toggle, just above the light/dark button. Borderless desktop windows
        // have no green traffic-light, so this is the way to enter/exit macOS full screen.
        let fsBtn = railSymbolButton("arrow.up.left.and.arrow.down.right",
                                     "Enter / exit full screen  (⌃⌘F)", #selector(toggleFullScreenFromRail))
        rail.addSubview(fsBtn)

        railWidthConstraint = rail.widthAnchor.constraint(equalToConstant: iconSize.railWidth - Self.railInset - Self.railRightGap)
        railBandConstraint = separator.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: iconSize.railWidth)
        statsHeightConstraint = statsBar.heightAnchor.constraint(equalToConstant: 0)

        // One uniform inset everywhere so the preview frame reads as perfectly even:
        // the page's margins match the rail's icon side-padding on every side.
        let cardPad = (iconSize.railWidth - iconSize.tile) / 2
        contentInset = cardPad   // share the content card's margin with the now-playing card
        // Desktop mode: keep the interactive chrome BELOW the window's title-bar drag strip
        // (~28pt). Otherwise tabs sit in that strip and AppKit steals their drag to MOVE the
        // window — breaking drag-to-group / reorder. The glass still fills behind it, and the
        // Window mode is borderless now (no title-bar strip), so the chrome sits at the very
        // top with the same small breathing room as the slide-over — no compensating inset.
        let titleStrip: CGFloat = 0

        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: container.topAnchor),
            glass.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            glassBlur.topAnchor.constraint(equalTo: container.topAnchor),
            glassBlur.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            glassBlur.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            glassBlur.trailingAnchor.constraint(equalTo: container.trailingAnchor),

            rail.topAnchor.constraint(equalTo: container.topAnchor, constant: Self.railInset + titleStrip),
            // Bottom aligns with the content / now-playing card (same cardPad inset) so the
            // rail and the player share one clean bottom line instead of the rail dipping lower.
            rail.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -cardPad),
            rail.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Self.railInset),
            railWidthConstraint,

            // The scroll fills the rail from the top down to just above the bottom controls.
            railScroll.topAnchor.constraint(equalTo: rail.topAnchor),
            railScroll.leadingAnchor.constraint(equalTo: rail.leadingAnchor),
            railScroll.trailingAnchor.constraint(equalTo: rail.trailingAnchor),
            // Its flipped document is exactly the clip width (no horizontal scroll) and sizes
            // its height to the railStack — so it scrolls only when the icons overflow.
            railDoc.leadingAnchor.constraint(equalTo: railScroll.contentView.leadingAnchor),
            railDoc.trailingAnchor.constraint(equalTo: railScroll.contentView.trailingAnchor),
            railDoc.topAnchor.constraint(equalTo: railScroll.contentView.topAnchor),
            railDoc.widthAnchor.constraint(equalTo: railScroll.contentView.widthAnchor),
            railStack.topAnchor.constraint(equalTo: railDoc.topAnchor),
            railStack.leadingAnchor.constraint(equalTo: railDoc.leadingAnchor),
            railStack.trailingAnchor.constraint(equalTo: railDoc.trailingAnchor),
            railStack.bottomAnchor.constraint(equalTo: railDoc.bottomAnchor),

            dot.centerXAnchor.constraint(equalTo: rail.centerXAnchor),
            dot.bottomAnchor.constraint(equalTo: rail.bottomAnchor, constant: -12),
            dot.widthAnchor.constraint(equalToConstant: 22),
            dot.heightAnchor.constraint(equalToConstant: 18),
            cmBtn.centerXAnchor.constraint(equalTo: rail.centerXAnchor),
            cmBtn.bottomAnchor.constraint(equalTo: dot.topAnchor, constant: -4),
            cmBtn.heightAnchor.constraint(equalToConstant: 30),
            fsBtn.centerXAnchor.constraint(equalTo: rail.centerXAnchor),
            fsBtn.bottomAnchor.constraint(equalTo: cmBtn.topAnchor, constant: -2),
            fsBtn.heightAnchor.constraint(equalToConstant: 30),
            railScroll.bottomAnchor.constraint(equalTo: fsBtn.topAnchor, constant: -6),

            // Content begins at the full rail-width band (FIXED, independent of the
            // rail card's inset) so the card floats without shifting the content. The
            // line itself is hidden — the card's rounded edge + gap separates visually.
            railBandConstraint,
            separator.topAnchor.constraint(equalTo: container.topAnchor),
            separator.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            separator.widthAnchor.constraint(equalToConstant: 0),

            // Top header (workspaces, left → right) sits above the content area;
            // it scrolls horizontally inside barScroll when it overflows.
            barScroll.topAnchor.constraint(equalTo: container.topAnchor, constant: titleStrip),
            barScroll.leadingAnchor.constraint(equalTo: separator.trailingAnchor),
            barScroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            workspaceBarHeight,
            workspaceBar.topAnchor.constraint(equalTo: barScroll.contentView.topAnchor),
            workspaceBar.bottomAnchor.constraint(equalTo: barScroll.contentView.bottomAnchor),
            workspaceBar.leadingAnchor.constraint(equalTo: barScroll.contentView.leadingAnchor),
            workspaceBar.widthAnchor.constraint(greaterThanOrEqualTo: barScroll.widthAnchor),

            webContainer.topAnchor.constraint(equalTo: barScroll.bottomAnchor),
            webContainer.leadingAnchor.constraint(equalTo: separator.trailingAnchor),
            webContainer.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            webContainer.bottomAnchor.constraint(equalTo: musicBar.topAnchor),

            // Float the now-playing card with the SAME margins as the content card above it
            // (aligned left/right edges, equal bottom gap) for a consistent look. The bottom
            // margin lives in musicBottomConstraint so it collapses to 0 when nothing plays.
            musicBar.leadingAnchor.constraint(equalTo: separator.trailingAnchor, constant: cardPad),
            musicBar.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -cardPad),
            musicHeightConstraint,

            statsBar.leadingAnchor.constraint(equalTo: separator.trailingAnchor),
            statsBar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            statsBar.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            statsHeightConstraint,
            statsLabel.centerXAnchor.constraint(equalTo: statsBar.centerXAnchor),
            statsLabel.centerYAnchor.constraint(equalTo: statsBar.centerYAnchor),

            // No top inset: the workspace header's bottom padding already spaces
            // the content, so the card sits flush under the tabs.
            webCard.topAnchor.constraint(equalTo: webContainer.topAnchor),
            webCard.leadingAnchor.constraint(equalTo: webContainer.leadingAnchor, constant: cardPad),
            webCard.trailingAnchor.constraint(equalTo: webContainer.trailingAnchor, constant: -cardPad),
            webCard.bottomAnchor.constraint(equalTo: webContainer.bottomAnchor, constant: -cardPad),

            keepAliveHolder.topAnchor.constraint(equalTo: webCard.topAnchor),
            keepAliveHolder.leadingAnchor.constraint(equalTo: webCard.leadingAnchor),
            keepAliveHolder.trailingAnchor.constraint(equalTo: webCard.trailingAnchor),
            keepAliveHolder.bottomAnchor.constraint(equalTo: webCard.bottomAnchor),
        ])
        // Now-playing card bottom margin (starts collapsed; showMusicBar floats it to cardPad).
        musicBottomConstraint = musicBar.bottomAnchor.constraint(equalTo: statsBar.topAnchor)
        musicBottomConstraint.isActive = true
        applyStatsVisibility()
        installTrafficLightHover()   // app mode: hide close/min/zoom until hovered
    }

    private func chromeButton(_ symbol: String, _ tip: String, _ action: Selector) -> NSButton {
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
        let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let btn = NSButton(image: img?.withSymbolConfiguration(cfg) ?? NSImage(),
                           target: self, action: action)
        btn.isBordered = false
        btn.bezelStyle = .regularSquare
        btn.contentTintColor = .secondaryLabelColor
        btn.toolTip = tip
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.widthAnchor.constraint(equalToConstant: 26).isActive = true
        btn.heightAnchor.constraint(equalToConstant: 26).isActive = true
        return btn
    }

    // MARK: - Rail

    private func rebuildRail() {
        railStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        railItems.removeAll()

        rebuildWorkspaceBar()

        // Members of boards are hidden from the top-level rail.
        let memberSet = Set(apps.filter { $0.isBoard }.flatMap { $0.memberIDs })

        for app in apps where !memberSet.contains(app.id) {
            let memberApps = app.isBoard ? app.memberIDs.compactMap { id in apps.first { $0.id == id } } : []
            let item = RailItemView(app: app, tile: iconSize.tile, memberApps: memberApps)
            item.isSelected = (app.id == currentID)
            item.isPaused = paused.contains(app.id)
            item.isMuted = muted.contains(app.id)
            item.keepActive = keepAlive.contains(app.id)
            if Badges.enabled {
                // Restore last-known count (boards fold in their members').
                item.badgeCount = app.isBoard
                    ? app.memberIDs.reduce(0) { $0 + (badgeCounts[$1] ?? 0) }
                    : (badgeCounts[app.id] ?? 0)
            }
            item.isIsolated = app.usesIsolatedSession
            item.onClick = { [weak self] in self?.select(app) }
            item.onPauseToggle = { [weak self] in self?.togglePause(app) }
            item.onMuteToggle = { [weak self] in self?.toggleMuteForApp(app.id) }
            item.onPip = { [weak self] in self?.pipApp(app.id) }
            item.onGoHome = { [weak self] in self?.goHomeApp(app.id) }
            item.onSetHome = { [weak self] in self?.setHomeApp(app.id) }
            item.onRemove = { [weak self] in self?.remove(app) }
            item.onRename = { [weak self] in self?.renameBoard(app.id) }
            item.onSplit = { [weak self] in self?.dissolveBoard(app.id) }
            item.onDragBegan = { [weak self] v in self?.beginRailDrag(v) }
            item.onToggleIsolation = { [weak self] in self?.toggleIsolation(app) }
            item.onContextCard = { [weak self, weak item] in if let item { self?.showContextCard(for: item) } }
            item.translatesAutoresizingMaskIntoConstraints = false
            item.widthAnchor.constraint(equalToConstant: railCardWidth).isActive = true
            item.heightAnchor.constraint(equalToConstant: iconSize.itemHeight).isActive = true
            railStack.addArrangedSubview(item)
            railItems[app.id] = item
        }

        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        railStack.addArrangedSubview(spacer)
        spacer.heightAnchor.constraint(equalToConstant: 8).isActive = true

        railStack.addArrangedSubview(railSymbolButton("plus", "Add app", #selector(presentAddApp)))
        railStack.addArrangedSubview(railSymbolButton("ellipsis", "Menu", #selector(showMenu(_:))))

        // The auto-close dot lives pinned at the bottom of the rail (built once in
        // buildChrome); just keep its state in sync on every rail rebuild.
        autoCloseDot?.isOn = autoCloseEnabled
        DispatchQueue.main.async { [weak self] in self?.positionSelectionGlass() }
    }

    // MARK: - Workspaces (top-level, Rambox-style)

    private var contextWSIndex = 0

    /// Rebuild the horizontal workspace header. Shown only when there's more than
    /// one workspace or the user is Pro (so the bar isn't clutter for free users
    /// on the default single workspace).
    private func rebuildWorkspaceBar() {
        workspaceBar.arrangedSubviews.forEach { $0.removeFromSuperview() }
        // The bar is always present now: it carries the workspace tabs, the controls
        // cluster, and — for Free users — a persistent upgrade nudge.
        workspaceBar.isHidden = false
        workspaceBarHeight.constant = 52

        // Workspace tabs, directly in the bar (the ContentWrapper already stops
        // content from ever resizing the window, so no scroll/clip hacks needed).
        wsTabs.removeAll()
        pruneGroups()
        // Render plan: grouped workspaces cluster under a collapsible header at the
        // group's first appearance; ungrouped ones render as standalone tabs.
        var emitted = Set<UUID>()
        for (i, ws) in workspaces.enumerated() {
            if let gid = ws.groupID, let g = groups.first(where: { $0.id == gid }) {
                if emitted.contains(gid) { continue }
                emitted.insert(gid)
                let members = workspaces.indices.filter { workspaces[$0].groupID == gid }
                let nm = g.name.trimmingCharacters(in: .whitespaces)
                // No member count — just the group name (icon-only when unnamed).
                let txt = nm
                var symbol: String?; var emoji: String?
                if let ic = g.icon { if ic.hasPrefix("sf:") { symbol = String(ic.dropFirst(3)) } else { emoji = ic } }
                let chip = WorkspaceGroupChip(symbol: symbol, emoji: emoji, text: txt,
                                              tint: g.colorHex.flatMap { NSColor(lpHex: $0) })
                chip.groupID = gid
                chip.toolTip = (g.collapsed ? "Expand" : "Collapse") + " · right-click for options"
                chip.onClick = { [weak self] in self?.toggleGroupCollapse(gid) }
                chip.onContext = { [weak self, weak chip] in
                    guard let self, let chip else { return }
                    self.contextGroupID = gid
                    self.presentGroupMenu(for: chip)
                }
                workspaceBar.addArrangedSubview(chip)
                // Always add the member tabs; collapse just HIDES them (the stack gives
                // them zero width) so expanding/collapsing can animate smoothly without
                // rebuilding the whole bar (which caused the jump).
                for m in members {
                    let t = makeWorkspaceTab(m); t.isHidden = g.collapsed
                    workspaceBar.addArrangedSubview(t); wsTabs.append(t)
                }
                // A discreet end-of-group dot after the last member (when expanded).
                let dot = GroupEndDot(); dot.groupID = gid; dot.isHidden = g.collapsed
                workspaceBar.addArrangedSubview(dot)
            } else {
                let t = makeWorkspaceTab(i); workspaceBar.addArrangedSubview(t); wsTabs.append(t)
            }
        }
        // "+" after the tabs — with breathing room so it isn't glued to the last
        // tab or a group's end-dot. Apply the gap AFTER the last element (which may
        // be an end-dot), so the dot hugs its group and "+" stays clear of it.
        let add = WorkspaceChip(title: "+", target: self, action: #selector(addWorkspaceClicked))
        add.isBordered = false
        add.font = .systemFont(ofSize: 17, weight: .light)
        add.contentTintColor = .tertiaryLabelColor
        add.toolTip = "New workspace"
        // Breathing room before "+" — but only if the last item is a tab; a group
        // end-dot already carries its own right margin, so don't double it.
        if let beforeAdd = workspaceBar.arrangedSubviews.last, !(beforeAdd is GroupEndDot) {
            workspaceBar.setCustomSpacing(16, after: beforeAdd)
        }
        workspaceBar.addArrangedSubview(add)

        // Trailing spacer keeps the tabs left-aligned, controls at right.
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        workspaceBar.addArrangedSubview(spacer)

        // Persistent, prominent nudge for non-payers — literally "Faut payer".
        if !Entitlement.isPro {
            let pay = NSButton(title: "Faut payer", target: self, action: #selector(nudgePayClicked))
            pay.isBordered = false
            pay.wantsLayer = true
            pay.attributedTitle = NSAttributedString(string: "Faut payer", attributes: [
                .foregroundColor: NSColor.onBrand,   // brand is WHITE in dark monochrome — hard white vanished
                .font: NSFont.systemFont(ofSize: 11, weight: .bold),
            ])
            pay.layer?.cornerRadius = 11
            pay.layer?.cornerCurve = .continuous
            pay.contentTintColor = .onBrand
            pay.toolTip = "Free plan — upgrade to unlock everything"
            pay.translatesAutoresizingMaskIntoConstraints = false
            pay.heightAnchor.constraint(equalToConstant: 22).isActive = true
            pay.widthAnchor.constraint(greaterThanOrEqualToConstant: 88).isActive = true
            workspaceBar.addArrangedSubview(pay)
            // Resolve brand AFTER mounting, with the panel's (possibly forced) appearance —
            // a system-resolved .cgColor here painted the wrong brand under the label.
            pay.effectiveAppearance.performAsCurrentDrawingAppearance {
                pay.layer?.backgroundColor = NSColor.brand.cgColor
            }
            workspaceBar.setCustomSpacing(10, after: pay)
        }

        // Update indicator — only shown when Sparkle has found a new version. Blue +
        // pulsing; click to download & install. Always visible (even when collapsed).
        if Updater.shared.updateAvailable {
            let upBtn = NSButton(image: NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: "Update available") ?? NSImage(),
                                 target: self, action: #selector(updateButtonClicked))
            upBtn.isBordered = false
            upBtn.contentTintColor = .controlAccentColor
            upBtn.toolTip = "Update available" + (Updater.shared.latestVersion.map { " (v\($0)) — click to install" } ?? " — click to install")
            workspaceBar.addArrangedSubview(upBtn)
        }

        // The collapsible cluster of toggles. Hidden behind the dot to cut clutter.
        if !controlsCollapsed {
            // Quick toggles: Auto-PiP, and where clicked links open.
            let pipBtn = NSButton(image: autoPiPImage(), target: self, action: #selector(toggleAutoPiPClicked(_:)))
            pipBtn.isBordered = false
            pipBtn.contentTintColor = SlideOverController.autoPiPEnabled ? .controlAccentColor : .secondaryLabelColor
            pipBtn.toolTip = autoPiPTooltip()
            workspaceBar.addArrangedSubview(pipBtn)

            let linkBtn = NSButton(image: openLinksImage(), target: self, action: #selector(toggleOpenLinksClicked(_:)))
            linkBtn.isBordered = false
            linkBtn.contentTintColor = openLinksInBrowser ? .controlAccentColor : .secondaryLabelColor
            linkBtn.toolTip = openLinksTooltip()
            workspaceBar.addArrangedSubview(linkBtn)

            let headerBtn = NSButton(image: appHeadersImage(), target: self, action: #selector(toggleAppHeadersClicked(_:)))
            headerBtn.isBordered = false
            headerBtn.contentTintColor = hideAppHeaders ? .controlAccentColor : .secondaryLabelColor
            headerBtn.toolTip = appHeadersTooltip()
            workspaceBar.addArrangedSubview(headerBtn)

            // Moon = sleep EVERY workspace (every app + group) at once to free all RAM.
            let asleep = allWorkspacesAsleep
            let moonBtn = NSButton(image: NSImage(systemSymbolName: asleep ? "moon.fill" : "moon", accessibilityDescription: "Sleep all") ?? NSImage(),
                                   target: self, action: #selector(toggleSleepAllClicked(_:)))
            moonBtn.isBordered = false
            moonBtn.contentTintColor = asleep ? .controlAccentColor : .secondaryLabelColor
            moonBtn.toolTip = asleep ? "Wake all workspaces" : "Sleep all workspaces & groups (free RAM)"
            workspaceBar.addArrangedSubview(moonBtn)

            // Chrome-format extensions (WebExtensions, native — no Chromium). macOS 15.4+.
            if #available(macOS 15.4, *) {
                let extBtn = NSButton(image: NSImage(systemSymbolName: "puzzlepiece.extension.fill", accessibilityDescription: "Extensions")
                                      ?? NSImage(systemSymbolName: "puzzlepiece.fill", accessibilityDescription: "Extensions") ?? NSImage(),
                                      target: self, action: #selector(extensionsButtonClicked(_:)))
                extBtn.isBordered = false
                extBtn.contentTintColor = ExtensionManager.shared.installed().isEmpty ? .secondaryLabelColor : .controlAccentColor
                extBtn.toolTip = "Browser extensions"
                workspaceBar.addArrangedSubview(extBtn)
                ExtensionManager.shared.popupAnchor = extBtn
            }

            // …and the macOS full-screen toggle (own Space, hides the menu bar).
            let nativeBtn = NSButton(image: NSImage(systemSymbolName: "arrow.up.left.and.arrow.down.right", accessibilityDescription: "Full screen") ?? NSImage(),
                                     target: self, action: #selector(nativeFullScreenClicked))
            nativeBtn.isBordered = false
            nativeBtn.contentTintColor = .secondaryLabelColor
            nativeBtn.toolTip = "Full screen (⌃⌘F)"
            workspaceBar.addArrangedSubview(nativeBtn)
        }

        // The dot: collapse / reveal the controls cluster. Always at the far right.
        let dotBtn = NSButton(image: NSImage(systemSymbolName: controlsCollapsed ? "chevron.compact.left" : "chevron.compact.right",
                                             accessibilityDescription: "Toggle controls") ?? NSImage(),
                              target: self, action: #selector(toggleControlsCollapsed))
        dotBtn.isBordered = false
        dotBtn.contentTintColor = .tertiaryLabelColor
        dotBtn.toolTip = controlsCollapsed ? "Show controls" : "Hide controls"
        workspaceBar.addArrangedSubview(dotBtn)

        // …with a little breathing room from the right edge.
        let pad = NSView()
        pad.translatesAutoresizingMaskIntoConstraints = false
        pad.widthAnchor.constraint(equalToConstant: 6).isActive = true
        workspaceBar.addArrangedSubview(pad)

        // FINAL pass, now that EVERY element ("+", controls, …) is in place: a group's
        // end-dot shows ONLY when its true next sibling is a VISIBLE ungrouped workspace
        // tab. Next is the "+", a control, another group, or nothing → hide it. (Run last
        // because the dot's real neighbour isn't known until the whole bar is built.)
        let finalViews = workspaceBar.arrangedSubviews
        for (idx, v) in finalViews.enumerated() {
            guard let dot = v as? GroupEndDot else { continue }
            let collapsed = groups.first(where: { $0.id == dot.groupID })?.collapsed ?? false
            let next = idx + 1 < finalViews.count ? finalViews[idx + 1] : nil
            let nextIsVisibleTab = (next as? WorkspaceTab)?.isHidden == false
            dot.isHidden = collapsed || !nextIsVisibleTab
        }
    }

    private var controlsCollapsed: Bool {
        get { UserDefaults.standard.bool(forKey: "liquidpad.controls_collapsed") }
        set { UserDefaults.standard.set(newValue, forKey: "liquidpad.controls_collapsed") }
    }
    @objc private func toggleControlsCollapsed() { controlsCollapsed.toggle(); rebuildWorkspaceBar() }
    @objc private func updateButtonClicked() { Updater.shared.checkForUpdates() }

    @objc private func nativeFullScreenClicked() { toggleNativeFullScreen() }

    // MARK: Top-bar quick toggles (Auto-PiP, where links open)
    private func autoPiPImage() -> NSImage {
        NSImage(systemSymbolName: SlideOverController.autoPiPEnabled ? "pip.fill" : "pip",
                accessibilityDescription: "Auto Picture-in-Picture") ?? NSImage()
    }
    private func autoPiPTooltip() -> String {
        "Auto Picture-in-Picture on close: " + (SlideOverController.autoPiPEnabled ? "on" : "off")
    }
    @objc private func toggleAutoPiPClicked(_ sender: NSButton) {
        let on = !SlideOverController.autoPiPEnabled
        UserDefaults.standard.set(on, forKey: SlideOverController.autoPiPKey)
        sender.image = autoPiPImage()
        sender.contentTintColor = on ? .controlAccentColor : .secondaryLabelColor
        sender.toolTip = autoPiPTooltip()
    }
    private func openLinksImage() -> NSImage {
        NSImage(systemSymbolName: openLinksInBrowser ? "safari" : "macwindow",
                accessibilityDescription: "Where links open") ?? NSImage()
    }
    private func openLinksTooltip() -> String {
        openLinksInBrowser ? "Links open in your default browser (click to keep them in LiquidPad)"
                           : "Links open inside LiquidPad (click to use your default browser)"
    }
    @objc private func toggleOpenLinksClicked(_ sender: NSButton) {
        let on = !openLinksInBrowser
        UserDefaults.standard.set(on, forKey: "liquidpad.openLinksInBrowser")
        sender.image = openLinksImage()
        sender.contentTintColor = on ? .controlAccentColor : .secondaryLabelColor
        sender.toolTip = openLinksTooltip()
    }
    private func appHeadersImage() -> NSImage {
        NSImage(systemSymbolName: hideAppHeaders ? "rectangle" : "rectangle.topthird.inset.filled",
                accessibilityDescription: "App headers") ?? NSImage()
    }
    private func appHeadersTooltip() -> String { hideAppHeaders ? "Show app headers" : "Hide app headers" }
    @objc private func toggleAppHeadersClicked(_ sender: NSButton) {
        let hide = !hideAppHeaders
        UserDefaults.standard.set(hide, forKey: "liquidpad.hideAppHeaders")
        sender.image = appHeadersImage()
        sender.contentTintColor = hide ? .controlAccentColor : .secondaryLabelColor
        sender.toolTip = appHeadersTooltip()
        rebuildCurrentBoard()
    }
    /// Rebuild the active board so an app-header visibility change takes effect.
    private func rebuildCurrentBoard() {
        guard let id = currentID, let app = apps.first(where: { $0.id == id }), app.isBoard else { return }
        currentBoardSignature = []
        select(app)
    }

    /// True macOS full-screen: the panel takes its own Space and hides the menu
    /// bar (the standard green-button behaviour), via the window's native toggle.
    private var inNativeFullScreen = false
    /// Window-collection recipes. Overlay = appear on the active Space (incl. a
    /// full-screen app's) and float over full-screen windows, never switching you
    /// away. Native-FS = the panel takes its own full-screen Space (mutually
    /// exclusive with `.canJoinAllSpaces`).
    static let overlayBehavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    static let nativeFSBehavior: NSWindow.CollectionBehavior = [.fullScreenPrimary, .fullScreenAuxiliary]

    func toggleNativeFullScreen() {
        if !isVisible { show() }
        autoHideOnResignKey = false               // never auto-hide while full-screen
        // Becoming a full-screen-PRIMARY window requires dropping canJoinAllSpaces.
        panel.collectionBehavior = Self.nativeFSBehavior
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.toggleFullScreen(nil)
    }

    @objc private func fullScreenButtonClicked() { toggleFullScreen() }
    private var inFullScreen: Bool { preFullScreenFrame != nil }

    @objc private func workspaceChipClicked(_ sender: NSButton) { switchWorkspace(to: sender.tag) }
    @objc private func addWorkspaceClicked() { addWorkspace() }

    @objc private func nudgePayClicked() {
        Entitlement.promptUpgrade("Faut payer 🙂 — upgrade to unlock unlimited apps, workspaces & boards")
    }

    private func presentWorkspaceMenu(for view: NSView) {
        let menu = NSMenu()
        let rename = menu.addItem(withTitle: "Rename…", action: #selector(renameWSAction), keyEquivalent: "")
        rename.target = self

        // Icon: a little emoji before the name.
        let iconItem = menu.addItem(withTitle: "Icon", action: nil, keyEquivalent: "")
        let iconMenu = NSMenu()
        let curIcon = workspaces.indices.contains(contextWSIndex) ? workspaces[contextWSIndex].icon : nil
        for e in ["🌙","⭐️","✨","🔥","🚀","💼","🎨","🧠","❤️","🌊","⚡️","🎯","🦊","🍀","🌸","🛠️"] {
            let it = iconMenu.addItem(withTitle: e, action: #selector(pickWorkspaceIcon(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = e; it.state = (e == curIcon) ? .on : .off
        }
        iconMenu.addItem(.separator())
        let noIcon = iconMenu.addItem(withTitle: "No icon", action: #selector(pickWorkspaceIcon(_:)), keyEquivalent: "")
        noIcon.target = self; noIcon.representedObject = ""
        iconItem.submenu = iconMenu

        // Notification sound submenu — pick (and hear) this workspace's sound.
        let soundItem = menu.addItem(withTitle: "Notification sound", action: nil, keyEquivalent: "")
        let soundMenu = NSMenu()
        let current = workspaces.indices.contains(contextWSIndex)
            ? (workspaces[contextWSIndex].sound ?? NotificationSounds.defaultSound(for: contextWSIndex))
            : (NotificationSounds.soft.first ?? "Default")
        for name in NotificationSounds.soft {
            let it = soundMenu.addItem(withTitle: name, action: #selector(pickWorkspaceSound(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = name
            it.state = (name == current) ? .on : .off
        }
        soundItem.submenu = soundMenu

        // Do Not Disturb: silence this workspace's notifications.
        menu.addItem(.separator())
        let dnd = menu.addItem(withTitle: "Do Not Disturb", action: #selector(toggleWorkspaceDND), keyEquivalent: "")
        dnd.target = self
        dnd.state = (workspaces.indices.contains(contextWSIndex) && (workspaces[contextWSIndex].dnd ?? false)) ? .on : .off

        // Separate session (Chrome-profile style): own logins for this workspace.
        menu.addItem(.separator())
        let sep = menu.addItem(withTitle: "Separate session (own logins)", action: #selector(toggleWorkspaceProfile), keyEquivalent: "")
        sep.target = self
        sep.state = (workspaces.indices.contains(contextWSIndex) && workspaces[contextWSIndex].profileID != nil) ? .on : .off

        // Custom keyboard shortcut: jump straight to this workspace while LiquidPad is focused.
        menu.addItem(.separator())
        let curSC = workspaces.indices.contains(contextWSIndex) ? workspaces[contextWSIndex].shortcut : nil
        let scItem = menu.addItem(withTitle: curSC != nil ? "Change shortcut  (\(curSC!.display))…" : "Assign keyboard shortcut…",
                                  action: #selector(assignWorkspaceShortcut), keyEquivalent: "")
        scItem.target = self
        if curSC != nil {
            let clr = menu.addItem(withTitle: "Clear shortcut", action: #selector(clearWorkspaceShortcut), keyEquivalent: "")
            clr.target = self
        }

        // Sleep: unload this whole workspace to free RAM (stays visible, dimmed).
        menu.addItem(.separator())
        let sleeping = workspaces.indices.contains(contextWSIndex) && (workspaces[contextWSIndex].isInactive ?? false)
        let zzz = menu.addItem(withTitle: sleeping ? "Wake up workspace" : "Sleep (free RAM)",
                               action: #selector(toggleWorkspaceInactive), keyEquivalent: "")
        zzz.target = self

        // Remove from its group (drag a tab onto another to form a group).
        if workspaces.indices.contains(contextWSIndex), workspaces[contextWSIndex].groupID != nil {
            menu.addItem(.separator())
            let rm = menu.addItem(withTitle: "Remove from group", action: #selector(removeFromGroupAction), keyEquivalent: "")
            rm.target = self
        }

        if workspaces.count > 1 {
            menu.addItem(.separator())
            let del = menu.addItem(withTitle: "Delete workspace", action: #selector(deleteWSAction), keyEquivalent: "")
            del.target = self
        }
        NSMenu.popUpContextMenu(menu, with: NSApp.currentEvent ?? NSEvent(), for: view)
    }
    @objc private func renameWSAction() { renameWorkspace(contextWSIndex) }

    @objc private func assignWorkspaceShortcut() {
        guard workspaces.indices.contains(contextWSIndex) else { return }
        let idx = contextWSIndex
        let alert = NSAlert()
        alert.messageText = "Workspace shortcut"
        alert.informativeText = "Click the button, then press a key combo (with ⌘/⌥/⌃/⇧). While LiquidPad is focused, that combo jumps straight to “\(workspaces[idx].name)”."
        let placeholder = Shortcut(keyCode: 0, modifiers: 0, display: workspaces[idx].shortcut?.display ?? "Click, then press keys")
        let rec = ShortcutRecorderButton(shortcut: placeholder)
        var captured = workspaces[idx].shortcut
        rec.onCapture = { sc in captured = sc }
        alert.accessoryView = rec
        alert.addButton(withTitle: "Save"); alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn, let sc = captured, sc.keyCode != 0 {
            workspaces[idx].shortcut = sc
            WorkspacesStore.save(workspaces)
            rebuildWorkspaceBar()
        }
    }
    @objc private func clearWorkspaceShortcut() {
        guard workspaces.indices.contains(contextWSIndex) else { return }
        workspaces[contextWSIndex].shortcut = nil
        WorkspacesStore.save(workspaces)
        rebuildWorkspaceBar()
    }

    /// Index of a workspace whose custom shortcut matches this key event, or nil.
    private func workspaceForShortcut(_ e: NSEvent) -> Int? {
        let mods = ShortcutRecorderButton.carbonModifiers(e.modifierFlags)
        guard mods != 0 else { return nil }
        return workspaces.firstIndex { ws in
            guard let sc = ws.shortcut else { return false }
            return sc.keyCode == UInt32(e.keyCode) && sc.modifiers == mods
        }
    }

    @objc private func pickWorkspaceIcon(_ sender: NSMenuItem) {
        guard workspaces.indices.contains(contextWSIndex) else { return }
        let e = sender.representedObject as? String ?? ""
        workspaces[contextWSIndex].icon = e.isEmpty ? nil : e
        WorkspacesStore.save(workspaces)
        rebuildWorkspaceBar()
    }
    @objc private func deleteWSAction() { deleteWorkspace(contextWSIndex) }

    /// Toggle a workspace's private session. Turning it on makes its apps log in
    /// fresh (separate from other workspaces); off shares the global session.
    @objc private func toggleWorkspaceProfile() {
        guard workspaces.indices.contains(contextWSIndex) else { return }
        let on = workspaces[contextWSIndex].profileID != nil
        let alert = NSAlert()
        alert.messageText = on ? "Use the shared session?" : "Give this workspace its own session?"
        alert.informativeText = on
            ? "Its apps will share logins with other shared workspaces again."
            : "Apps in this workspace will sign in separately — like a fresh browser profile — so the same service can be a different account here."
        alert.addButton(withTitle: on ? "Use shared" : "Separate session")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        workspaces[contextWSIndex].profileID = on ? nil : UUID()
        WorkspacesStore.save(workspaces)
        // Drop this workspace's loaded web views so they recreate with the new store.
        for app in workspaces[contextWSIndex].apps {
            webViews[app.id]?.removeFromSuperview(); webViews[app.id] = nil
        }
        if contextWSIndex == activeWS { reloadActiveWorkspace() }
    }
    @objc private func pickWorkspaceSound(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, workspaces.indices.contains(contextWSIndex) else { return }
        workspaces[contextWSIndex].sound = name
        WorkspacesStore.save(workspaces)
        NotificationSounds.play(name)        // immediate preview
    }

    private func makeWorkspaceTab(_ i: Int) -> WorkspaceTab {
        let ws = workspaces[i]
        let locked = isWorkspaceLocked(i)
        let tab = WorkspaceTab(title: (locked ? "🔒 " : "") + (ws.icon.map { "\($0) " } ?? "") + ws.name, active: i == activeWS)
        if locked { tab.alphaValue = 0.4 }
        tab.index = i
        tab.dnd = ws.dnd ?? false
        tab.isInactive = ws.isInactive ?? false
        tab.toolTip = locked
            ? "Locked — Free plan allows \(Entitlement.freeWorkspaceLimit) workspaces. Re-subscribe to use this one."
            : (ws.isInactive ?? false ? "Sleeping (click to wake) · " : "")
                + (ws.dnd ?? false ? "Do Not Disturb · " : "") + "Switch (⌘\(i + 1)) · drag to reorder or group"
        tab.onClick = { [weak self] in self?.switchWorkspace(to: i) }
        tab.onDragMove = { [weak self] x in self?.updateGroupDragHighlight(draggedIndex: i, cursorX: x) }
        tab.onDrop = { [weak self] x in self?.commitWorkspaceDrag(i, cursorX: x) }
        tab.onGroupWith = { [weak self] target in self?.groupWorkspace(i, into: target) }
        tab.canCreateGroupWith = { [weak self] idx in
            guard let self, self.workspaces.indices.contains(idx) else { return false }
            return self.workspaces[idx].groupID == nil   // dwell only over ungrouped tabs (create a group)
        }
        tab.onContext = { [weak self, weak tab] in
            guard let self, let tab else { return }
            self.contextWSIndex = i
            self.presentWorkspaceMenu(for: tab)
        }
        return tab
    }

    /// Drop a dragged workspace onto another → group them (or join the target's group).
    private func groupWorkspace(_ dragIndex: Int, into targetIndex: Int) {
        guard workspaces.indices.contains(dragIndex), workspaces.indices.contains(targetIndex),
              dragIndex != targetIndex else { rebuildWorkspaceBar(); return }
        let gid: UUID
        if let existing = workspaces[targetIndex].groupID, groups.contains(where: { $0.id == existing }) {
            gid = existing
        } else {
            let g = WorkspaceGroup(name: "Group")
            groups.append(g); gid = g.id
            workspaces[targetIndex].groupID = gid
        }
        let name = workspaces[dragIndex].name
        workspaces[dragIndex].groupID = gid
        WorkspacesStore.save(workspaces); WorkspaceGroupsStore.save(groups)
        rebuildWorkspaceBar()
        showHUD("Grouped “\(name)”")
    }

    /// Each existing group's horizontal span (window coords) = its header chip + its
    /// member tabs, EXCLUDING the tab currently being dragged.
    private func groupSpans(excluding draggedIndex: Int) -> [UUID: (minX: CGFloat, maxX: CGFloat)] {
        var spans: [UUID: (minX: CGFloat, maxX: CGFloat)] = [:]
        func extend(_ gid: UUID, _ f: NSRect) {
            var s = spans[gid] ?? (f.minX, f.maxX)
            s.minX = min(s.minX, f.minX); s.maxX = max(s.maxX, f.maxX); spans[gid] = s
        }
        for v in workspaceBar.arrangedSubviews {
            let f = v.convert(v.bounds, to: nil)
            if let chip = v as? WorkspaceGroupChip { extend(chip.groupID, f) }
            else if let tab = v as? WorkspaceTab, !tab.isHidden, tab.index != draggedIndex,
                    workspaces.indices.contains(tab.index), let gid = workspaces[tab.index].groupID { extend(gid, f) }
        }
        return spans
    }
    private func groupIDAt(cursorX x: CGFloat, excluding draggedIndex: Int) -> UUID? {
        groupSpans(excluding: draggedIndex).first { x >= $0.value.minX - 8 && x <= $0.value.maxX + 8 }?.key
    }
    private func updateGroupDragHighlight(draggedIndex: Int, cursorX x: CGFloat) {
        let target = groupIDAt(cursorX: x, excluding: draggedIndex)
        for v in workspaceBar.arrangedSubviews {
            (v as? WorkspaceGroupChip).map { $0.isDropTarget = ($0.groupID == target) }
        }
    }
    private func clearGroupDragHighlight() {
        for v in workspaceBar.arrangedSubviews { (v as? WorkspaceGroupChip)?.isDropTarget = false }
    }

    /// Position-based drop: a workspace joins the group whose span it was dropped in
    /// (placed among its members by position), or leaves all groups if dropped outside
    /// any span. Reorders by the live tab order, keeping each group contiguous.
    private func commitWorkspaceDrag(_ draggedIndex: Int, cursorX x: CGFloat) {
        clearGroupDragHighlight()
        guard workspaces.indices.contains(draggedIndex) else { rebuildWorkspaceBar(); return }
        let visualOrder = workspaceBar.arrangedSubviews.compactMap { ($0 as? WorkspaceTab)?.index }
        // Bail safely if a group is collapsed (not all tabs are visible to reorder).
        guard visualOrder.count == workspaces.count, Set(visualOrder) == Set(workspaces.indices) else {
            rebuildWorkspaceBar(); return
        }
        workspaces[draggedIndex].groupID = groupIDAt(cursorX: x, excluding: draggedIndex)
        var newOrder: [Workspace] = []; var emitted = Set<UUID>()
        for idx in visualOrder {
            let ws = workspaces[idx]
            if let g = ws.groupID {
                if emitted.contains(g) { continue }
                emitted.insert(g)
                for j in visualOrder where workspaces[j].groupID == g { newOrder.append(workspaces[j]) }
            } else {
                newOrder.append(ws)
            }
        }
        let activeID = workspaces.indices.contains(activeWS) ? workspaces[activeWS].id : nil
        workspaces = newOrder
        // Never leave activeWS pointing at a stale/out-of-bounds index after a reorder.
        activeWS = activeID.flatMap { id in workspaces.firstIndex { $0.id == id } }
            ?? min(max(0, activeWS), max(0, workspaces.count - 1))
        WorkspacesStore.save(workspaces); if !isSecondary { WorkspacesStore.activeIndex = activeWS }
        rebuildWorkspaceBar()   // pruneGroups (inside) dissolves a now-too-small group
    }

    private func toggleGroupCollapse(_ id: UUID) {
        guard let i = groups.firstIndex(where: { $0.id == id }) else { return }
        let collapsed = !groups[i].collapsed
        groups[i].collapsed = collapsed
        WorkspaceGroupsStore.save(groups)
        // Simple + discreet: a pure FADE in place — no width/slide animation (that's
        // what made the tabs look like they "flew in from the left"). The members
        // appear at their final spots; the layout just settles.
        let memberIdx = Set(workspaces.indices.filter { workspaces[$0].groupID == id })
        var members: [NSView] = wsTabs.filter { memberIdx.contains($0.index) }
        members += workspaceBar.arrangedSubviews.compactMap { ($0 as? GroupEndDot).flatMap { $0.groupID == id ? $0 : nil } }
        if collapsed {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.16
                members.forEach { $0.animator().alphaValue = 0 }
            }, completionHandler: { members.forEach { $0.isHidden = true; $0.alphaValue = 1 } })
        } else {
            members.forEach { $0.isHidden = false; $0.alphaValue = 0 }
            workspaceBar.layoutSubtreeIfNeeded()    // place them instantly (no flying)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                members.forEach { $0.animator().alphaValue = 1 }
            }
        }
    }

    /// Drop groups that no longer have ≥2 members; clear orphan group references.
    private func pruneGroups() {
        var changed = false
        func clearOrphans() {
            let valid = Set(groups.map { $0.id })
            for i in workspaces.indices where (workspaces[i].groupID.map { !valid.contains($0) } ?? false) {
                workspaces[i].groupID = nil; changed = true
            }
        }
        clearOrphans()
        let counts = Dictionary(grouping: workspaces.compactMap { $0.groupID }, by: { $0 }).mapValues { $0.count }
        let before = groups.count
        groups.removeAll { (counts[$0.id] ?? 0) < 2 }
        if groups.count != before { changed = true }
        clearOrphans()
        if changed { WorkspacesStore.save(workspaces); WorkspaceGroupsStore.save(groups) }
    }

    private func presentGroupMenu(for view: NSView) {
        guard let id = contextGroupID, let g = groups.first(where: { $0.id == id }) else { return }
        let menu = NSMenu()
        menu.addItem(withTitle: g.name, action: nil, keyEquivalent: "").isEnabled = false
        let rename = menu.addItem(withTitle: "Rename group…", action: #selector(renameGroupAction), keyEquivalent: ""); rename.target = self
        let iconItem = menu.addItem(withTitle: "Icon", action: nil, keyEquivalent: "")
        let iconMenu = NSMenu()
        // SF Symbols (native, royalty-free) — shown with their glyph.
        let symbols: [(String, String)] = [
            // Files & work
            ("folder.fill","Folder"), ("tray.full.fill","Tray"), ("archivebox.fill","Archive"),
            ("briefcase.fill","Work"), ("building.2.fill","Company"), ("building.columns.fill","Bank"),
            ("doc.fill","Document"), ("calendar","Calendar"), ("clock.fill","Clock"),
            // People & ideas
            ("person.fill","Person"), ("person.2.fill","Team"), ("person.3.fill","Group"),
            ("brain.head.profile","Brain"), ("lightbulb.fill","Idea"), ("graduationcap.fill","Learn"),
            // Creative
            ("paintbrush.fill","Design"), ("paintpalette.fill","Palette"), ("sparkles","Sparkles"),
            ("wand.and.stars","Magic"), ("camera.fill","Camera"), ("photo.fill","Photo"),
            ("film.fill","Film"), ("music.note","Music"), ("headphones","Headphones"), ("mic.fill","Mic"),
            // Dev & tech
            ("hammer.fill","Build"), ("wrench.and.screwdriver.fill","Tools"), ("gearshape.fill","Settings"),
            ("cpu","CPU"), ("terminal.fill","Terminal"), ("curlybraces","Code"),
            ("externaldrive.fill","Drive"), ("server.rack","Server"), ("network","Network"),
            ("globe","Globe"), ("safari.fill","Web"), ("link","Link"),
            // Business & money
            ("target","Target"), ("chart.line.uptrend.xyaxis","Growth"), ("chart.bar.fill","Stats"),
            ("chart.pie.fill","Pie"), ("dollarsign.circle.fill","Money"), ("creditcard.fill","Card"),
            ("cart.fill","Shop"), ("bag.fill","Bag"), ("gift.fill","Gift"),
            // Comms & flags
            ("message.fill","Chat"), ("envelope.fill","Mail"), ("paperplane.fill","Send"),
            ("bell.fill","Bell"), ("bookmark.fill","Bookmark"), ("tag.fill","Tag"),
            ("flag.fill","Flag"), ("star.fill","Star"), ("heart.fill","Heart"), ("crown.fill","Crown"),
            // Security
            ("lock.fill","Lock"), ("shield.fill","Shield"), ("key.fill","Key"), ("checkmark.seal.fill","Verified"),
            // Nature & life
            ("leaf.fill","Leaf"), ("drop.fill","Drop"), ("flame.fill","Flame"), ("bolt.fill","Bolt"),
            ("sun.max.fill","Sun"), ("moon.fill","Moon"), ("cloud.fill","Cloud"), ("pawprint.fill","Pet"),
            // Travel & play
            ("house.fill","Home"), ("mappin.and.ellipse","Place"), ("airplane","Travel"), ("car.fill","Car"),
            ("gamecontroller.fill","Play"), ("dice.fill","Dice"), ("puzzlepiece.fill","Puzzle"),
        ]
        let symItem = iconMenu.addItem(withTitle: "Symbol", action: nil, keyEquivalent: "")
        let symMenu = NSMenu()
        for (sym, label) in symbols {
            let it = symMenu.addItem(withTitle: label, action: #selector(pickGroupIcon(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = "sf:\(sym)"; it.state = (g.icon == "sf:\(sym)") ? .on : .off
            if let img = NSImage(systemSymbolName: sym, accessibilityDescription: nil) {
                img.isTemplate = true; img.size = NSSize(width: 15, height: 15); it.image = img
            }
        }
        symItem.submenu = symMenu
        let emoItem = iconMenu.addItem(withTitle: "Emoji", action: nil, keyEquivalent: "")
        let emoMenu = NSMenu()
        for e in ["🌙","⭐️","✨","🔥","🚀","💼","🎨","🧠","❤️","🌊","⚡️","🎯","🦊","🍀","🌸","🛠️",
                  "💡","📦","📁","🗂️","📌","🔖","🏷️","📈","💰","💳","🛒","🎁","🎵","🎧","🎬","📷",
                  "🔒","🔑","🛡️","📚","✏️","🧪","🌍","✈️","🚗","🏠","🐶","🐱","🦄","🤖","👾","💎",
                  "🌟","🔔","📅","⏰","☀️","🌈","🍎","🎮","🎲","🧩","🪄","⚽️","🏀","🎸","☕️","🍕"] {
            let it = emoMenu.addItem(withTitle: e, action: #selector(pickGroupIcon(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = e; it.state = (e == g.icon) ? .on : .off
        }
        emoItem.submenu = emoMenu
        iconMenu.addItem(.separator())
        let noIcon = iconMenu.addItem(withTitle: "No icon", action: #selector(pickGroupIcon(_:)), keyEquivalent: ""); noIcon.target = self; noIcon.representedObject = ""
        iconItem.submenu = iconMenu
        // Colour — tints the group's chip (icon, name + pill).
        let colorItem = menu.addItem(withTitle: "Color", action: nil, keyEquivalent: "")
        let colorMenu = NSMenu()
        let palette: [(String, String)] = [
            ("Indigo", "#5b5bd6"), ("Blue", "#3b82f6"), ("Teal", "#22b8b8"), ("Green", "#2eb86a"),
            ("Orange", "#ff8a21"), ("Pink", "#f24d8c"), ("Purple", "#a855f7"), ("Red", "#ef4444"),
            ("Yellow", "#eab308"),
        ]
        for (label, hex) in palette {
            let it = colorMenu.addItem(withTitle: label, action: #selector(pickGroupColor(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = hex
            it.state = (g.colorHex?.lowercased() == hex) ? .on : .off
            it.image = groupColorSwatch(hex)
        }
        colorMenu.addItem(.separator())
        let defColor = colorMenu.addItem(withTitle: "Default (white)", action: #selector(pickGroupColor(_:)), keyEquivalent: "")
        defColor.target = self; defColor.representedObject = ""; defColor.state = (g.colorHex == nil) ? .on : .off
        colorItem.submenu = colorMenu
        let coll = menu.addItem(withTitle: g.collapsed ? "Expand" : "Collapse", action: #selector(collapseGroupAction), keyEquivalent: ""); coll.target = self
        menu.addItem(.separator())
        // Sleep / wake the WHOLE group (every workspace in it), like a single tab.
        let groupMembers = workspaces.indices.filter { workspaces[$0].groupID == id }
        let allAsleep = !groupMembers.isEmpty && groupMembers.allSatisfy { workspaces[$0].isInactive ?? false }
        let zzz = menu.addItem(withTitle: allAsleep ? "Wake group" : "Sleep group (free RAM)",
                               action: #selector(toggleGroupInactive), keyEquivalent: ""); zzz.target = self
        menu.addItem(.separator())
        let ung = menu.addItem(withTitle: "Ungroup", action: #selector(ungroupAction), keyEquivalent: ""); ung.target = self
        NSMenu.popUpContextMenu(menu, with: NSApp.currentEvent ?? NSEvent(), for: view)
    }
    @objc private func renameGroupAction() {
        guard let id = contextGroupID, let i = groups.firstIndex(where: { $0.id == id }) else { return }
        let alert = NSAlert(); alert.messageText = "Rename group"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24)); field.stringValue = groups[i].name
        field.placeholderString = "Leave empty for icon-only"
        alert.accessoryView = field; alert.addButton(withTitle: "Save"); alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            // Empty name is allowed → icon-only group header.
            groups[i].name = field.stringValue.trimmingCharacters(in: .whitespaces)
            WorkspaceGroupsStore.save(groups); rebuildWorkspaceBar()
        }
    }
    @objc private func pickGroupIcon(_ sender: NSMenuItem) {
        guard let id = contextGroupID, let i = groups.firstIndex(where: { $0.id == id }) else { return }
        let e = sender.representedObject as? String ?? ""
        groups[i].icon = e.isEmpty ? nil : e
        WorkspaceGroupsStore.save(groups); rebuildWorkspaceBar()
    }
    @objc private func pickGroupColor(_ sender: NSMenuItem) {
        guard let id = contextGroupID, let i = groups.firstIndex(where: { $0.id == id }) else { return }
        let hex = sender.representedObject as? String ?? ""
        groups[i].colorHex = hex.isEmpty ? nil : hex
        WorkspaceGroupsStore.save(groups); rebuildWorkspaceBar()
    }
    /// A small rounded colour swatch for the group-colour menu.
    private func groupColorSwatch(_ hex: String) -> NSImage {
        let img = NSImage(size: NSSize(width: 14, height: 14))
        img.lockFocus()
        (NSColor(lpHex: hex) ?? .gray).setFill()
        NSBezierPath(roundedRect: NSRect(x: 1, y: 1, width: 12, height: 12), xRadius: 3.5, yRadius: 3.5).fill()
        img.unlockFocus()
        return img
    }
    @objc private func collapseGroupAction() { if let id = contextGroupID { toggleGroupCollapse(id) } }
    @objc private func ungroupAction() {
        guard let id = contextGroupID else { return }
        for i in workspaces.indices where workspaces[i].groupID == id { workspaces[i].groupID = nil }
        groups.removeAll { $0.id == id }
        WorkspacesStore.save(workspaces); WorkspaceGroupsStore.save(groups)
        rebuildWorkspaceBar()
    }
    @objc private func removeFromGroupAction() {
        guard workspaces.indices.contains(contextWSIndex) else { return }
        workspaces[contextWSIndex].groupID = nil
        WorkspacesStore.save(workspaces)
        rebuildWorkspaceBar()   // pruneGroups (inside) dissolves a now-too-small group
    }

    /// Switch to a top-level workspace (rail chip or ⌘1…⌘9).
    /// Free plan caps top-level workspaces at `freeWorkspaceLimit`; indices beyond it
    /// are locked (data preserved) until the user upgrades. Pro unlocks all.
    func isWorkspaceLocked(_ index: Int) -> Bool {
        !Entitlement.isPro && index >= Entitlement.freeWorkspaceLimit
    }

    func switchWorkspace(to index: Int) {
        guard workspaces.indices.contains(index) else { return }
        // Over-limit workspaces are LOCKED (never deleted) for a lapsed/free user —
        // block entry and prompt to re-subscribe so they clearly see why it won't open.
        if isWorkspaceLocked(index) {
            Entitlement.promptUpgrade("This workspace is locked on Free (max \(Entitlement.freeWorkspaceLimit)). Re-subscribe to use it.")
            rebuildWorkspaceBar()
            return
        }
        // Clicking a dormant workspace wakes it (its apps load again as you enter).
        if workspaces[index].isInactive == true {
            workspaces[index].isInactive = false
            WorkspacesStore.save(workspaces)
        }
        guard index != activeWS else { rebuildWorkspaceBar(); return }
        activeWS = index
        reloadActiveWorkspace()
    }

    // MARK: - Per-app & per-tab global jump shortcuts

    private var boundShortcutIDs: Set<UUID> = []
    private var boundTabShortcutKeys: Set<String> = []

    /// (Re)register every app's AND every terminal tab's optional global jump hotkey, and
    /// drop any that were removed. Primary window only — global hotkeys are app-wide singletons.
    private func rebindAppShortcuts() {
        guard !isSecondary else { return }
        let all = workspaces.flatMap { $0.apps }
        let live = Set(all.compactMap { $0.shortcut != nil ? $0.id : nil })
        for id in boundShortcutIDs where !live.contains(id) {
            HotKeyManager.shared.unbind("app.\(id.uuidString)")
        }
        boundShortcutIDs = live
        for app in all {
            guard let sc = app.shortcut else { continue }
            let id = app.id
            HotKeyManager.shared.bind("app.\(id.uuidString)", to: sc) { [weak self] in
                NSApp.activate(ignoringOtherApps: true)   // come forward even from another macOS app
                self?.focusApp(id, animated: false)        // direct switch, no slide-in animation
            }
        }

        // Per-terminal-tab shortcuts (stored independently so we needn't mount every terminal).
        let tabs = TermTabShortcutStore.all()
        func tabKey(_ t: TermTabShortcut) -> String { "tabsc.\(t.appID.uuidString).\(t.name)" }
        let liveTabKeys = Set(tabs.map(tabKey))
        for key in boundTabShortcutKeys where !liveTabKeys.contains(key) {
            HotKeyManager.shared.unbind(key)
        }
        boundTabShortcutKeys = liveTabKeys
        for t in tabs {
            let appID = t.appID, name = t.name
            HotKeyManager.shared.bind(tabKey(t), to: t.shortcut) { [weak self] in
                NSApp.activate(ignoringOtherApps: true)
                self?.focusTab(appID, name)
            }
        }
    }

    /// Jump to a specific terminal TAB: reveal its tool (mounting/restoring it if needed),
    /// then select that tab by name and re-run its command if the session has stopped.
    private func focusTab(_ appID: UUID, _ name: String) {
        focusApp(appID, animated: false)   // direct switch, no slide-in animation
        DispatchQueue.main.async { [weak self] in
            (self?.nativeViews[appID] as? TerminalApp)?.focusTab(named: name)
        }
    }

    /// Set (or clear, when nil) an app's jump shortcut, keeping the combo unique across apps.
    private func setAppShortcut(_ id: UUID, _ sc: Shortcut?) {
        if let sc {
            for w in workspaces.indices {
                for a in workspaces[w].apps.indices where workspaces[w].apps[a].id != id
                    && workspaces[w].apps[a].shortcut == sc {
                    workspaces[w].apps[a].shortcut = nil   // steal the combo from whoever had it
                }
            }
        }
        guard let w = workspaces.firstIndex(where: { $0.apps.contains(where: { $0.id == id }) }),
              let a = workspaces[w].apps.firstIndex(where: { $0.id == id }) else { return }
        workspaces[w].apps[a].shortcut = sc
        WorkspacesStore.save(workspaces)
        rebindAppShortcuts()
        showHUD(sc != nil ? "Jump shortcut set: \(sc!.display)" : "Jump shortcut removed")
    }

    /// Record (or remove) a global shortcut that jumps straight to this app from anywhere.
    private func assignShortcut(for app: WebApp) {
        if !isVisible { show() }
        let card = GlassShortcutCard(
            title: "Jump shortcut for “\(app.name)”",
            subtitle: "Press a combo with ⌘/⌥/⌃ to jump straight here from anywhere — even from another app.",
            icon: IconLoader.shared.customIcon(app.id) ?? app.nativeKind?.icon,
            current: app.shortcut,
            onDone: { [weak self] sc in
                self?.dismissOverlay()
                if let sc, sc.modifiers != 0 { self?.setAppShortcut(app.id, sc) }
            },
            onRemove: app.shortcut == nil ? nil : { [weak self] in
                self?.dismissOverlay(); self?.setAppShortcut(app.id, nil)
            },
            onCancel: { [weak self] in self?.dismissOverlay() })
        mountOverlay(card)
    }

    /// Tapping a notification lands you on the app that sent it: switch to its
    /// workspace, reveal the panel, and select it (or the board it lives in).
    func focusApp(_ id: UUID, animated: Bool = true) {
        var targetWS: Int?
        var selectID: UUID = id
        for (i, ws) in workspaces.enumerated() {
            if ws.apps.contains(where: { $0.id == id }) { targetWS = i; selectID = id; break }
            if let board = ws.apps.first(where: { $0.isBoard && $0.memberIDs.contains(id) }) {
                targetWS = i; selectID = board.id; break       // member → open its board
            }
        }
        guard let targetWS else { show(animated: animated); return }   // app gone — just open
        if targetWS != activeWS { switchWorkspace(to: targetWS) }
        // Already on screen (including BOTH full-screen modes: native and the custom
        // expand): never call show() — it recomputes the slide-over frame and would
        // collapse full screen. Just bring the window forward (a jump shortcut can fire
        // from another app) and select in place, keeping full screen intact.
        if isVisible {
            panel.orderFrontRegardless()
            if !inNativeFullScreen { panel.makeKey() }
            if let app = apps.first(where: { $0.id == selectID }) { select(app) }
            return
        }
        show(animated: animated)
        if let app = apps.first(where: { $0.id == selectID }) { select(app) }
    }

    /// Move an app from the active workspace to another. A board moves with its
    /// members; a board member moves its whole board (so nothing is orphaned).
    private func moveAppToWorkspace(_ app: WebApp, _ target: Int) {
        guard workspaces.indices.contains(target), target != activeWS,
              workspaces.indices.contains(activeWS) else { return }
        var idsToMove: [UUID] = [app.id]
        if app.isBoard { idsToMove += app.memberIDs }
        if let board = workspaces[activeWS].apps.first(where: { $0.isBoard && $0.memberIDs.contains(app.id) }) {
            idsToMove = [board.id] + board.memberIDs       // member dragged → move the board
        }
        let moving = workspaces[activeWS].apps.filter { idsToMove.contains($0.id) }
        guard !moving.isEmpty else { return }
        workspaces[activeWS].apps.removeAll { idsToMove.contains($0.id) }
        workspaces[target].apps.append(contentsOf: moving)
        WorkspacesStore.save(workspaces)
        // Drop live views so the app reloads under the target workspace's session.
        for id in idsToMove {
            webViews[id]?.removeFromSuperview(); webViews[id] = nil
            nativeViews[id]?.removeFromSuperview(); nativeViews[id] = nil
            snapshots[id] = nil
        }
        reloadActiveWorkspace()
        showHUD("Moved “\(app.name)” → \(workspaces[target].name)")
    }

    private var pendingMoveAppID: UUID?
    /// Pop up a menu of the other workspaces to move `app` into.
    private func presentMoveToWorkspaceMenu(for app: WebApp) {
        guard workspaces.count > 1 else { return }
        pendingMoveAppID = app.id
        let menu = NSMenu()
        for (i, ws) in workspaces.enumerated() where i != activeWS {
            let it = menu.addItem(withTitle: ws.name, action: #selector(moveToWorkspaceMenu(_:)), keyEquivalent: "")
            it.target = self
            it.tag = i
        }
        let anchor: NSView = railItems[app.id] ?? railStack
        NSMenu.popUpContextMenu(menu, with: NSApp.currentEvent ?? NSEvent(), for: anchor)
    }
    @objc private func moveToWorkspaceMenu(_ sender: NSMenuItem) {
        guard let id = pendingMoveAppID, let app = apps.first(where: { $0.id == id }) else { return }
        moveAppToWorkspace(app, sender.tag)
    }

    /// After a live tab drag, re-derive the workspace order from the tabs' new
    /// positions in the bar (each tab's `index` is its original workspace index).
    /// The active workspace is tracked by id so it stays selected.
    private func commitWorkspaceReorder() {
        let order = workspaceBar.arrangedSubviews.compactMap { ($0 as? WorkspaceTab)?.index }
        guard order.count == workspaces.count, Set(order) == Set(workspaces.indices) else {
            rebuildWorkspaceBar(); return
        }
        let activeID = workspaces.indices.contains(activeWS) ? workspaces[activeWS].id : nil
        workspaces = order.map { workspaces[$0] }
        activeWS = activeID.flatMap { id in workspaces.firstIndex { $0.id == id } } ?? activeWS
        WorkspacesStore.save(workspaces)
        if !isSecondary { WorkspacesStore.activeIndex = activeWS }
        rebuildWorkspaceBar()
    }

    private func reloadActiveWorkspace() {
        if !isSecondary { WorkspacesStore.activeIndex = activeWS }
        currentBoardSignature = []
        let memberSet = Set(apps.filter { $0.isBoard }.flatMap { $0.memberIDs })
        // Reopen the app you last had open in THIS workspace; fall back to the first.
        let target = restoredAppForActiveWorkspace(memberSet: memberSet)
            ?? apps.first { !memberSet.contains($0.id) }
        currentID = target?.id
        rebuildRail()
        if let target {
            if panel.isVisible { select(target) }
        } else {
            webCard.subviews.forEach { $0.removeFromSuperview() }
            updateHeader()
        }
        preloadAll()        // pre-warm this workspace's apps in the background
    }

    private static let wsLastAppKey = "liquidpad.ws.lastapp"   // [workspaceID: appID]

    /// Record the app just selected as the active workspace's "last open" app.
    private func rememberLastApp(_ appID: UUID) {
        guard !isSecondary, workspaces.indices.contains(activeWS) else { return }
        var map = UserDefaults.standard.dictionary(forKey: Self.wsLastAppKey) as? [String: String] ?? [:]
        map[workspaces[activeWS].id.uuidString] = appID.uuidString
        UserDefaults.standard.set(map, forKey: Self.wsLastAppKey)
    }

    /// The app to reopen for the active workspace, or nil if none saved / it's gone.
    /// A saved board-member resolves to its board (the selectable top-level item).
    private func restoredAppForActiveWorkspace(memberSet: Set<UUID>) -> WebApp? {
        guard workspaces.indices.contains(activeWS),
              let map = UserDefaults.standard.dictionary(forKey: Self.wsLastAppKey) as? [String: String],
              let raw = map[workspaces[activeWS].id.uuidString],
              let id = UUID(uuidString: raw) else { return nil }
        if let app = apps.first(where: { $0.id == id && !memberSet.contains($0.id) }) { return app }
        if let board = apps.first(where: { $0.isBoard && $0.memberIDs.contains(id) }) { return board }
        return nil
    }

    func addWorkspace() {
        // Free includes up to `freeWorkspaceLimit` workspaces; Pro is unlimited.
        if !Entitlement.isPro && workspaces.count >= Entitlement.freeWorkspaceLimit {
            Entitlement.promptUpgrade("Free includes \(Entitlement.freeWorkspaceLimit) workspaces — upgrade for unlimited")
            return
        }
        // New workspaces get their own private session by default, so a new
        // client workspace starts fresh (no other client's logins).
        workspaces.append(Workspace(name: "Workspace \(workspaces.count + 1)", apps: [], profileID: UUID()))
        activeWS = workspaces.count - 1
        WorkspacesStore.save(workspaces)
        reloadActiveWorkspace()
        if panel.isVisible { presentAddApp() }
    }

    private func renameWorkspace(_ index: Int) {
        guard workspaces.indices.contains(index) else { return }
        let alert = NSAlert()
        alert.messageText = "Rename workspace"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = workspaces[index].name
        alert.accessoryView = field
        alert.addButton(withTitle: "Save"); alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            let n = field.stringValue.trimmingCharacters(in: .whitespaces)
            if !n.isEmpty { workspaces[index].name = n; WorkspacesStore.save(workspaces); rebuildRail() }
        }
    }

    private func deleteWorkspace(_ index: Int) {
        guard workspaces.count > 1, workspaces.indices.contains(index) else { return }
        let confirm = NSAlert()
        confirm.messageText = "Delete “\(workspaces[index].name)”?"
        confirm.informativeText = "Its apps are removed from LiquidPad."
        confirm.addButton(withTitle: "Delete"); confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }
        for app in workspaces[index].apps {
            webViews[app.id]?.removeFromSuperview(); webViews[app.id] = nil
            nativeViews[app.id]?.removeFromSuperview(); nativeViews[app.id] = nil
        }
        // Drop this workspace's entry from the per-workspace "last app" map so dead
        // workspace UUIDs don't accumulate in UserDefaults across create/delete cycles.
        let deadID = workspaces[index].id.uuidString
        if var map = UserDefaults.standard.dictionary(forKey: Self.wsLastAppKey) as? [String: String],
           map.removeValue(forKey: deadID) != nil {
            UserDefaults.standard.set(map, forKey: Self.wsLastAppKey)
        }
        workspaces.remove(at: index)
        if activeWS >= workspaces.count { activeWS = workspaces.count - 1 }
        else if activeWS > index { activeWS -= 1 }
        WorkspacesStore.save(workspaces)
        reloadActiveWorkspace()
    }

    /// Move the glass highlight behind the currently-selected rail icon.
    private var glassConstraints: [NSLayoutConstraint] = []
    /// Pin the selection highlight to the selected icon with Auto Layout, so it tracks
    /// the icon through every relayout — panel resize, full-screen overlay, rail
    /// rebuild — instead of holding a stale manual frame (which used to leave the
    /// glass stranded mid-rail when the panel opened over a full-screen Space).
    private func positionSelectionGlass() {
        NSLayoutConstraint.deactivate(glassConstraints); glassConstraints = []
        guard let id = currentID, let item = railItems[id], item.superview != nil else {
            selectionGlass.isHidden = true; selectionGlass.state = .inactive
            selectionFill.isHidden = true; return
        }
        let side = iconSize.tile + 12
        selectionGlass.translatesAutoresizingMaskIntoConstraints = false
        selectionFill.translatesAutoresizingMaskIntoConstraints = false
        for v in [selectionGlass, selectionFill] as [NSView] {
            glassConstraints.append(contentsOf: [
                v.widthAnchor.constraint(equalToConstant: side),
                v.heightAnchor.constraint(equalToConstant: side),
                v.centerXAnchor.constraint(equalTo: item.centerXAnchor, constant: RailItemView.iconIndent),
                v.centerYAnchor.constraint(equalTo: item.centerYAnchor),
            ])
        }
        NSLayoutConstraint.activate(glassConstraints)
        applySelectionStyle(side: side)
    }

    /// Configure the two selection layers for the chosen "Selection background" style,
    /// tinted to the current accent (monochrome → soft white).
    private func applySelectionStyle(side: CGFloat) {
        let base = Appr.accent.color ?? NSColor.white
        func cg(_ a: CGFloat) -> CGColor { base.withAlphaComponent(a).usingColorSpace(.sRGB)?.cgColor ?? base.cgColor }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        selectionHalo.frame = CGRect(x: 0, y: 0, width: side, height: side)
        selectionFill.layer?.borderWidth = 0
        selectionFill.layer?.backgroundColor = NSColor.clear.cgColor

        switch Appr.selBackground {
        case .none:
            selectionGlass.isHidden = true; selectionGlass.state = .inactive
            selectionFill.isHidden = true
        case .halo:
            selectionGlass.isHidden = false; selectionGlass.state = .active; selectionGlass.alphaValue = 0.45
            selectionFill.isHidden = false
            selectionHalo.isHidden = false
            selectionHalo.type = .radial
            selectionHalo.colors = [cg(0.22), cg(0.10), cg(0)]
            selectionHalo.locations = [0.0, 0.55, 1.0]
        case .frosted:
            selectionGlass.isHidden = false; selectionGlass.state = .active; selectionGlass.alphaValue = 1.0
            selectionFill.isHidden = true
        case .solid:
            selectionGlass.isHidden = true; selectionGlass.state = .inactive
            selectionFill.isHidden = false
            selectionHalo.isHidden = false
            selectionHalo.type = .axial
            selectionHalo.colors = [cg(0.24), cg(0.18)]
            selectionHalo.locations = [0.0, 1.0]
        case .outline:
            selectionGlass.isHidden = true; selectionGlass.state = .inactive
            selectionFill.isHidden = false
            selectionHalo.isHidden = true
            selectionFill.layer?.borderWidth = 1.5
            selectionFill.layer?.borderColor = cg(0.65)
        }
        CATransaction.commit()
    }

    private weak var autoCloseDot: AutoCloseDot?
    private weak var colorModeBtn: NSButton?   // rail light/dark toggle, above the dot

    /// Whether the panel auto-hides when it loses focus (pref `liquidpad.autohide`).
    var autoCloseEnabled: Bool {
        UserDefaults.standard.object(forKey: "liquidpad.autohide") as? Bool ?? true
    }

    @objc func toggleAutoClose() {
        let now = !autoCloseEnabled
        UserDefaults.standard.set(now, forKey: "liquidpad.autohide")
        autoCloseDot?.isOn = now
        onSettingsChanged?()
    }


    private var contextPopover: NSPopover?

    private func showContextCard(for item: RailItemView) {
        let app = item.app
        func a(_ title: String, _ symbol: String, _ destructive: Bool, _ handler: @escaping () -> Void) -> ContextAction {
            ContextAction(title: title, symbol: symbol, destructive: destructive) { [weak self] in
                self?.contextPopover?.close(); handler()
            }
        }

        var actions: [ContextAction] = []
        var subtitle = app.host
        if app.isBoard {
            subtitle = "\(app.memberIDs.count) apps · board"
            actions = [
                a("Float (always on top)", "macwindow.on.rectangle", false) { [weak self] in self?.floatApp(app.id) },
                a("Rename board", "pencil", false) { [weak self] in self?.renameBoard(app.id) },
                a("Split board", "rectangle.split.2x1", false) { [weak self] in self?.dissolveBoard(app.id) },
                vaultAction(for: app, a),
                a("Remove board", "trash", true) { [weak self] in self?.remove(app) },
            ]
        } else if app.nativeKind != nil {
            subtitle = "Built-in tool"
            actions = [
                a("Float (always on top)", "macwindow.on.rectangle", false) { [weak self] in self?.floatApp(app.id) },
            ]
            // Terminal / SSH: "Set as home" snapshots the current tabs so reopening restores
            // exactly your arrangement (your tmux/SSH tabs come back), like a web app's home.
            if app.nativeKind == .terminal || app.nativeKind == .ssh {
                actions.append(a("Set current tabs as home", "house.circle", false) { [weak self] in
                    self?.saveTerminalArrangement(app.id)
                })
                if (nativeViews[app.id] as? TerminalApp)?.hasHomeArrangement == true {
                    actions.append(a("Clear saved home", "house.slash", false) { [weak self] in
                        self?.clearTerminalArrangement(app.id)
                    })
                }
            }
            actions.append(a(app.shortcut != nil ? "Jump shortcut: \(app.shortcut!.display)" : "Set jump shortcut…",
                             "command", false) { [weak self] in self?.assignShortcut(for: app) })
            actions.append(a("Change icon…", "photo", false) { [weak self] in self?.changeIcon(app) })
            if IconLoader.shared.hasCustomIcon(app.id) {
                actions.append(a("Reset icon", "arrow.clockwise.circle", false) { [weak self] in self?.resetIcon(app) })
            }
            actions.append(vaultAction(for: app, a))
            actions.append(a("Remove", "trash", true) { [weak self] in self?.remove(app) })
        } else {
            actions = [
                a(muted.contains(app.id) ? "Unmute" : "Mute",
                  muted.contains(app.id) ? "speaker.slash" : "speaker.wave.2", false) { [weak self] in self?.toggleMuteForApp(app.id) },
                a(paused.contains(app.id) ? "Resume" : "Pause (free RAM)",
                  paused.contains(app.id) ? "play.circle" : "pause.circle", false) { [weak self] in self?.togglePause(app) },
                a(keepAlive.contains(app.id) ? "Stop keeping active" : "Keep active (calls, notifs)",
                  keepAlive.contains(app.id) ? "bolt.slash" : "bolt", false) { [weak self] in self?.toggleKeepAlive(app.id) },
                a("Picture in Picture", "pip.enter", false) { [weak self] in self?.pipApp(app.id) },
                a("Float (always on top)", "macwindow.on.rectangle", false) { [weak self] in self?.floatApp(app.id) },
                a("Duplicate (same session)", "square.on.square.dashed", false) { [weak self] in self?.duplicateAppSameSession(app) },
                a("Duplicate (separate session)", "plus.square.on.square", false) { [weak self] in self?.duplicateApp(app) },
                a("Tweaks…", "wand.and.stars", false) { [weak self] in self?.presentTweaks(app.id) },
                a(UserscriptStore.has(app.id) ? "Custom script ✓…" : "Custom script…",
                  "curlybraces", false) { [weak self] in self?.presentScriptEditor(app.id) },
                a("Change icon…", "photo", false) { [weak self] in self?.changeIcon(app) },
                a(IconLoader.shared.hasCustomIcon(app.id) ? "Reset icon" : "Refresh icon", "arrow.clockwise.circle", false) { [weak self] in self?.resetIcon(app) },
                a("Go to home page", "house", false) { [weak self] in self?.goHomeApp(app.id) },
                a("Set current page as home", "house.circle", false) { [weak self] in self?.setHomeApp(app.id) },
                a(app.usesIsolatedSession ? "Use shared login" : "Separate login (own account)",
                  "person.crop.circle.badge.checkmark", false) { [weak self] in self?.toggleIsolation(app) },
                a(app.shortcut != nil ? "Jump shortcut: \(app.shortcut!.display)" : "Set jump shortcut…",
                  "command", false) { [weak self] in self?.assignShortcut(for: app) },
                vaultAction(for: app, a),
                a("Remove", "trash", true) { [weak self] in self?.remove(app) },
            ]
        }

        // Offer moving the app to another workspace (inserted just before Remove).
        if workspaces.count > 1, !actions.isEmpty {
            let move = a("Move to workspace…", "arrow.right.square", false) { [weak self] in
                self?.presentMoveToWorkspaceMenu(for: app)
            }
            actions.insert(move, at: max(0, actions.count - 1))
        }

        let icon: NSImage? = IconLoader.shared.customIcon(app.id) ?? app.nativeKind?.icon
        let card = ContextCardView(app: app, iconImage: icon, subtitle: subtitle, actions: actions)
        if app.nativeKind == nil && !app.isBoard {
            IconLoader.shared.icon(for: app) { [weak card] img in card?.setIcon(img) }
        }
        card.frame = NSRect(x: 0, y: 0, width: 260, height: 0)
        card.layoutSubtreeIfNeeded()
        let vc = NSViewController()
        vc.view = card
        let pop = NSPopover()
        pop.contentViewController = vc
        pop.behavior = .transient
        pop.show(relativeTo: item.bounds, of: item, preferredEdge: .maxX)
        contextPopover = pop
    }

    // MARK: - Vault (per-app PIN lock)

    /// Builds the "Lock with PIN" / "Unlock" context-card row for an app, using the
    /// card's local `a(title,symbol,destructive,handler)` helper.
    private func vaultAction(for app: WebApp,
                             _ a: (String, String, Bool, @escaping () -> Void) -> ContextAction) -> ContextAction {
        if VaultStore.isLocked(app.id) {
            return a("Unlock (remove lock)", "lock.open", false) { [weak self] in self?.unlockApp(app.id) }
        }
        return a("Lock with PIN", "lock", false) { [weak self] in self?.lockApp(app.id) }
    }

    /// Lock an app. First-ever lock asks the user to set the global PIN.
    private func lockApp(_ id: UUID) {
        guard VaultStore.hasPIN else {
            presentSetPIN { [weak self] in self?.lockApp(id) }   // retry after PIN is set
            return
        }
        VaultStore.setLocked(true, id)
        vaultUnlocked.remove(id)
        // If we just locked the current app, re-select it so the overlay appears.
        if id == currentID, let app = apps.first(where: { $0.id == id }) { select(app) }
    }

    /// Remove an app's lock entirely (it stays unlocked).
    private func unlockApp(_ id: UUID) {
        VaultStore.setLocked(false, id)
        vaultUnlocked.insert(id)
        if id == currentID, let app = apps.first(where: { $0.id == id }) { select(app) }
    }

    /// Show the PIN overlay for a locked app; on correct entry, session-unlock + reselect.
    private func presentVaultUnlock(for app: WebApp) {
        let ov = PINEntryView(
            mode: .verify,
            appName: app.name,
            onComplete: { [weak self] pin in
                guard let self else { return }
                if VaultStore.verify(pin) {
                    self.vaultUnlocked.insert(app.id)
                    self.dismissOverlay()
                    self.select(app)
                } else {
                    (self.activeOverlay as? PINEntryView)?.wrong()
                }
            },
            // Closing without the PIN must NOT reveal the locked content: hide the
            // whole panel (it re-asks next time it's opened).
            onClose: { [weak self] in self?.dismissOverlay(); self?.hide() })
        mountOverlay(ov, focus: ov)
    }

    /// First-time / change set-PIN flow (enter + confirm). Calls `done` once stored.
    private func presentSetPIN(_ done: (() -> Void)? = nil) {
        let ov = PINEntryView(
            mode: .setNew,
            onComplete: { [weak self] pin in
                VaultStore.setPIN(pin)
                self?.dismissOverlay()
                done?()          // always fires, even if self was deallocated
            },
            onClose: { [weak self] in self?.dismissOverlay() })
        mountOverlay(ov, focus: ov)
    }

    /// Public entry for Settings: set or change the global PIN.
    @objc func presentSetVaultPIN() { presentSetPIN(nil) }

    private func railSymbolButton(_ symbol: String, _ tip: String, _ action: Selector) -> NSButton {
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
        let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        let btn = NSButton(image: img?.withSymbolConfiguration(cfg) ?? NSImage(),
                           target: self, action: action)
        btn.isBordered = false
        btn.bezelStyle = .regularSquare
        btn.contentTintColor = .tertiaryLabelColor
        btn.toolTip = tip
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.widthAnchor.constraint(equalToConstant: railCardWidth).isActive = true
        btn.heightAnchor.constraint(equalToConstant: 36).isActive = true
        return btn
    }

    /// Quick appearance toggle in the rail (above the auto-close dot): cycles
    /// Auto → Light → Dark. The icon reflects the current mode.
    private func colorModeButton() -> NSButton {
        let b = railSymbolButton(Appr.colorMode.railSymbol, Appr.colorMode.railTip, #selector(cycleColorMode(_:)))
        return b
    }
    @objc private func toggleFullScreenFromRail() { toggleNativeFullScreen() }
    @objc private func cycleColorMode(_ sender: NSButton) {
        let next = Appr.ColorMode(rawValue: (Appr.colorMode.rawValue + 1) % Appr.ColorMode.allCases.count) ?? .auto
        Appr.setColorMode(next)
        applyAppearance()
        // Refresh the button's own icon + tooltip to the new mode.
        let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        sender.image = NSImage(systemSymbolName: next.railSymbol, accessibilityDescription: next.railTip)?.withSymbolConfiguration(cfg)
        sender.toolTip = next.railTip
        showHUD("Appearance: \(next.label)")
    }

    // MARK: - Settings / appearance refresh

    func refreshSettings() {
        iconSize = .current
        railWidthConstraint.constant = iconSize.railWidth - Self.railInset - Self.railRightGap
        railBandConstraint?.constant = iconSize.railWidth
        // Toggling badges off should clear any drawn counts. New web views pick
        // up the injected script (or skip it) on their next creation.
        if !Badges.enabled { badgeCounts.removeAll() }
        rebuildRail()
        applyStatsVisibility()
        applyAppearance()
        for (id, wv) in webViews { wv.pageZoom = appZoom(for: id) }   // keep per-app overrides
    }

    /// Apply the live appearance/customization settings (glass material, opacity,
    /// corner radius, shadow, color mode, accent) to the running panel. Called from
    /// buildChrome and whenever Settings change. Accent retints automatically via
    /// NSColor.brand, so we just force the brand-coloured views to redraw.
    func applyAppearance() {
        glass.material = Appr.material.nsMaterial
        glass.alphaValue = glassOpacity
        glassBlur.blurRadius = Appr.blur
        selectionGlass.material = Appr.material.nsMaterial
        chromeContainer?.layer?.cornerRadius = Appr.cornerRadius
        panel.hasShadow = Appr.hasShadow
        // Color mode: pin the panel (and its overlays) to light / dark, or follow system.
        panel.appearance = Appr.colorMode.nsAppearance
        // Repaint every brand-tinted custom view (tabs, toggles, pills, nudge).
        panel.contentView?.setNeedsDisplayDeep()
        positionSelectionGlass()   // re-apply selection style + accent tint
        musicVolumeSlider?.trackFillColor = Appr.accent.color ?? .white   // accent the volume fill
        rebuildWorkspaceBar()
    }

    private func applyStatsVisibility() {
        let on = statsEnabled
        statsBar.isHidden = !on               // fully remove it, not just shrink
        statsHeightConstraint.constant = on ? 22 : 0
        panel.contentView?.layoutSubtreeIfNeeded()
        if on && isVisible { startStatsTimer() } else { stopStatsTimer() }
    }

    private func startStatsTimer() {
        stopStatsTimer()
        updateStats()
        statsTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.updateStats()
        }
    }

    private func stopStatsTimer() { statsTimer?.invalidate(); statsTimer = nil }

    private func updateStats() { statsLabel.stringValue = monitor.summary() }

    // MARK: - Music mini-player

    private static let musicHosts = ["spotify", "music.youtube", "soundcloud", "bandcamp",
                                     "music.apple", "deezer", "tidal"]
    private func isMusicHost(_ host: String) -> Bool {
        Self.musicHosts.contains { host.contains($0) }
    }

    private static let musicJS = """
    (function(){if(window.__lpMusic)return;window.__lpMusic=1;var __lm='';
    function send(){try{var md=navigator.mediaSession&&navigator.mediaSession.metadata;var m=document.querySelector('video,audio');var art='';try{if(md&&md.artwork&&md.artwork.length){art=md.artwork[md.artwork.length-1].src;}}catch(e){}
    var title=md&&md.title?md.title:'';var artist=md&&md.artist?md.artist:'';
    if(!title&&m&&!m.paused){title=(document.title||'').slice(0,90);}
    var p={title:title,artist:artist,art:art,playing:m?!m.paused:false,has:!!title};
    // Post only when something actually changed — was a full metadata postMessage + a
    // native label/image write every single second for hours while music plays.
    var k=JSON.stringify(p);if(k!==__lm){__lm=k;window.webkit.messageHandlers.lpmusic.postMessage(p);}return p.playing;}catch(e){return false;}}
    // Adaptive cadence (mirrors playReporter + the YouTube ad-skip loop): 1s while playing,
    // 5s visible-idle, and 30s once the tab is BACKGROUNDED and not playing — so a parked tab
    // stops running a DOM scan + JSON.stringify forever, letting WebKit suspend its WebContent
    // process the way Safari/Arc suspend a background tab. (mediaSession events still update the
    // bar instantly the moment playback actually starts.)
    function loop(){var pl=send();setTimeout(loop,pl?1000:(document.hidden?30000:5000));}loop();})();
    """

    /// Injected into EVERY page: reports whether it has AUDIBLE media playing so a
    /// page you've actually started keeps playing when you switch away — and is
    /// auto-kept-loaded. It catches DETACHED media elements (WhatsApp voice notes
    /// play through a `new Audio()` that's never in the DOM) by OBSERVING
    /// HTMLMediaElement.prototype.play — but non-intrusively: it calls the original
    /// play() first and returns its result untouched, then does detection later in
    /// an isolated timeout, so playback can NEVER be broken by us. (An earlier
    /// version wrapped AudioContext and ran detection inline, which broke WhatsApp
    /// voice-note playback — removed. Proven against a WKWebView probe: detached
    /// audio still plays AND is detected.)
    private static let playReporterJS = """
    (function(){if(window.__lpPlay)return;window.__lpPlay=1;
    var els=[];
    function track(m){if(!m||els.indexOf(m)>=0)return;els.push(m);
    ['play','playing','pause','ended','volumechange','emptied'].forEach(function(e){try{m.addEventListener(e,rep);}catch(_){}});}
    function audible(){try{var d=document.querySelectorAll('video,audio');for(var i=0;i<d.length;i++)track(d[i]);}catch(_){}
    var any=false;
    for(var i=els.length-1;i>=0;i--){try{var m=els[i];
    if(!m||(!m.isConnected&&!m.srcObject&&!m.currentSrc)){els.splice(i,1);continue;}
    if(m.paused||m.ended||m.muted||!(m.volume>0))continue;
    if(m.srcObject){var ts=m.srcObject.getAudioTracks?m.srcObject.getAudioTracks():[];
    if(!ts.some(function(t){return t.readyState==='live'&&t.enabled&&!t.muted;}))continue;}
    any=true;}catch(_){}}
    return any;}
    var last=null;function rep(){try{var p=audible();if(p!==last){last=p;window.webkit.messageHandlers.lpplay.postMessage({playing:p});}}catch(e){}}
    try{var P=HTMLMediaElement.prototype,op=P.play;P.play=function(){var r=op.apply(this,arguments);var self=this;try{setTimeout(function(){track(self);rep();},0);}catch(_){}return r;};}catch(e){}
    ['play','playing','pause','ended','volumechange','emptied','loadeddata'].forEach(function(e){try{document.addEventListener(e,rep,true);}catch(_){}});
    // Events fire instantly on any change; the poll is just a GC/safety net, so slow it
    // right down — 5s when nothing is tracked/playing on a visible page, and 30s once the
    // tab is BACKGROUNDED and idle — instead of waking every parked page at 1Hz forever
    // (which kept all ~60 warm WebContent processes from ever suspending → the fan spin).
    function loop(){rep();setTimeout(loop,(els.length>0||last===true)?1000:(document.hidden?30000:5000));}
    rep();setTimeout(loop,1000);})();
    """

    /// On a Chrome Web Store page, Google disables its own "Add to Chrome" button for
    /// non-Chrome browsers. Replace it with a working "Add to LiquidPad" button that
    /// installs the extension natively via our CRX path. Self-gates to the store host.
    private static let chromeStoreInstallJS = """
    (function(){
    var h=location.host;
    if(h.indexOf('chromewebstore.google.com')<0 && h.indexOf('chrome.google.com')<0) return;
    if(window.__lpStore) return; window.__lpStore=1;
    function extId(){var m=location.pathname.match(/[a-p]{32}/);return m?m[0]:null;}
    function isAdd(t){return /add to chrome|ajouter à chrome|zu chrome hinzu|añadir a chrome|aggiungi a chrome|adicionar ao chrome/i.test(t);}
    function patch(){
     if(!extId())return;
     var els=document.querySelectorAll('button,[role=button],a');
     for(var i=0;i<els.length;i++){var b=els[i];var t=(b.innerText||b.textContent||'').trim();
      if(isAdd(t)&&!b.__lp){b.__lp=1;
       b.textContent='＋ Add to LiquidPad';
       b.removeAttribute('disabled');b.disabled=false;b.setAttribute('aria-disabled','false');
       b.style.pointerEvents='auto';b.style.opacity='1';b.style.cursor='pointer';
       b.addEventListener('click',function(e){e.preventDefault();e.stopImmediatePropagation();
        var x=extId();if(!x)return;try{this.textContent='Installing…';}catch(_){}
        try{window.webkit.messageHandlers.lpextinstall.postMessage({id:x});}catch(_){}
       },true);
      }
     }
    }
    try{new MutationObserver(patch).observe(document.documentElement,{childList:true,subtree:true});}catch(e){}
    patch();setInterval(patch,1200);
    })();
    """

    /// Many web apps (Telegram, WhatsApp, Gmail attachments…) download files via a
    /// blob:/data: URL on an `<a download>` element. WebKit doesn't always turn those
    /// into a WKDownload, so the file silently never saves. Intercept the click,
    /// fetch the blob, and hand the bytes to native to write into ~/Downloads.
    private static let downloadInterceptJS = """
    (function(){if(window.__lpDL)return;window.__lpDL=1;
    var _ac=HTMLAnchorElement.prototype.click;
    // Files above this go through WebKit's native WKDownload path instead: base64ing a
    // 1 GB blob through postMessage transiently costs 4-5x its size across two processes.
    var MAX=100*1024*1024;
    function grab(a,href,name){ if(!href||!(href.indexOf('blob:')===0||href.indexOf('data:')===0))return false;
    try{fetch(href).then(function(r){return r.blob();}).then(function(b){
    if(b.size>MAX){ if(a){a.__lpN=1;try{_ac.apply(a);}catch(e){}} return; }
    var fr=new FileReader();
    fr.onload=function(){try{window.webkit.messageHandlers.lpdownload.postMessage({name:name||'',size:b.size,dataUrl:fr.result});}catch(e){}};
    fr.readAsDataURL(b);}).catch(function(){});}catch(e){}
    return true;}
    // Clicks that bubble to the document (anchors that live in the page).
    document.addEventListener('click',function(e){try{var a=e.target&&e.target.closest&&e.target.closest('a[download]');
    if(a&&!a.__lpN&&grab(a,a.getAttribute('href')||a.href||'', a.getAttribute('download')||'')){e.preventDefault();e.stopPropagation();}
    else if(a&&a.__lpN){delete a.__lpN;}}catch(_){}} ,true);
    // Programmatic clicks on DETACHED anchors — Telegram (and others) build an <a download>
    // off-DOM, set a blob: href, call a.click() and never append it, so the document
    // listener never fires. Hook .click() to catch those too.
    try{HTMLAnchorElement.prototype.click=function(){
    try{if(this.__lpN){delete this.__lpN;return _ac.apply(this,arguments);}
    if(this.hasAttribute('download')&&grab(this,this.getAttribute('href')||this.href||'', this.getAttribute('download')||''))return;}catch(e){}
    return _ac.apply(this,arguments);};}catch(e){}
    })();
    """

    /// Decode a `data:` URL (from the JS download interceptor) and write it into
    /// ~/Downloads under a sanitised, non-clashing filename.
    private func saveDataURLDownload(name rawName: String, dataUrl: String) {
        guard dataUrl.hasPrefix("data:"), let comma = dataUrl.firstIndex(of: ",") else { showHUD("Download failed"); return }
        let meta = dataUrl[dataUrl.index(dataUrl.startIndex, offsetBy: 5)..<comma]
        let payload = String(dataUrl[dataUrl.index(after: comma)...])
        let bytes: Data?
        if meta.contains("base64") {
            bytes = Data(base64Encoded: payload.replacingOccurrences(of: "\n", with: ""))
        } else {
            bytes = payload.removingPercentEncoding?.data(using: .utf8)
        }
        guard let data = bytes else { showHUD("Download failed"); return }
        // Sanitise: never let the page write outside ~/Downloads (path traversal).
        var name = (rawName as NSString).lastPathComponent
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        if name.isEmpty || name == "." || name == ".." { name = "download" }
        let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        var url = dir.appendingPathComponent(name)
        let base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"); n += 1
        }
        do {
            try data.write(to: url)
            DistributedNotificationCenter.default().post(name: NSNotification.Name("com.apple.DownloadFileFinished"), object: url.path)
            showHUD("Downloaded \(url.lastPathComponent)")
        } catch { showHUD("Download failed") }
    }

    private func musicControlJS(_ action: String) -> String {
        switch action {
        case "playpause":
            return "var m=document.querySelector('video,audio');if(m){m.paused?m.play():m.pause();}"
        case "next":
            return "var s=['[data-testid=control-button-skip-forward]','.next-button','.skipControl__next','[aria-label*=Next]','[title*=Next]'];for(var i=0;i<s.length;i++){var b=document.querySelector(s[i]);if(b){b.click();break;}}"
        default:
            return "var s=['[data-testid=control-button-skip-back]','.previous-button','.skipControl__previous','[aria-label*=Previous]','[title*=Previous]'];for(var i=0;i<s.length;i++){var b=document.querySelector(s[i]);if(b){b.click();break;}}"
        }
    }

    private func buildMusicBar(in container: NSView) {
        // Match the left rail's floating-card look exactly (same glass, radius, hairline).
        musicBar.wantsLayer = true
        musicBar.layer?.masksToBounds = true
        musicBar.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
        musicBar.layer?.cornerRadius = 18
        musicBar.layer?.cornerCurve = .continuous
        musicBar.layer?.borderWidth = 0.5
        musicBar.layer?.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        musicBar.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(musicBar)
        musicHeightConstraint = musicBar.heightAnchor.constraint(equalToConstant: 0)

        // The card now has its own border + a gap above it, so the old internal top
        // divider is redundant — keep the view (constraints) but make it invisible.
        let sep = NSBox()
        sep.boxType = .custom; sep.borderWidth = 0
        sep.fillColor = .clear
        sep.translatesAutoresizingMaskIntoConstraints = false
        musicBar.addSubview(sep)

        musicArt.wantsLayer = true
        musicArt.layer?.cornerRadius = 6
        musicArt.layer?.masksToBounds = true
        musicArt.imageScaling = .scaleProportionallyUpOrDown
        musicTitle.font = .systemFont(ofSize: 12, weight: .semibold)
        musicTitle.lineBreakMode = .byTruncatingTail
        musicArtist.font = .systemFont(ofSize: 11)
        musicArtist.textColor = .secondaryLabelColor
        musicArtist.lineBreakMode = .byTruncatingTail
        let text = NSStackView(views: [musicTitle, musicArtist])
        text.orientation = .vertical; text.alignment = .leading; text.spacing = 0

        // Clicking the cover art or the title/artist jumps to the app that's playing.
        for v in [musicArt as NSView, text] {
            v.addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(openMusicSource)))
            v.toolTip = "Open the app playing this"
        }

        // ⏮ / ⏭ (skip to previous / next TRACK) — not ⏪/⏩ fast-forward.
        let prev = musicButton("backward.end.fill", #selector(musicPrev))
        musicPlayButton = musicButton("play.fill", #selector(musicPlayPause))
        let next = musicButton("forward.end.fill", #selector(musicNext))

        // Volume: a compact slider that sets the media element's volume on the page.
        let vol = NSSlider(value: 1, minValue: 0, maxValue: 1,
                           target: self, action: #selector(musicVolumeChanged(_:)))
        vol.isContinuous = true
        vol.controlSize = .mini
        vol.translatesAutoresizingMaskIntoConstraints = false
        vol.widthAnchor.constraint(equalToConstant: 56).isActive = true
        vol.trackFillColor = Appr.accent.color ?? .white   // match the Settings accent, not system blue
        musicVolumeSlider = vol

        // Output device (Bluetooth / built-in / USB / connected AirPlay) — a menu
        // that switches the system default output. Bluetooth never shows in the
        // AirPlay picker, so this is its path.
        let output = musicButton("hifispeaker.fill", #selector(showOutputMenu(_:)))
        output.toolTip = "Audio output (Bluetooth, speakers…)"

        // Native AirPlay route picker — tap to stream audio to an AirPlay device
        // (HomePod, Apple TV, AirPlay 2 speakers). macOS' standard component.
        let airplay = AVRoutePickerView()
        airplay.isRoutePickerButtonBordered = false
        airplay.setRoutePickerButtonColor(.labelColor, for: .normal)
        airplay.translatesAutoresizingMaskIntoConstraints = false
        airplay.widthAnchor.constraint(equalToConstant: 26).isActive = true
        airplay.heightAnchor.constraint(equalToConstant: 24).isActive = true
        airplay.toolTip = "AirPlay"

        let controls = NSStackView(views: [vol, prev, musicPlayButton, next, output, airplay])
        controls.alignment = .centerY
        controls.spacing = 6

        let row = NSStackView(views: [musicArt, text, NSView(), controls])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        musicBar.addSubview(row)

        NSLayoutConstraint.activate([
            sep.topAnchor.constraint(equalTo: musicBar.topAnchor),
            sep.leadingAnchor.constraint(equalTo: musicBar.leadingAnchor),
            sep.trailingAnchor.constraint(equalTo: musicBar.trailingAnchor),
            sep.heightAnchor.constraint(equalToConstant: 1),
            musicArt.widthAnchor.constraint(equalToConstant: 38),
            musicArt.heightAnchor.constraint(equalToConstant: 38),
            row.leadingAnchor.constraint(equalTo: musicBar.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: musicBar.trailingAnchor, constant: -14),
            row.centerYAnchor.constraint(equalTo: musicBar.centerYAnchor),
        ])
    }

    private func musicButton(_ symbol: String, _ action: Selector) -> NSButton {
        let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg) ?? NSImage(), target: self, action: action)
        b.isBordered = false
        b.contentTintColor = .labelColor
        b.translatesAutoresizingMaskIntoConstraints = false
        b.widthAnchor.constraint(equalToConstant: 30).isActive = true
        b.heightAnchor.constraint(equalToConstant: 26).isActive = true
        return b
    }

    private func sendMusic(_ action: String) {
        guard let id = musicSourceID, let wv = webViews[id] else { return }
        wv.evaluateJavaScript(musicControlJS(action))
    }
    @objc private func musicPlayPause() { sendMusic("playpause") }
    @objc private func musicNext() { sendMusic("next") }
    @objc private func musicPrev() { sendMusic("prev") }

    /// Tapping the cover art / title / artist jumps to the app that's playing
    /// (switches to its workspace and selects it).
    @objc private func openMusicSource() {
        guard let id = musicSourceID else { return }
        focusApp(id)
    }

    /// Pop a menu of audio output devices (Bluetooth, built-in, USB, connected
    /// AirPlay) with the current one checked; picking switches the system output.
    @objc private func showOutputMenu(_ sender: NSButton) {
        let menu = NSMenu()
        let current = AudioOutputs.defaultOutput()
        let devices = AudioOutputs.outputDevices()
        if devices.isEmpty {
            menu.addItem(withTitle: "No output devices", action: nil, keyEquivalent: "")
        }
        for d in devices {
            let it = menu.addItem(withTitle: d.name, action: #selector(pickOutput(_:)), keyEquivalent: "")
            it.target = self
            it.tag = Int(d.id)
            it.state = (d.id == current) ? .on : .off
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
    }
    @objc private func pickOutput(_ sender: NSMenuItem) {
        AudioOutputs.setDefaultOutput(AudioDeviceID(sender.tag))
    }

    /// Set the playing page's media volume (0…1). Best-effort: applies to every
    /// <video>/<audio> element (works for YouTube/-Music and most HTML5 players).
    @objc private func musicVolumeChanged(_ s: NSSlider) {
        let v = max(0, min(1, s.doubleValue))
        guard let id = musicSourceID, let wv = webViews[id] else { return }
        wv.evaluateJavaScript("(function(){var ms=document.querySelectorAll('video,audio');for(var i=0;i<ms.length;i++){try{ms[i].volume=\(v);ms[i].muted=false;}catch(e){}}})();")
    }

    private func updateMusic(appID: UUID, title: String, artist: String, art: String, playing: Bool, has: Bool) {
        let prevMusic = musicSourceID
        if has {
            saveMusicResume(appID: appID)   // remember what's playing so relaunch can bring it back
            musicSourceID = appID
            musicTitle.stringValue = title
            musicArtist.stringValue = artist
            let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
            musicPlayButton.image = NSImage(systemSymbolName: playing ? "pause.fill" : "play.fill",
                                            accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
            if art != musicArtURL, let url = URL(string: art) {
                musicArtURL = art
                if let cached = Self.artCache.object(forKey: art as NSString) {
                    musicArt.image = cached                 // no re-download on track change
                } else {
                    URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                        guard let data, let img = NSImage(data: data) else { return }
                        DispatchQueue.main.async {
                            Self.artCache.setObject(img, forKey: art as NSString)
                            self?.musicArt.image = img
                        }
                    }.resume()
                }
            }
            showMusicBar(true)
        } else if appID == musicSourceID {
            showMusicBar(false)
            musicSourceID = nil
            musicArtURL = ""
            // The page no longer has media (navigated away / player closed) —
            // nothing meaningful to come back to on relaunch.
            UserDefaults.standard.removeObject(forKey: Self.musicResumeKey)
            musicResumeSavedURL = ""
        }
        // Only re-evaluate media when the source actually changed (not every 1s poll):
        // keep the (possibly background) music source playing, suspend the rest.
        if musicSourceID != prevMusic { applyMediaSuspension() }
    }

    // MARK: - Music session resume (across relaunches)

    private static let musicResumeKey = "liquidpad.music.resume"
    private var musicResumeSavedURL = ""

    /// Remember the music app + the exact page it's playing, so quitting LiquidPad
    /// doesn't lose the session. Saved on every now-playing update, cheap (URL change only).
    private func saveMusicResume(appID: UUID) {
        guard let url = webViews[appID]?.url?.absoluteString, !url.isEmpty,
              url != musicResumeSavedURL else { return }
        musicResumeSavedURL = url
        UserDefaults.standard.set(["app": appID.uuidString, "url": url], forKey: Self.musicResumeKey)
    }

    /// Relaunch with your music: if a music app had a player up when LiquidPad
    /// quit, quietly reload that app on the same page and try to resume playback.
    /// The now-playing bar reappears by itself as soon as the page reports its
    /// media; if the site blocks gesture-less autoplay, play is one tap away.
    private func restoreMusicSession() {
        guard !isSecondary, musicSourceID == nil,
              let d = UserDefaults.standard.dictionary(forKey: Self.musicResumeKey) as? [String: String],
              let idStr = d["app"], let id = UUID(uuidString: idStr),
              let s = d["url"], let url = URL(string: s) else { return }
        guard let app = workspaces.flatMap({ $0.apps }).first(where: { $0.id == id }),
              app.nativeKind == nil, !app.isBoard else {
            UserDefaults.standard.removeObject(forKey: Self.musicResumeKey); return
        }
        guard !paused.contains(id) else { return }   // user parked it to free RAM — respect that
        guard webViews[id] == nil else { return }    // a live view exists — NEVER clobber it
        let wv = makeWebView(for: app)
        if id != currentID, wv.superview == nil { park(wv) }
        // Land on the page that was playing (makeWebView starts at the app's home).
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self, weak wv] in
            guard let self, self.webViews[id] === wv else { return }   // replaced/removed meanwhile
            wv?.load(URLRequest(url: url))
        }
        // ONE best-effort autoplay once the player is up; harmless no-op if the site
        // needs a real gesture (the pre-armed bar then resumes it in one tap).
        DispatchQueue.main.asyncAfter(deadline: .now() + 9.0) { [weak self] in
            guard let self, self.musicSourceID == nil || self.musicSourceID == id else { return }
            self.webViews[id]?.evaluateJavaScript(
                "(function(){var m=document.querySelector('video,audio');if(m&&m.paused){var p=m.play();if(p&&p.catch)p.catch(function(){});}})();")
        }
    }

    // MARK: - Notification badges

    /// Last-known unread count per app, so badges survive a `rebuildRail()`
    /// (which recreates every `RailItemView`).
    private let downloadHandler = DownloadHandler()
    private var badgeCounts: [UUID: Int] = [:]
    private var lastBadgeSoundAt: [UUID: Date] = [:]   // per-app badge-chime cooldown
    private var badgeSeen: Set<UUID> = []          // apps whose baseline count is known
    private var lastSoundAt: TimeInterval = 0       // throttle notification chimes

    /// Play the workspace-specific sound for the workspace that owns `id`, so the
    /// user can tell which workspace got a notification by ear.
    private func playNotificationSound(for id: UUID) {
        guard NotificationSounds.enabled else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastSoundAt > 1.5 else { return }   // don't spam on bursts
        lastSoundAt = now
        guard let wsIndex = workspaces.firstIndex(where: { $0.apps.contains(where: { $0.id == id }) }) else { return }
        if workspaces[wsIndex].dnd == true { return }       // Do Not Disturb: stay silent
        let name = workspaces[wsIndex].sound ?? NotificationSounds.defaultSound(for: wsIndex)
        NotificationSounds.play(name)
    }

    /// Route an unread count to the matching rail item. Board members fold their
    /// count onto the board tile that contains them.
    private func setBadge(_ count: Int, for id: UUID) {
        guard Badges.enabled else { return }
        let prev = badgeCounts[id] ?? 0
        badgeCounts[id] = count
        // Sound on a genuine NEW message — but defend hard against the reconnect/reload loop:
        //  • skip the very first reading per app (loading at "97" mustn't ring),
        //  • a big jump (e.g. 0→28 after a reconnect re-reads the whole unread backlog) is NOT
        //    28 new messages — only a small incremental rise from a non-empty count is,
        //  • and a per-app cooldown caps any residual so it can never ring in a loop.
        if badgeSeen.contains(id) {
            let isRealNew = count > prev && count > 0 && (count - prev) <= 5 && prev > 0
            let now = Date()
            let cooled = lastBadgeSoundAt[id].map { now.timeIntervalSince($0) > 6 } ?? true
            if isRealNew && cooled {
                lastBadgeSoundAt[id] = now
                playNotificationSound(for: id)
            }
        } else {
            badgeSeen.insert(id)
        }
        if railItems[id] != nil {
            railItems[id]?.badgeCount = count
        } else if let board = apps.first(where: { $0.isBoard && $0.memberIDs.contains(id) }) {
            // Sum members so a board shows the combined unread count.
            let total = board.memberIDs.reduce(0) { $0 + (badgeCounts[$1] ?? 0) }
            railItems[board.id]?.badgeCount = total
        }
    }

    // MARK: - Web view pool

    // Observer that mutes media only while the window flag is set, so unmute sticks.
    private static let muteObserverJS = """
    (function(){if(window.__lpMute)return;window.__lpMute=1;window.__lpMuted=window.__lpMuted||false;window.__lpMuteIv=null;
    window.__lpApplyMute=function(){var m=document.querySelectorAll('video,audio');for(var i=0;i<m.length;i++){m[i].muted=window.__lpMuted;}};
    // The 800ms sweep + MutationObserver only run WHILE muted — for the unmuted majority
    // they used to wake every frame of every warm page for nothing.
    window.__lpMuteWatch=function(){
      if(window.__lpMuted){ if(!window.__lpMuteIv){ window.__lpMuteIv=setInterval(window.__lpApplyMute,800); }
        if(!window.__lpMuteObs){ try{window.__lpMuteObs=new MutationObserver(window.__lpApplyMute);window.__lpMuteObs.observe(document.documentElement,{subtree:true,childList:true});}catch(e){} } }
      else { if(window.__lpMuteIv){clearInterval(window.__lpMuteIv);window.__lpMuteIv=null;}
        if(window.__lpMuteObs){try{window.__lpMuteObs.disconnect();}catch(e){}window.__lpMuteObs=null;} }
    };
    if(window.__lpMuted){ window.__lpApplyMute(); window.__lpMuteWatch(); }
    })();
    """

    private static func muteJS(_ on: Bool) -> String {
        let v = on ? "true" : "false"
        return "window.__lpMuted=\(v);if(window.__lpApplyMute)window.__lpApplyMute();else{var m=document.querySelectorAll('video,audio');for(var i=0;i<m.length;i++){m[i].muted=\(v);}}if(window.__lpMuteWatch)window.__lpMuteWatch();"
    }

    /// Auto-dismiss Google/YouTube's "Before you continue" cookie wall so it stops
    /// reappearing. Self-gates to google/youtube/consent hosts, and only acts when
    /// BOTH a reject- and accept-style button exist (the consent screen's signature),
    /// then clicks "Reject all" (privacy-safe, still fully functional). Runs in all
    /// frames to catch the consent iframe. Belt-and-braces with the retained data
    /// store: even if the cookie is lost, the wall is clicked away instantly.
    private static let consentAutoDismissJS = """
    (function(){
      if (window.__lpConsent) return;
      var h = location.hostname || "";
      // Only the cookie wall on youtube/google/consent — and NEVER on a sign-in
      // host (accounts./myaccount./signin.), so we don't click anything on the
      // Google login page (that caused a white screen / broke sign-in).
      if (/^(accounts|myaccount|signin|login|oauth)\\./.test(h)) return;
      if (!/(^|\\.)(youtube|google)\\.com$/.test(h) && h.indexOf("consent.") !== 0) return;
      window.__lpConsent = 1;
      var acc = ["accept all","tout accepter","alle akzeptieren","aceptar todo"];
      var rej = ["reject all","tout refuser","alle ablehnen","rechazar todo","reject the use"];
      function find(labels){
        var els = document.querySelectorAll('button,[role="button"],input[type="submit"],a[role="button"]');
        for (var i=0;i<els.length;i++){
          var b=els[i];
          var t=((b.innerText||b.textContent||"")+" "+((b.getAttribute&&b.getAttribute("aria-label"))||"")).toLowerCase();
          for (var j=0;j<labels.length;j++){ if (t.indexOf(labels[j])>-1) return b; }
        }
        return null;
      }
      var n=0;
      var iv=setInterval(function(){
        n++;
        var a=find(acc), r=find(rej);
        // Both buttons present = the consent screen. Accept (keeps you signed in
        // and personalised — matching what you'd click yourself).
        if (a && r){ a.click(); clearInterval(iv); }
        else if (n>20){ clearInterval(iv); }
      }, 500);   // 500ms × 20 = same ~10s window, half the DOM scans (wall still clicked "instantly")
    })();
    """

    private func makeWebView(for app: WebApp) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Shared session by default → Google/Gmail/YouTube logins are remembered
        // across apps. Mark an app "separate login" for a dedicated account.
        if app.usesIsolatedSession {
            // Per-app isolation (a second account of the same service). A same-session
            // duplicate points at the source app's store via sessionStoreID, so the
            // two views share one login.
            if #available(macOS 14.0, *) {
                config.websiteDataStore = persistentStore(for: app.sessionStoreID)
            } else {
                config.websiteDataStore = .nonPersistent()
            }
        } else if #available(macOS 14.0, *), let profile = profileForApp(app) {
            // Workspace profile: a private session shared by this workspace's apps
            // but separate from other workspaces (Chrome-profile style). Resolved from
            // the app's OWN workspace — NOT the active one, which can differ when the
            // view is built off-screen (music resume at launch) and would silently
            // land the app in the wrong cookie jar (logged out).
            config.websiteDataStore = persistentStore(for: profile)
        } else {
            config.websiteDataStore = sharedSessionStore()   // per-account shared session
        }
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        // [] = allow gesture-less playback. YouTube / YouTube Music start playback
        // asynchronously (click → ad/buffer → play()), so `.all` made play() reject with
        // NotAllowedError and nothing ever played. The PiP view already uses [] for this.
        config.mediaTypesRequiringUserActionForPlayback = []
        // Fully enable the media subsystem so Picture-in-Picture and the native
        // fullscreen control work (kaset does the same): element fullscreen + AirPlay.
        config.preferences.isElementFullscreenEnabled = true
        config.allowsAirPlayForMediaPlayback = true
        // OAuth popups (Google sign-in) open with target=_blank.
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        config.userContentController.addUserScript(
            WKUserScript(source: Self.muteObserverJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        // Auto-close the Google/YouTube cookie wall so it stops nagging.
        config.userContentController.addUserScript(
            WKUserScript(source: Self.consentAutoDismissJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        // Web Notification API → native macOS banners (and stop the "can't enable
        // notifications" errors). Injected at documentStart so it's in place first.
        config.userContentController.add(WeakScriptMessageHandler(self), name: NotificationBridge.channel)
        config.userContentController.addUserScript(
            WKUserScript(source: NotificationBridge.shim, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        // Audible-playback reporter (every page, all frames) → keep a page that's
        // actually playing sound alive when you switch away (no muting on switch).
        config.userContentController.add(WeakScriptMessageHandler(self), name: "lpplay")
        // At documentStart so the AudioContext hook is in place BEFORE the page's
        // own bundle (e.g. WhatsApp's) grabs a reference — otherwise Web-Audio
        // voice notes wouldn't be detected and would get cut on app switch.
        config.userContentController.addUserScript(
            WKUserScript(source: Self.playReporterJS, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // On Chrome Web Store pages, swap Google's disabled "Add to Chrome" for a
        // working "Add to LiquidPad" that installs natively (15.4+, self-gates by host).
        if #available(macOS 15.4, *) {
            config.userContentController.add(WeakScriptMessageHandler(self), name: "lpextinstall")
            config.userContentController.addUserScript(
                WKUserScript(source: Self.chromeStoreInstallJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        // Catch blob:/data: file downloads (Telegram, WhatsApp, Gmail attachments…)
        // that WebKit wouldn't otherwise save.
        config.userContentController.add(WeakScriptMessageHandler(self), name: "lpdownload")
        config.userContentController.addUserScript(
            WKUserScript(source: Self.downloadInterceptJS, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        if let host = app.requestURL?.host, isMusicHost(host) {
            // Weak proxy so the content controller doesn't retain the controller.
            config.userContentController.add(WeakScriptMessageHandler(self), name: "lpmusic")
            config.userContentController.addUserScript(
                WKUserScript(source: Self.musicJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        if muted.contains(app.id) {
            config.userContentController.addUserScript(
                WKUserScript(source: "window.__lpMuted=true;", injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        if Badges.enabled {
            // Weak proxy so the content controller doesn't retain the controller.
            config.userContentController.add(WeakScriptMessageHandler(self), name: Badges.channel)
            config.userContentController.addUserScript(
                WKUserScript(source: Badges.observerJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        // Native ad/tracker blocking (extension-free) — attach the compiled rules,
        // the dynamic cosmetic + cookie-wall engine, and the YouTube in-video
        // ad-skipper (content rules can't touch same-origin video ads).
        Adblock.attach(to: config.userContentController)
        if Adblock.enabled {
            config.userContentController.addUserScript(
                WKUserScript(source: Adblock.cosmeticJS, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            config.userContentController.addUserScript(
                WKUserScript(source: Adblock.youtubeAdSkipJS, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        // Per-app custom script (lightweight "extension"): runs after each load.
        let userCode = UserscriptStore.get(app.id)
        if !userCode.isEmpty {
            config.userContentController.addUserScript(
                WKUserScript(source: UserscriptStore.wrapped(userCode), injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        }
        // Curated 1-click tweaks enabled for this site (Hide Shorts, dark mode, …).
        for tweak in TweaksStore.enabledJS(forHost: app.requestURL?.host?.lowercased() ?? app.host) {
            config.userContentController.addUserScript(
                WKUserScript(source: tweak, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        }

        // Chrome-format browser extensions (WebExtensions) run natively here, no
        // Chromium — wire this view to the shared extension controller so content
        // scripts, action popups & storage work on it.
        if #available(macOS 15.4, *) { config.webExtensionController = ExtensionManager.shared.controller }

        let wv = AppWebView(frame: webContainer.bounds, configuration: config)
        if #available(macOS 15.4, *) { ExtensionManager.shared.registerTab(wv) }
        wv.customUserAgent = youTubeFriendlyUA(for: app)
        wv.allowsBackForwardNavigationGestures = true
        wv.translatesAutoresizingMaskIntoConstraints = false
        wv.uiDelegate = self
        wv.navigationDelegate = self
        wv.pageZoom = appZoom(for: app.id)   // restore this app's saved zoom (or global)
        if wv.responds(to: NSSelectorFromString("setDrawsBackground:")) {
            wv.setValue(false, forKey: "drawsBackground")
        }
        webViews[app.id] = wv
        // Keep-alive / messaging apps (WhatsApp, Telegram, …) stay connected via the in-window
        // keep-alive holder + the App-Nap opt-out — NOT by disabling occlusion detection. We
        // deliberately leave occlusion detection at its native default (ON): forcing it OFF made
        // the page believe it was always foreground, so Telegram (which only fires web
        // Notifications when it thinks it's backgrounded) stopped notifying. With occlusion ON,
        // a hidden-panel comms page reports document.hidden=true and its notifications come
        // through, while the holder keeps its socket warm.
        // Open to the app's home page — the one you set via "Set current page as home"
        // — falling back to its base URL when no home is set.
        if let url = app.homeURL {
            seedConsent(for: url, in: config.websiteDataStore) { wv.load(URLRequest(url: url)) }
        }
        return wv
    }

    /// Pre-write a persistent "consent given" cookie for YouTube/Google straight to
    /// the data store (NOT via the page), so the "Before you continue" wall never
    /// shows — and it survives web-view discards, because it's written through the
    /// cookie-store API rather than by a web view that may be torn down mid-flush.
    /// Only seeds when no consent cookie exists, so a signed-in user's real
    /// preference is never clobbered. A no-op (immediate load) for other sites.
    private func seedConsent(for url: URL, in store: WKWebsiteDataStore, then load: @escaping () -> Void) {
        let host = url.host ?? ""
        guard host.contains("youtube.") || host.contains("google.") else { load(); return }
        let jar = store.httpCookieStore
        jar.getAllCookies { cookies in
            // ALWAYS ensure a valid consent cookie exists for each Google domain that
            // lacks one — a valid SOCS makes YouTube skip the "Before you continue"
            // wall (verified). We DON'T gate on "signed in": stale/expired login
            // cookies (a failed sign-in) would otherwise make us skip seeding while
            // YouTube still shows the wall — the exact bug. Writing SOCS only sets the
            // consent preference; it never logs anyone out, and we keep any real SOCS.
            let group = DispatchGroup()
            let exp = Date(timeIntervalSinceNow: 400 * 24 * 3600)
            for (d, key) in [(".youtube.com", "youtube"), (".google.com", "google")] {
                if cookies.contains(where: { $0.name == "SOCS" && $0.domain.contains(key) }) { continue }
                for (name, value) in [("SOCS", "CAESEwgDEgk0ODE3Nzk3MjQaAmVuIAEaBgiA_LyaBg"), ("CONSENT", "YES+1")] {
                    if let c = HTTPCookie(properties: [
                        .domain: d, .path: "/", .name: name, .value: value, .expires: exp, .secure: "TRUE",
                    ]) { group.enter(); jar.setCookie(c) { group.leave() } }
                }
            }
            group.notify(queue: .main, execute: load)
        }
    }

    private func mount(_ view: NSView) {
        // Park every already-loaded web view (keep it attached to the window so it
        // stays connected) instead of detaching it; tear down only non-web subviews
        // (boards, native tools, snapshots) — but first rescue any live web views
        // nested inside them (board members) into the park.
        for sub in webCard.subviews where sub !== view {
            if webViewID(of: sub) != nil {
                park(sub)
            } else {
                parkLoadedWebViews(under: sub)
                sub.removeFromSuperview()
            }
        }
        view.isHidden = false
        if view.superview === webCard {
            webCard.addSubview(view)          // already constrained — just bring to front
            return
        }
        Self.deactivateConstraints(involving: view)   // drop the park's old constraints
        view.removeFromSuperview()            // detach from the park (or wherever it was)
        view.translatesAutoresizingMaskIntoConstraints = false
        webCard.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: webCard.topAnchor),
            view.bottomAnchor.constraint(equalTo: webCard.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: webCard.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: webCard.trailingAnchor),
        ])
    }

    /// Deactivate any constraints on `v`'s superview that reference `v`, so moving a
    /// web view between webCard and the keep-alive holder doesn't leave stale,
    /// still-active constraints accumulating in the layout solver across park cycles.
    private static func deactivateConstraints(involving v: NSView) {
        guard let parent = v.superview else { return }
        let stale = parent.constraints.filter { $0.firstItem === v || $0.secondItem === v }
        NSLayoutConstraint.deactivate(stale)
    }

    /// The app id whose web view IS this view (nil if the view isn't a live web view).
    private func webViewID(of view: NSView) -> UUID? {
        webViews.first(where: { $0.value === view })?.key
    }

    /// Re-parent a view into the hidden keep-alive holder. It stays in the window
    /// (process keeps running) but renders nothing (hidden), so it can't bleed
    /// through a transparent foreground app.
    private func park(_ v: NSView) {
        v.isHidden = true
        // NOTE: we deliberately do NOT spoof document.hidden here. Dispatching
        // visibilitychange on every park/mount made apps that re-sync on visibility (Telegram,
        // WhatsApp, Gmail) RELOAD and replay their whole notification backlog on every single
        // switch — a reload/notification loop. WebKit already throttles off-screen/occluded
        // views when the window isn't key, so this was net-negative.
        guard v.superview !== keepAliveHolder else { return }
        Self.deactivateConstraints(involving: v)   // drop webCard's old constraints
        v.removeFromSuperview()
        v.translatesAutoresizingMaskIntoConstraints = false
        keepAliveHolder.addSubview(v)
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: keepAliveHolder.topAnchor),
            v.bottomAnchor.constraint(equalTo: keepAliveHolder.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: keepAliveHolder.leadingAnchor),
            v.trailingAnchor.constraint(equalTo: keepAliveHolder.trailingAnchor),
        ])
    }

    /// Park every live web view sitting anywhere inside `view` (e.g. board members
    /// nested in columns) so tearing down `view` doesn't suspend them.
    private func parkLoadedWebViews(under view: NSView) {
        for (_, wv) in webViews where wv.isDescendant(of: view) { park(wv) }
    }

    /// Load every keep-alive app that isn't loaded yet and park it, so messaging
    /// apps connect and start receiving in the background without the user having to
    /// open them first. Cheap + idempotent (skips anything already live).
    private func preloadKeepAlive() {
        guard !isSecondary else { return }   // comms keep-alive belongs to the primary only
        for id in keepAlive {
            guard webViews[id] == nil,
                  let app = apps.first(where: { $0.id == id }), app.nativeKind == nil, !app.isBoard else { continue }
            let wv = makeWebView(for: app)
            if id != currentID { park(wv) }
        }
    }

    /// Pre-cache: load every app in the active workspace once and keep it warm, so
    /// the first open is instant and pages never reload. Staggered so it doesn't
    /// hammer launch. When pre-cache is OFF, only comms (keep-alive) apps preload.
    private func preloadAll() {
        // Secondary windows load lazily on selection: pre-warming here would duplicate the
        // ENTIRE pool of WebContent processes (and run comms apps as double sessions with
        // double notifications) for every extra window.
        guard !isSecondary else { return }
        guard keepAllLoaded else { preloadKeepAlive(); return }
        // Pre-warm in usage order (most-recently-used first) up to a RAM-aware budget,
        // so the apps you actually use are ready first and we don't over-spawn on
        // smaller Macs. Apps beyond the budget still open instantly on first use and
        // then stay warm (keepAllLoaded). Comms apps are always included so live
        // notifications keep arriving in real time.
        let toLoad = apps.filter { !$0.isBoard && $0.nativeKind == nil
            && webViews[$0.id] == nil && !paused.contains($0.id) }
        // Comms apps ALWAYS warm (real-time notifications, never delayed); other apps
        // fill up to the RAM budget, most-recently-used first.
        let comms = toLoad.filter { keepAlive.contains($0.id) }
        let others = toLoad.filter { !keepAlive.contains($0.id) }
            .sorted { (lastActive[$0.id] ?? .distantPast) > (lastActive[$1.id] ?? .distantPast) }
        // Back off for 5 min after a critical-memory purge: only re-warm comms apps (live
        // notifications), let the rest load lazily on first use — otherwise we re-spawn the
        // whole pool exactly when RAM is scarcest (the purge→respawn thrash).
        let pressured = lastCriticalPressureAt.map { Date().timeIntervalSince($0) < 300 } ?? false
        let ordered = pressured ? comms : comms + Array(others.prefix(preloadBudget()))
        // Spread the pre-warm WIDE so at most ~1 heavy site loads at a time. Loading many
        // sites concurrently (the old 0.35s stagger) spiked 4-5 cores for ~8s and spun the
        // fans; at 1.8s apart the burst flattens to a low, steady trickle while every app
        // still ends up warm. Apps you click before the trickle reaches them just load on
        // demand (and are then skipped here).
        for (i, app) in ordered.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + Double(i) * 1.8) { [weak self] in
                guard let self, self.webViews[app.id] == nil,
                      self.apps.contains(where: { $0.id == app.id }) else { return }   // still in this workspace
                let wv = self.makeWebView(for: app)
                if app.id != self.currentID { self.park(wv); wv.setAllMediaPlaybackSuspended(true) }
            }
        }
    }

    /// How many apps to PROACTIVELY pre-warm at once, scaled to installed RAM
    /// (Apple-Silicon unified memory). BOUNDED on every Mac — "Arc mode": only the most
    /// recently-used apps load up front; the rest open instantly on first click and then
    /// stay warm (keepAllLoaded). This caps the launch/workspace-switch CPU storm (loading
    /// 30-50 sites at once) that spun the fans, without losing warm switching for the apps
    /// you actually use. Comms apps are always warmed on top of this (live notifications).
    private func preloadBudget() -> Int {
        let gb = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        switch gb {
        case ..<8.5:  return 4      // 8 GB
        case ..<16.5: return 8      // 16 GB
        case ..<24.5: return 10     // 24 GB
        default:      return 12     // 32 GB+ : cap the burst, lazy-load the rest
        }
    }

    /// Hold (or release) an App-Nap opt-out so the process keeps servicing the parked
    /// comms web views while the panel is closed — without blocking system sleep.
    private func updateKeepAliveActivity() {
        if !keepAlive.isEmpty, keepAliveActivity == nil {
            keepAliveActivity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep, .suddenTerminationDisabled,
                          .automaticTerminationDisabled],
                reason: "Keep messaging apps connected for notifications")
        } else if keepAlive.isEmpty, let token = keepAliveActivity {
            ProcessInfo.processInfo.endActivity(token)
            keepAliveActivity = nil
        }
    }

    private func select(_ app: WebApp) {
        // Snapshot the app we're leaving while it's still on screen, so if its web
        // view later gets discarded we can paint it back instantly on return.
        if let prev = currentID, prev != app.id, let wv = webViews[prev], wv.superview != nil {
            captureSnapshot(prev, from: wv)
        }
        // Remember the app we're leaving + when, so applyMediaSuspension can grant it a
        // grace window: a player started right before the switch calls play() ASYNC
        // (click → ad/buffer → play), so it may not have reported {playing:true} yet. Hard-
        // suspending it in that window froze it mid-startup → "stops when I switch" /
        // "won't start / loads forever". The grace lets the in-flight report land first.
        if let prev = currentID, prev != app.id {
            lastLeftID = prev; lastLeftAt = Date()
            // Settle the grace once it elapses: an app that started playing reported in via
            // lpplay (and is now in playingApps); one that never did gets suspended here, so
            // the grace doesn't leave an idle page warm forever.
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.mediaStartGrace + 0.2) { [weak self] in
                self?.applyMediaSuspension()
            }
        }
        clearRestoreSnapshot()     // any in-flight restore for the previous app is moot
        currentID = app.id
        visited.insert(app.id)     // opened for real → keep it resident (never reload)
        noteUsage(app.id)
        if !isSecondary { UserDefaults.standard.set(app.id.uuidString, forKey: Self.currentKey) }
        rememberLastApp(app.id)   // so returning to this workspace reopens this app
        dismissOverlay()       // clicking an app closes the search/settings overlay

        // Selecting a paused app resumes it.
        if paused.contains(app.id) {
            paused.remove(app.id)
            PausedStore.save(paused)
            railItems[app.id]?.isPaused = false
        }

        for (id, item) in railItems { item.isSelected = (id == app.id) }
        positionSelectionGlass()
        updateHeader()

        // Vault: a locked, not-yet-session-unlocked app shows the PIN overlay
        // instead of its content.
        if VaultStore.isLocked(app.id) && !vaultUnlocked.contains(app.id) {
            presentVaultUnlock(for: app)
            placeholder = nil
            return
        }

        if app.isBoard {
            mount(makeBoardContainer(for: app))
            currentBoardSignature = app.memberIDs
            app.memberIDs.forEach { webViews[$0]?.setAllMediaPlaybackSuspended(false) }
            enforceLiveCap()
            placeholder = nil
            return
        }
        currentBoardSignature = []

        if let native = app.nativeKind {
            let view = nativeViews[app.id] ?? native.makeView(for: app)
            nativeViews[app.id] = view
            mount(view)
        } else {
            let wasLive = webViews[app.id] != nil
            let wv = webViews[app.id] ?? makeWebView(for: app)
            mount(wv)
            if #available(macOS 15.4, *) { ExtensionManager.shared.setActiveTab(wv) }
            // Discarded app coming back: paint its last frame on top while it
            // reloads underneath, then fade it out when the load finishes.
            if !wasLive, let snap = snapshots[app.id] {
                showRestoreSnapshot(snap, for: app.id)
            }
            wv.setAllMediaPlaybackSuspended(false)
            // A page PRE-WARMED in the background loads while media-suspended, and
            // setAllMediaPlaybackSuspended(false) does NOT restart media that never began —
            // RUNTIME-PROVEN: the <video> sits paused at currentTime 0 forever, so opening
            // the app shows a player that "won't start / loads forever". Re-kick its cued
            // media here so a pre-warmed player resumes exactly as if it had never been
            // parked. (Only fires for an already-loaded view; a fresh one autoplays on its
            // own. Gated to media that never really started, so a user-paused video stays
            // paused.) A short retry loop covers a page still buffering after a parked load.
            if wasLive {
                wv.evaluateJavaScript(Self.resumeCuedMediaJS, completionHandler: nil)
            }
            enforceLiveCap()
        }
        placeholder = nil
        applyMediaSuspension()
    }

    /// Restart media that was cued but never started because the page loaded while
    /// media-suspended (pre-warm). Only touches a player that's ready and still at the
    /// very start (currentTime < 1) and not ended — so a video the user deliberately
    /// paused mid-way is left alone. Retries for a few seconds to cover a slow load.
    private static let resumeCuedMediaJS = """
    (function(){function kick(){try{var m=document.querySelectorAll('video,audio');for(var i=0;i<m.length;i++){var v=m[i];
    if(v.paused&&!v.ended&&v.currentTime<1&&v.readyState>=2){var p=v.play();if(p&&p.catch)p.catch(function(){});}}}catch(e){}}
    kick();var n=0,iv=setInterval(function(){kick();if(++n>=8)clearInterval(iv);},700);})();
    """

    /// Suspend <video>/<audio> in every web view that isn't on screen or otherwise
    /// needs sound — this kills the background-media rendering that was loading the
    /// shared WebKit GPU process (the cause of the occasional lag). Still playing:
    /// the current page, visible board columns, the bottom-player's music source,
    /// and a floated/PiP app. JS, websockets and notifications are untouched, so
    /// live updates + real-time notifications keep working.
    private func applyMediaSuspension() {
        // Active (media keeps playing): the current page + visible board columns
        // (background audio from the foreground app is preserved, even panel-closed),
        // the bottom-player music source, and the always-on-top float window. Every
        // OTHER warm page is suspended — that's the background-media GPU churn that
        // caused the lag. PiP's source is suspended (its video plays in a separate view).
        var active = currentBoardMemberIDs().union(playingApps)   // any audibly-playing page stays live
        for id in [currentID, musicSourceID, floatedAppID].compactMap({ $0 }) { active.insert(id) }
        // Grace the app we JUST left for a few seconds so a player still in its async
        // click→ad/buffer→play startup isn't hard-suspended before its {playing:true}
        // report lands (the report would otherwise arrive to a frozen page that can never
        // become audible → it stays suspended forever). Background-only cost: one extra
        // warm page for ~`mediaStartGrace`s; it does NOT enter keepLoaded/the live cap.
        if let ll = lastLeftID, Date().timeIntervalSince(lastLeftAt) < Self.mediaStartGrace {
            active.insert(ll)
        }
        // Hysteresis: keep any page that was playing within the last `mediaKeepAliveGrace`
        // seconds alive, so a normal playback GAP (between tracks, an ad, a buffer/seek)
        // never suspends a backgrounded player — suspending mid-gap freezes it and the next
        // track can't start (a suspended page can't play()), which is what silently cut
        // music/video on an app or workspace switch. A genuinely-stopped page falls out of
        // the window and is released on the next pass. Not in keepLoaded/the live cap.
        let now = Date()
        for (id, t) in lastPlayingAt where now.timeIntervalSince(t) < Self.mediaKeepAliveGrace {
            active.insert(id)
        }
        if let pip = pipSourceID { active.remove(pip) }
        for (id, wv) in webViews { wv.setAllMediaPlaybackSuspended(!active.contains(id)) }
    }

    /// Seconds a just-left app is kept un-suspended so an in-flight (async) play() can
    /// finish starting before background suspension applies. Covers a slow YouTube
    /// ad+buffer. A re-run of applyMediaSuspension after the window elapses (driven by the
    /// next lpplay report or switch) settles it: if it never became audible, it suspends.
    private static let mediaStartGrace: TimeInterval = 8

    /// How long a page stays protected from background media-suspension after it last
    /// reported playing. Must comfortably exceed a normal playback gap — an inter-track
    /// pause, a YouTube ad break, a long buffer/seek — so switching apps or workspaces
    /// never freezes a backgrounded player mid-gap and kills the rest of the queue.
    private static let mediaKeepAliveGrace: TimeInterval = 90

    private func captureSnapshot(_ id: UUID, from wv: WKWebView) {
        // In pre-cache mode pages never unload, so the restore overlay is never used
        // — skip the per-switch GPU snapshot readback entirely.
        guard !keepAllLoaded else { return }
        guard wv.bounds.width > 1, wv.bounds.height > 1 else { return }
        let cfg = WKSnapshotConfiguration()
        cfg.rect = wv.bounds
        cfg.afterScreenUpdates = false      // capture what's already painted (fast)
        wv.takeSnapshot(with: cfg) { [weak self] image, _ in
            guard let self, let image else { return }
            self.snapshots[id] = Self.downscaled(image, maxWidth: 640)
            // Bound the snapshot cache: keep only the most-recently-used apps' frames.
            if self.snapshots.count > 30 {
                let keep = Set(self.lruOrder.suffix(30))
                for sid in self.snapshots.keys where !keep.contains(sid) { self.snapshots[sid] = nil }
            }
        }
    }

    /// A transient placeholder doesn't need full resolution. Shrinking it keeps the
    /// snapshot cache to a few hundred KB per app instead of several MB.
    private static func downscaled(_ image: NSImage, maxWidth: CGFloat) -> NSImage {
        let s = image.size
        guard s.width > maxWidth, s.width > 0 else { return image }
        let target = NSSize(width: maxWidth, height: (maxWidth * s.height / s.width).rounded())
        let out = NSImage(size: target)
        out.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .medium
        image.draw(in: NSRect(origin: .zero, size: target),
                   from: NSRect(origin: .zero, size: s), operation: .copy, fraction: 1)
        out.unlockFocus()
        return out
    }

    /// Overlay the last frame of `id` over the reloading web view.
    private func showRestoreSnapshot(_ image: NSImage, for id: UUID) {
        clearRestoreSnapshot()
        let iv = NSImageView()
        iv.image = image
        iv.imageScaling = .scaleAxesIndependently
        iv.translatesAutoresizingMaskIntoConstraints = false
        webCard.addSubview(iv)      // on top of the web view inside webCard
        NSLayoutConstraint.activate([
            iv.topAnchor.constraint(equalTo: webCard.topAnchor),
            iv.bottomAnchor.constraint(equalTo: webCard.bottomAnchor),
            iv.leadingAnchor.constraint(equalTo: webCard.leadingAnchor),
            iv.trailingAnchor.constraint(equalTo: webCard.trailingAnchor),
        ])
        restoreOverlay = iv
        restoreOverlayID = id
        // Safety net: never let the snapshot linger if the load stalls.
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            if self?.restoreOverlayID == id { self?.clearRestoreSnapshot() }
        }
    }

    private func clearRestoreSnapshot() {
        guard let iv = restoreOverlay else { restoreOverlayID = nil; return }
        restoreOverlay = nil
        restoreOverlayID = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            iv.animator().alphaValue = 0
        }, completionHandler: { iv.removeFromSuperview() })
    }

    /// Free an app's web view entirely (biggest RAM win) without deleting the app.
    private func togglePause(_ app: WebApp) {
        if app.nativeKind != nil || app.isBoard { return }   // native tools/boards are already light
        if paused.contains(app.id) {
            paused.remove(app.id)
            PausedStore.save(paused)
            railItems[app.id]?.isPaused = false
            if app.id == currentID { select(app) }
        } else {
            paused.insert(app.id)
            PausedStore.save(paused)
            railItems[app.id]?.isPaused = true
            webViews[app.id]?.removeFromSuperview()
            webViews[app.id] = nil
            if app.id == currentID { showPlaceholder(for: app) }
        }
        updateHeader()
    }

    @objc private func togglePauseCurrent() {
        if let id = currentID, let app = apps.first(where: { $0.id == id }) {
            togglePause(app)
        }
    }

    private func showPlaceholder(for app: WebApp) {
        let box = NSView()
        let icon = NSImageView()
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.wantsLayer = true
        icon.layer?.cornerRadius = 14
        icon.layer?.masksToBounds = true
        IconLoader.shared.icon(for: app) { icon.image = $0 }

        let name = NSTextField(labelWithString: app.name)
        name.font = .systemFont(ofSize: 15, weight: .semibold)
        name.alignment = .center
        let sub = NSTextField(labelWithString: "Paused — web view unloaded to save memory")
        sub.font = .systemFont(ofSize: 12)
        sub.textColor = .secondaryLabelColor
        sub.alignment = .center

        let load = NSButton(title: "  Load", target: self, action: #selector(loadCurrent))
        load.bezelStyle = .rounded
        load.image = NSImage(systemSymbolName: "play.fill", accessibilityDescription: nil)
        load.imagePosition = .imageLeading

        let stack = NSStackView(views: [icon, name, sub, load])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(stack)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 60),
            icon.heightAnchor.constraint(equalToConstant: 60),
            stack.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: box.centerYAnchor),
        ])
        mount(box)
        placeholder = box
    }

    @objc private func loadCurrent() {
        if let id = currentID, let app = apps.first(where: { $0.id == id }) {
            paused.remove(app.id); PausedStore.save(paused)
            railItems[app.id]?.isPaused = false
            select(app)
        }
    }

    private func updateHeader() {
        guard let id = currentID, let app = apps.first(where: { $0.id == id }) else {
            titleLabel.stringValue = "LiquidPad"; hostLabel.stringValue = ""; panel.title = "LiquidPad"; return
        }
        titleLabel.stringValue = app.name
        panel.title = app.name   // labels the window in the Window menu / Mission Control (app mode)
        if app.isBoard {
            hostLabel.stringValue = "\(app.memberIDs.count) apps"
            muteButton.isEnabled = false; pauseButton.isEnabled = false
            return
        }
        muteButton.isEnabled = true; pauseButton.isEnabled = true
        hostLabel.stringValue = app.nativeKind != nil ? "Built-in tool" : app.host
        let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let pauseSymbol = paused.contains(id) ? "play.circle" : "pause.circle"
        pauseButton.image = NSImage(systemSymbolName: pauseSymbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
        let muteSymbol = muted.contains(id) ? "speaker.slash" : "speaker.wave.2"
        muteButton.image = NSImage(systemSymbolName: muteSymbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
        muteButton.contentTintColor = muted.contains(id) ? .brand : .secondaryLabelColor
    }

    @objc private func toggleMuteCurrent() {
        guard let id = currentID, let app = apps.first(where: { $0.id == id }),
              app.nativeKind == nil, !app.isBoard else { return }
        setMuted(!muted.contains(id), for: id)
        railItems[id]?.isMuted = muted.contains(id)
    }

    // Accessors for the menu-bar control menu.
    func webAppsSnapshot() -> [WebApp] { apps.filter { $0.nativeKind == nil } }
    func isMuted(_ id: UUID) -> Bool { muted.contains(id) }
    func presentSettingsFromMenu() { if !isVisible { show() }; presentSettings() }
    func presentAddAppFromMenu() { if !isVisible { show() }; presentAddApp() }
    func presentCommandPaletteFromMenu() { if !isVisible { show() }; presentCommandPalette() }

    /// Mute/unmute a specific app from anywhere (menu bar, rail menu).
    func setMuted(_ on: Bool, for id: UUID) {
        if on { muted.insert(id) } else { muted.remove(id) }
        if let wv = webViews[id] {
            Self.nativeSetMuted(wv, on)            // mutes ALL audio (subframes, new Audio(), WebAudio)
            wv.evaluateJavaScript(Self.muteJS(on)) // belt-and-suspenders for <video>/<audio>
        }
        MutedStore.save(muted)
        if id == currentID { updateHeader() }
    }

    /// Native, browser-grade page mute via WKWebView's `_setPageMuted:` (audio bit = 1).
    /// Unlike the JS DOM sweep this silences every audio source — cross-frame media, detached
    /// `new Audio()`, and Web Audio — which the JS path can't reach.
    private static func nativeSetMuted(_ wv: WKWebView, _ on: Bool) {
        let sel = NSSelectorFromString("_setPageMuted:")
        guard wv.responds(to: sel) else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, UInt) -> Void
        let imp = wv.method(for: sel)
        let fn = unsafeBitCast(imp, to: Fn.self)
        fn(wv, sel, on ? 1 : 0)   // _WKMediaAudioMuted = 1 << 0
    }

    private func ensureCurrentLoaded() {
        guard let id = currentID, let app = apps.first(where: { $0.id == id }) else { return }
        // This app's video is in the PiP mini-player and the panel is showing the
        // "Return here" placeholder — don't re-mount the live page over it (that
        // would resurrect the second, paused copy of the video).
        if pipSourceID == id { return }
        if app.isBoard {
            let detached = app.memberIDs.contains { mid in
                guard let m = apps.first(where: { $0.id == mid }) else { return true }
                if m.nativeKind != nil { return nativeViews[mid]?.superview == nil }
                if paused.contains(mid) { return false }
                return webViews[mid] == nil || webViews[mid]?.superview == nil
            }
            if currentBoardSignature != app.memberIDs || detached { select(app) }
            return
        }
        if app.nativeKind != nil {
            if nativeViews[id]?.superview !== webCard { select(app) }
        } else if paused.contains(id) {
            if placeholder == nil { showPlaceholder(for: app) }
        } else if webViews[id] == nil || webViews[id]?.superview !== webCard {
            select(app)
        }
    }

    // MARK: - Show / hide with slide animation

    func toggle() {
        // In full-screen, the toggle/exit hotkey must DROP full-screen first, not
        // hide. Native full-screen owns its own Space; sliding the panel out of it
        // would leave a black Space behind (windowDidExitFullScreen restores the
        // slide-over). The custom expand mode collapses back to the slide-over too.
        if inNativeFullScreen { panel.toggleFullScreen(nil); return }
        if inFullScreen { toggleFullScreen(); return }
        isVisible ? hide() : show()
    }

    func show(animated: Bool = true) {
        guard let screen = screenForMouse() else { return }
        glassBlur.active = true            // re-enable the live backdrop blur when summoned
        AccountSession.shared.refresh()    // re-check sign-in / plan each time it opens
        NotificationBridge.ensureAuthorized()   // nudge to enable notifications if off (once/session)
        // Pick up any size changed via Settings or a previous resize.
        let s = envSize ?? Self.savedSize()
        let vf = screen.visibleFrame
        // Clamp into [min, screen]: never bigger than the display (covers a size
        // saved on a larger monitor) and never degenerate-small (so the panel can
        // never come up too tiny to use).
        panel.maxSize = NSSize(width: vf.width, height: vf.height)
        panelWidth = max(360, min(s.width, vf.width - edgeMargin))
        panelHeight = max(420, min(s.height, vf.height))
        ensureCurrentLoaded()
        preloadAll()                  // keep comms connected + pre-cache all apps
        // Float the slide-over as a card: a clear gap on top, bottom and the right
        // edge so all four rounded corners read as a floating panel over the desktop
        // (the left side already floats). Window mode stays edge-to-edge centred.
        let floatGap: CGFloat = windowMode ? 28 : 12   // tighter gap to the screen edge in slide mode
        let height = min(panelHeight, vf.height - floatGap * 2)
        let y = vf.minY + (vf.height - height) / 2
        let targetFrame: NSRect, startFrame: NSRect
        if windowMode {
            let w = max(360, min(envSize?.width ?? max(panelWidth, 900), vf.width))
            let cx = vf.minX + (vf.width - w) / 2
            targetFrame = NSRect(x: cx, y: y, width: w, height: height)
            startFrame = targetFrame
        } else {
            targetFrame = NSRect(x: vf.maxX - panelWidth - floatGap, y: y, width: panelWidth, height: height)
            startFrame = NSRect(x: vf.maxX + 8, y: y, width: panelWidth, height: height)
        }

        panel.setFrame(startFrame, display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.makeKey()
        if windowMode { NSApp.activate(ignoringOtherApps: true) }   // real app: take focus
        // Re-lock: a locked app must ask for its PIN again every time the panel is
        // re-opened (vaultUnlocked was cleared on hide()).
        if let id = currentID, let a = apps.first(where: { $0.id == id }),
           VaultStore.isLocked(id), !vaultUnlocked.contains(id),
           !(activeOverlay is PINEntryView) {
            select(a)
        }
        if let id = currentID, let a = apps.first(where: { $0.id == id }) {
            if a.isBoard { a.memberIDs.forEach { webViews[$0]?.setAllMediaPlaybackSuspended(false) } }
            else { webViews[id]?.setAllMediaPlaybackSuspended(false) }
        }
        evictionTimer?.invalidate()
        isVisible = true
        if statsEnabled { startStatsTimer() }
        installZoomMonitor()
        installQuickSwitchMonitor()
        installIdleSleeper()

        if Appr.reduceMotion || !animated {
            panel.setFrame(targetFrame, display: true)   // instant, no slide (e.g. a jump shortcut)
            panel.alphaValue = 1
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = windowMode ? 0.16 : 0.28
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(targetFrame, display: true)
                panel.animator().alphaValue = 1
            }
        }
    }

    // Native <video> element Picture-in-Picture is NOT supported by macOS WKWebView
    // (verified: requestPictureInPicture() → NotSupportedError and
    // webkitSupportsPresentationMode('picture-in-picture') → false, even bundled +
    // AVKit-linked, while 'fullscreen' → true). So PiP is implemented as a fresh,
    // dedicated mini-player web view (see pipApp / makePiPWebView) instead.

    /// Injected into the PiP mini-player: reports full-screen enter/exit over `lpfs`
    /// so the controller can hide the float window while the video is full-screen.
    private static let pipFullscreenJS = """
    (function(){
      function report(fs){try{window.webkit.messageHandlers.lpfs.postMessage({fs:!!fs});}catch(e){}}
      function changed(){report(document.fullscreenElement||document.webkitFullscreenElement||document.webkitCurrentFullScreenElement);}
      document.addEventListener('fullscreenchange',changed);
      document.addEventListener('webkitfullscreenchange',changed);
      function hook(v){ if(v.__lpfs)return; v.__lpfs=1;
        try{v.addEventListener('webkitbeginfullscreen',function(){report(true);});}catch(e){}
        try{v.addEventListener('webkitendfullscreen',function(){report(false);});}catch(e){} }
      function scan(){try{[].forEach.call(document.querySelectorAll('video'),hook);}catch(e){}}
      scan();
      // Only inspect NEWLY-ADDED nodes per mutation instead of re-querying the whole
      // document on every DOM change (the old scan() ran querySelectorAll('video') on
      // every mutation, burning CPU on pages that mutate a lot but have no new videos).
      try{new MutationObserver(function(muts){
        for(var i=0;i<muts.length;i++){var an=muts[i].addedNodes;
          for(var j=0;j<an.length;j++){var nd=an[j];
            if(nd.nodeName==='VIDEO'){hook(nd);}
            else if(nd.querySelectorAll){try{[].forEach.call(nd.querySelectorAll('video'),hook);}catch(e){}}}}
      }).observe(document.documentElement||document,{childList:true,subtree:true});}catch(e){}
    })();
    """

    /// True if a video is actually playing in this web view.
    private static let hasPlayingVideoJS = """
    (function(){function v(d){var a=[];try{a=[].slice.call(d.querySelectorAll('video'));}catch(e){}
      try{var f=d.querySelectorAll('iframe');for(var i=0;i<f.length;i++){try{a=a.concat(v(f[i].contentDocument));}catch(e){}}}catch(e){}return a;}
      return v(document).some(function(x){return !x.paused&&!x.ended&&x.readyState>2&&x.videoWidth>0;});})();
    """

    static let autoPiPKey = "liquidpad.autopip"
    static var autoPiPEnabled: Bool { UserDefaults.standard.bool(forKey: autoPiPKey) }

    /// Saved slide-over frame while in full-screen, nil otherwise.
    private var preFullScreenFrame: NSRect?
    private var savedAutoHideBeforeFS = true

    /// Toggle a full-screen view: the panel expands to fill the screen and back.
    /// Reachable via ⌃⌘F or the menu. Great for using LiquidPad as a real window.
    func toggleFullScreen() {
        if !isVisible { show() }
        if let restore = preFullScreenFrame {
            preFullScreenFrame = nil
            autoHideOnResignKey = savedAutoHideBeforeFS
            // Guard against a degenerate stored frame leaving the panel unusable.
            let vf = (panel.screen ?? NSScreen.main)?.visibleFrame ?? restore
            var f = restore
            f.size.width = max(360, min(f.width, vf.width))
            f.size.height = max(420, min(f.height, vf.height))
            if !vf.intersects(f) { f.origin = NSPoint(x: vf.maxX - f.width - edgeMargin, y: vf.minY + (vf.height - f.height) / 2) }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2; panel.animator().setFrame(f, display: true)
            }
        } else {
            guard let vf = (panel.screen ?? NSScreen.main)?.visibleFrame else { return }
            preFullScreenFrame = panel.frame
            savedAutoHideBeforeFS = autoHideOnResignKey
            autoHideOnResignKey = false        // don't vanish when it takes focus
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2; panel.animator().setFrame(vf, display: true)
            }
        }
        rebuildWorkspaceBar()                  // flip the full-screen button icon
        positionSelectionGlass()
    }

    /// Recover from any bad/tiny window state: restore a sensible default size and
    /// reposition at the right edge. Always reachable from the menus.
    @objc func resetWindowSize() {
        preFullScreenFrame = nil
        autoHideOnResignKey = true
        let vf = (panel.screen ?? screenForMouse() ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w = min(460, max(360, vf.width * 0.30))
        let h = min(vf.height * 0.90, 1000)
        panelWidth = w; panelHeight = h
        Self.saveSize(NSSize(width: w, height: h))
        if !isVisible { show(); return }
        let f = NSRect(x: vf.maxX - w - edgeMargin, y: vf.minY + (vf.height - h) / 2, width: w, height: h)
        NSAnimationContext.runAnimationGroup { ctx in ctx.duration = 0.2; panel.animator().setFrame(f, display: true) }
    }

    func hide() {
        guard isVisible else { return }
        isVisible = false
        lastHiddenAt = Date()          // maintenance reloads wait for a long-hidden panel
        // Leaving full-screen state behind: next show() uses the slide-over size.
        if preFullScreenFrame != nil { preFullScreenFrame = nil; autoHideOnResignKey = savedAutoHideBeforeFS }
        vaultUnlocked.removeAll()      // re-lock vault apps on hide
        stopStatsTimer()
        removeZoomMonitor()
        removeQuickSwitchMonitor()
        idleTimer?.invalidate(); idleTimer = nil
        // Auto-PiP (opt-in, Settings): if a video is actually playing, pop it into
        // the video-only floating mini-player so it keeps playing while the panel
        // is closed. Otherwise media just keeps playing in the background as before.
        if Self.autoPiPEnabled, let id = currentID, let a = apps.first(where: { $0.id == id }),
           !a.isBoard, a.nativeKind == nil, id != floatedAppID, let wv = webViews[id] {
            wv.evaluateJavaScript(Self.hasPlayingVideoJS) { [weak self] res, _ in
                if (res as? Bool) == true { self?.pipApp(id) }
            }
        }
        // Snapshot the current app before it can be evicted, so reopening is instant.
        if let id = currentID, let wv = webViews[id], wv.superview != nil {
            captureSnapshot(id, from: wv)
        }
        let f = panel.frame
        let offFrame = NSRect(x: f.maxX + 12, y: f.minY, width: f.width, height: f.height)

        let finish: () -> Void = { [weak self] in
            guard let self else { return }
            self.panel.orderOut(nil)
            // Note: we intentionally do NOT suspend media → music/video keep playing.
            self.scheduleEviction()
        }
        if Appr.reduceMotion {
            panel.alphaValue = 0; finish()
        } else {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.20
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().setFrame(offFrame, display: true)
                panel.animator().alphaValue = 0
            }, completionHandler: finish)
        }
    }

    /// Web views that must stay loaded: the current app, the visible board's
    /// members, whatever is playing audio, and the floated (PiP) app.
    private func keepLoaded() -> Set<UUID> {
        currentBoardMemberIDs().union(keepAlive).union(playingApps)
            .union([currentID, musicSourceID, floatedAppID].compactMap { $0 })
            .subtracting(inactiveAppIDs())   // dormant workspaces are never kept resident
    }

    /// Unload a single web view (frees its WebContent process). It transparently
    /// reloads from its URL the next time the app is selected.
    private func unloadWebView(_ id: UUID) {
        if let wv = webViews[id] {
            if #available(macOS 15.4, *) { ExtensionManager.shared.unregisterTab(wv) }
            wv.stopLoading()
            // Drop the page→native bridges so the dying view can't keep our proxies
            // alive (or deliver a stale message during a slow dealloc).
            wv.configuration.userContentController.removeAllUserScripts()
            wv.configuration.userContentController.removeAllScriptMessageHandlers()
            wv.removeFromSuperview()
        }
        webViews[id] = nil
        playingApps.remove(id)
        lastPlayingAt[id] = nil
    }

    // MARK: - Keep-alive maintenance reload (long-session leak hygiene)

    /// Long-running comms pages (WhatsApp Web especially) leak JS heap — ~100 MB/h
    /// observed — and only a reload returns it. Reload each keep-alive view at most
    /// once a day, ONE per pass, and only when it can't be felt: panel hidden for a
    /// while, app not current / floating / playing music. The page reconnects by
    /// itself (same store, same session) — its notification replay is muted briefly.
    private var maintenanceTimer: Timer?
    private var maintenanceMutedUntil: [UUID: Date] = [:]
    private var lastHiddenAt: Date?
    private static let maintenanceStampKey = "liquidpad.maintenance.reloads"

    func installMaintenanceTimer() {
        maintenanceTimer?.invalidate()
        maintenanceTimer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            self?.runMaintenanceReloads()
        }
    }

    private func runMaintenanceReloads() {
        guard !isVisible, floatedAppID == nil,
              let hidden = lastHiddenAt, Date().timeIntervalSince(hidden) > 1800 else { return }
        var stamps = (UserDefaults.standard.dictionary(forKey: Self.maintenanceStampKey) as? [String: Double]) ?? [:]
        let now = Date().timeIntervalSince1970
        for id in keepLoaded() {
            guard let wv = webViews[id],
                  id != currentID, id != musicSourceID, !playingApps.contains(id),
                  now - (stamps[id.uuidString] ?? 0) > 86_400 else { continue }
            stamps[id.uuidString] = now
            UserDefaults.standard.set(stamps, forKey: Self.maintenanceStampKey)
            // Comms apps replay their whole notification backlog on reload — mute
            // this app's banners while it settles (badge counts still update).
            maintenanceMutedUntil[id] = Date().addingTimeInterval(90)
            wv.reload()
            break   // one reload per pass: spread the cost, never a thundering herd
        }
    }

    private func noteUsage(_ id: UUID) {
        lruOrder.removeAll { $0 == id }
        lruOrder.append(id)
        lastActive[id] = Date()
    }

    /// While the panel is open, sleep any background web view untouched for longer
    /// than the idle threshold (default 5 min; 0 disables). Current/board/music/
    /// floated/keep-active apps are never slept. Returning to a slept app reloads
    /// it behind its snapshot, so it still feels instant.
    private func installIdleSleeper() {
        idleTimer?.invalidate()
        // Off by default: idle apps stay loaded so returning to them is instant
        // (no reload). Users who want RAM savings can set a sleep time in Settings.
        let minutes = UserDefaults.standard.object(forKey: "liquidpad.idlesleep") as? Int ?? 0
        guard minutes > 0 else { idleTimer = nil; return }
        let threshold = TimeInterval(minutes * 60)
        idleTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            guard let self, self.isVisible else { return }
            let keep = self.keepLoaded()
            let now = Date()
            for (id, _) in self.webViews where !keep.contains(id) {
                if now.timeIntervalSince(self.lastActive[id] ?? .distantPast) > threshold {
                    self.unloadWebView(id)
                }
            }
        }
    }

    /// Keep only the N most-recently-used background web views live, so RAM stays
    /// bounded even while the panel stays open and the user hops between apps.
    /// Pre-cache mode (default ON): once an app is loaded it's never unloaded, so it
    /// never reloads. Only critical memory pressure can still free pages.
    private var keepAllLoaded: Bool { UserDefaults.standard.object(forKey: "liquidpad.keepallloaded") as? Bool ?? true }

    /// How many background apps to keep warm, scaled to installed RAM. More on Macs that
    /// have the headroom (apps stay instantly ready — "always works well"), fewer on small
    /// Macs so we don't create the memory pressure that would purge & reload them anyway.
    private func liveCap() -> Int {
        let gb = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
        switch gb {
        case ..<8.5:  return 12     // 8 GB  — leaner: avoid pressure → fewer reloads
        case ..<16.5: return 26     // 16 GB
        case ..<24.5: return 40     // 24 GB
        default:      return 60     // 32 GB+ — keep lots ready
        }
    }

    /// Resident-and-protected from the live cap + normal (warning) pressure: the always-on
    /// set PLUS every app you've actually opened. Dormant workspaces still drop.
    private func protectedFromCap() -> Set<UUID> {
        keepLoaded().union(visited).subtracting(inactiveAppIDs())
    }

    private func enforceLiveCap() {
        // The cap governs only the SPECULATIVE pre-warm pool (apps you never opened). Apps
        // you've actually used stay resident so switching back never reloads — only genuine
        // critical OOM can shed them. Otherwise honour the manual setting.
        let cap = keepAllLoaded ? liveCap() : max(2, UserDefaults.standard.object(forKey: "liquidpad.maxlive") as? Int ?? 20)
        let keep = protectedFromCap()
        let backgroundLive = lruOrder.filter { webViews[$0] != nil && !keep.contains($0) }
        let overflow = backgroundLive.count - cap
        guard overflow > 0 else { return }
        for id in backgroundLive.prefix(overflow) { unloadWebView(id) }
    }

    /// Under real memory pressure, drop every background web view immediately.
    private func installMemoryPressureMonitor() {
        let src = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        src.setEventHandler { [weak self] in
            guard let self else { return }
            // Mild pressure: keep pages warm, just trim back to the live cap.
            // Real (critical) pressure: free every background page immediately.
            if self.memoryPressureSource?.data.contains(.critical) == true {
                self.lastCriticalPressureAt = Date()
                // Genuine OOM. Free the cheap stuff first — everything that isn't hard-kept
                // and isn't an app you opened (the speculative pre-warm pool).
                let hardKeep = self.keepLoaded()
                let protected = hardKeep.union(self.visited)
                for (id, _) in self.webViews where !protected.contains(id) { self.unloadWebView(id) }
                // Last resort: if still resident-heavy, trim the OLDEST opened apps down to
                // the RAM-aware cap (they'll reload only if you return to one of them).
                let visitedLive = self.lruOrder.filter { self.webViews[$0] != nil && self.visited.contains($0) && !hardKeep.contains($0) }
                let overflow = visitedLive.count - self.liveCap()
                if overflow > 0 {
                    for id in visitedLive.prefix(overflow) { self.unloadWebView(id); self.visited.remove(id) }
                }
            } else {
                // Warning-level pressure is routine on Apple Silicon — do NOT tear down apps
                // you opened. Only the speculative pre-warm pool is trimmed (via the cap).
                self.enforceLiveCap()
            }
        }
        src.resume()
        memoryPressureSource = src
    }

    /// Aggressively free RAM: drop every web view except the current one shortly
    /// after the panel is hidden. They reload on demand next time.
    private func scheduleEviction() {
        evictionTimer?.invalidate()
        // Closing the panel no longer dumps every background page (which forced a
        // reload on reopen). We only trim back to the live cap so RAM stays bounded
        // while the most-recent apps stay warm. Memory pressure is the real valve.
        evictionTimer = Timer.scheduledTimer(withTimeInterval: 600, repeats: false) { [weak self] _ in
            self?.enforceLiveCap()
        }
    }

    // MARK: - App management

    func addApp(_ app: WebApp) {
        // Free = up to 3 STANDALONE web apps. Built-in native tools (terminal, ssh,
        // pomodoro, habits) are always free and never count, and apps living inside
        // a board don't count either (the board has its own allowance).
        if !Entitlement.isPro, app.nativeKind == nil {
            let inBoards = Set(apps.filter { $0.isBoard }.flatMap { $0.memberIDs })
            let standalone = apps.filter { !$0.isBoard && $0.nativeKind == nil && !inBoards.contains($0.id) }.count
            if standalone >= Entitlement.freeAppLimit {
                Entitlement.promptUpgrade("You've reached the \(Entitlement.freeAppLimit)-app limit of the free plan")
                return
            }
        }
        // Always a fresh UUID so two of the same app are distinct instances
        // (separate session, independent remove).
        let fresh = WebApp(name: app.name, url: app.url, isolated: app.isolated,
                           icon: app.icon, kind: app.kind, home: app.home)
        apps.append(fresh)
        AppStore.save(apps)
        // Messaging/calling apps must stay resident or they can't ring while the
        // panel is closed — auto-mark them "keep active" so calls just work.
        if CommsApps.isComms(fresh.url) {
            keepAlive.insert(fresh.id)
            KeepAliveStore.save(keepAlive)
            updateKeepAliveActivity()
        }
        rebuildRail()
        select(fresh)
    }

    // MARK: - Smooth drag-to-reorder

    private var dragID: UUID?
    private var dragSnapshot: NSImageView?
    private var dragMonitor: Any?
    private var dragGrabOffset: CGFloat = 0
    private var mergeTargetID: UUID?
    private var mergeArmedAt: TimeInterval = 0
    private var wsDropTarget: Int?       // workspace tab the dragged app is hovering

    private func beginRailDrag(_ item: RailItemView) {
        guard dragID == nil, let container = panel.contentView, let event = NSApp.currentEvent,
              let rep = item.bitmapImageRepForCachingDisplay(in: item.bounds) else { return }
        item.cacheDisplay(in: item.bounds, to: rep)
        let img = NSImage(size: item.bounds.size)
        img.addRepresentation(rep)

        let snap = NSImageView(image: img)
        snap.frame = container.convert(item.bounds, from: item)
        snap.wantsLayer = true
        snap.layer?.shadowOpacity = 0.30
        snap.layer?.shadowRadius = 9
        snap.layer?.shadowOffset = .zero
        snap.layer?.shadowColor = NSColor.black.cgColor
        container.addSubview(snap)

        let mouse = container.convert(event.locationInWindow, from: nil)
        dragGrabOffset = mouse.y - snap.frame.origin.y
        dragID = item.app.id
        dragSnapshot = snap

        // Lift the snapshot a touch.
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            snap.animator().frame = snap.frame.insetBy(dx: -2, dy: -2)
        }
        item.animator().alphaValue = 0   // leave a gap where it was

        dragMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { [weak self] e in
            if e.type == .leftMouseUp { self?.endRailDrag() } else { self?.dragMoved(e) }
            return e
        }
    }

    private func dragMoved(_ event: NSEvent) {
        guard let container = panel.contentView, let snap = dragSnapshot, let id = dragID else { return }
        var f = snap.frame
        f.origin.y = container.convert(event.locationInWindow, from: nil).y - dragGrabOffset
        snap.frame = f

        // Aiming at a workspace tab in the top bar → arm a move-to-workspace drop.
        let winPt = event.locationInWindow
        var overWS: Int?
        for (i, t) in wsTabs.enumerated() where i != activeWS && t.window != nil {
            if t.convert(t.bounds, to: nil).contains(winPt) { overWS = i; break }
        }
        if overWS != wsDropTarget {
            if let old = wsDropTarget, wsTabs.indices.contains(old) { wsTabs[old].isDropTarget = false }
            if let new = overWS, wsTabs.indices.contains(new) { wsTabs[new].isDropTarget = true }
            wsDropTarget = overWS
        }
        if overWS != nil {
            mergeTargetID.map { railItems[$0]?.isMergeTarget = false }; mergeTargetID = nil
            return                       // suppress rail reorder/merge while over a tab
        }

        let appViews = railStack.arrangedSubviews.compactMap { $0 as? RailItemView }
        guard let dragView = railItems[id], appViews.contains(dragView) else { return }
        let pY = railStack.convert(event.locationInWindow, from: nil).y
        let band = min(dragView.tile, iconSize.itemHeight) * 0.30   // ~14px merge zone

        // Merge detection: cursor hovering the centre of another icon arms a board-merge.
        var newMerge: UUID?
        for v in appViews where v !== dragView {
            let fr = railStack.convert(v.bounds, from: v)
            if abs(pY - fr.midY) < band { newMerge = v.app.id; break }
        }
        if newMerge != mergeTargetID {
            mergeTargetID.map { railItems[$0]?.isMergeTarget = false }
            newMerge.map { railItems[$0]?.isMergeTarget = true }
            mergeTargetID = newMerge
            mergeArmedAt = ProcessInfo.processInfo.systemUptime
        }
        guard newMerge == nil else { return }   // armed for merge ⇒ suppress reorder

        // Insertion position AMONG THE OTHER apps: count icons whose centre sits above the
        // cursor (higher y — the rail stack runs top→bottom in non-flipped coords). Computing
        // it against the OTHER apps (excluding the dragged one) means the index stays valid
        // after we remove the drag view — no off-by-one, no overlap.
        let others = appViews.filter { $0 !== dragView }
        let insertAmongApps = others.reduce(0) { $0 + (railStack.convert($1.bounds, from: $1).midY > pY ? 1 : 0) }
        // Map to a railStack index by skipping the leading non-app views (the account button).
        let leading = railStack.arrangedSubviews.prefix(while: { !($0 is RailItemView) }).count
        let stackTarget = leading + insertAmongApps
        guard railStack.arrangedSubviews.firstIndex(of: dragView) != stackTarget else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.allowsImplicitAnimation = true
            railStack.removeArrangedSubview(dragView)
            railStack.insertArrangedSubview(dragView, at: min(stackTarget, railStack.arrangedSubviews.count))
            railStack.layoutSubtreeIfNeeded()
        }
    }

    private func endRailDrag() {
        if let m = dragMonitor { NSEvent.removeMonitor(m); dragMonitor = nil }
        defer { mergeTargetID.map { railItems[$0]?.isMergeTarget = false }; mergeTargetID = nil }
        guard let id = dragID else { return }

        // Dropped on a workspace tab → move the app to that workspace.
        if let target = wsDropTarget {
            if wsTabs.indices.contains(target) { wsTabs[target].isDropTarget = false }
            wsDropTarget = nil
            dragSnapshot?.removeFromSuperview(); dragSnapshot = nil
            railItems[id]?.alphaValue = 1
            dragID = nil
            if let app = apps.first(where: { $0.id == id }) { moveAppToWorkspace(app, target) }
            return
        }

        // Merge into a board if a target was armed for a brief moment.
        let dwell = ProcessInfo.processInfo.systemUptime - mergeArmedAt
        if let target = mergeTargetID, target != id, dwell > 0.12 {
            dragSnapshot?.removeFromSuperview()
            dragSnapshot = nil
            railItems[id]?.alphaValue = 1
            dragID = nil
            mergeIntoBoard(dragID: id, targetID: target)
            return
        }

        // Persist the new order from the stack. Board MEMBERS are never in the rail, so
        // they're absent from `order` — the old `apps.sort { firstIndex ?? 0 }` gave every
        // member sort-key 0 and yanked them all to the front of `apps` (corrupting the
        // persisted standalone order whenever a board exists). Instead reorder ONLY the
        // rail-visible apps and leave each member exactly where it was.
        let order = railStack.arrangedSubviews.compactMap { ($0 as? RailItemView)?.app.id }
        let orderIdx = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        let reordered = apps.filter { orderIdx[$0.id] != nil }
                            .sorted { orderIdx[$0.id]! < orderIdx[$1.id]! }
        var it = reordered.makeIterator()
        apps = apps.map { orderIdx[$0.id] != nil ? it.next()! : $0 }
        AppStore.save(apps)

        if let dragView = railItems[id], let container = panel.contentView, let snap = dragSnapshot {
            let finalFrame = container.convert(dragView.bounds, from: dragView)
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.16
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                snap.animator().frame = finalFrame
            }, completionHandler: {
                snap.removeFromSuperview()
                dragView.animator().alphaValue = 1
            })
        }
        dragSnapshot = nil
        dragID = nil
    }

    // MARK: - Boards (multi-view)

    private func autoBoardName(_ ids: [UUID]) -> String {
        let names = ids.compactMap { id in apps.first { $0.id == id }?.name }
        if names.count <= 2 { return names.joined(separator: " · ") }
        return names.prefix(2).joined(separator: " · ") + " +\(names.count - 2)"
    }

    /// Drop one app onto another: make (or extend) a board.
    private func mergeIntoBoard(dragID: UUID, targetID: UUID) {
        guard let di = apps.firstIndex(where: { $0.id == dragID }),
              let ti = apps.firstIndex(where: { $0.id == targetID }),
              dragID != targetID else { return }
        // Free plan includes one workspace. Extending an existing board is always
        // allowed; only creating a brand-new board beyond the free limit is gated.
        let creatingNewBoard = !apps[di].isBoard && !apps[ti].isBoard
        let existingBoards = apps.filter { $0.isBoard }.count
        if !Entitlement.isPro, creatingNewBoard, existingBoards >= Entitlement.freeBoardLimit {
            Entitlement.promptUpgrade("Free includes \(Entitlement.freeBoardLimit) multi-view board — upgrade for unlimited")
            return
        }
        // Free boards hold up to `freeBoardMemberLimit` apps.
        if !Entitlement.isPro {
            let resulting: Int
            if apps[ti].isBoard {
                let incoming = apps[di].isBoard ? apps[di].memberIDs : [apps[di].id]
                resulting = Set(apps[ti].memberIDs + incoming).count
            } else if apps[di].isBoard {
                resulting = Set(apps[di].memberIDs + [apps[ti].id]).count
            } else {
                resulting = 2
            }
            if resulting > Entitlement.freeBoardMemberLimit {
                Entitlement.promptUpgrade("Free boards hold up to \(Entitlement.freeBoardMemberLimit) apps — upgrade for more")
                return
            }
        }
        let dragged = apps[di]
        let target = apps[ti]

        if target.isBoard {
            // Add the dragged app (or its members) to the existing board.
            var members = target.memberIDs
            let incoming = dragged.isBoard ? dragged.memberIDs : [dragged.id]
            for m in incoming where !members.contains(m) { members.append(m) }
            apps[ti].members = members
            if dragged.isBoard { apps.removeAll { $0.id == dragged.id } }   // dissolve dragged board shell
            finishMerge(boardID: target.id)
        } else if dragged.isBoard {
            // Dropped a board onto a single app: add that app to the board.
            var members = dragged.memberIDs
            if !members.contains(target.id) { members.append(target.id) }
            apps[di].members = members
            finishMerge(boardID: dragged.id)
        } else {
            // Two single apps → a new board placed where the target was.
            let board = WebApp.board(name: autoBoardName([target.id, dragged.id]),
                                     members: [target.id, dragged.id])
            apps.insert(board, at: ti)
            finishMerge(boardID: board.id)
        }
    }

    private func finishMerge(boardID: UUID) {
        AppStore.save(apps)
        rebuildRail()
        if let board = apps.first(where: { $0.id == boardID }) { select(board) }
    }

    private func removeMember(_ memberID: UUID, from boardID: UUID) {
        guard let bi = apps.firstIndex(where: { $0.id == boardID }) else { return }
        apps[bi].members = apps[bi].memberIDs.filter { $0 != memberID }
        if apps[bi].memberIDs.count < 2 { dissolveBoard(boardID); return }  // back to standalone
        AppStore.save(apps)
        currentBoardSignature = []        // force rebuild
        rebuildRail()
        if let board = apps.first(where: { $0.id == boardID }) { select(board) }
    }

    private func dissolveBoard(_ boardID: UUID) {
        guard let bi = apps.firstIndex(where: { $0.id == boardID }) else { return }
        let members = apps[bi].memberIDs
        apps.remove(at: bi)                  // members already live in apps as standalone
        AppStore.save(apps)
        currentBoardSignature = []
        if currentID == boardID { currentID = members.first }
        rebuildRail()
        if let id = currentID, let app = apps.first(where: { $0.id == id }) { select(app) }
    }

    private func renameBoard(_ boardID: UUID) {
        guard let bi = apps.firstIndex(where: { $0.id == boardID }) else { return }
        let alert = NSAlert()
        alert.messageText = "Rename board"
        alert.addButton(withTitle: "Save"); alert.addButton(withTitle: "Cancel")
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        f.stringValue = apps[bi].name
        alert.accessoryView = f
        if alert.runModal() == .alertFirstButtonReturn {
            let n = f.stringValue.trimmingCharacters(in: .whitespaces)
            if !n.isEmpty { apps[bi].name = n; AppStore.save(apps); rebuildRail(); updateHeader() }
        }
    }

    private func currentBoardMemberIDs() -> Set<UUID> {
        guard let id = currentID, let a = apps.first(where: { $0.id == id }), a.isBoard else { return [] }
        return Set(a.memberIDs)
    }

    // MARK: - Board view (columns)

    private func makeBoardContainer(for board: WebApp) -> NSView {
        let columns = NSStackView()
        columns.orientation = .horizontal
        columns.alignment = .top
        columns.spacing = 1
        columns.distribution = .fill          // widths are driven per-column below
        columns.translatesAutoresizingMaskIntoConstraints = false

        boardColumnConstraints = []
        let members = board.memberIDs.compactMap { id in apps.first { $0.id == id } }
        for m in members {
            let col = makeBoardColumn(for: m)
            columns.addArrangedSubview(col)
            let wc = col.widthAnchor.constraint(equalToConstant: boardColumnWidth)
            wc.isActive = true
            boardColumnConstraints.append((m.id, wc))
        }

        let scroll = BoardScrollView()
        scroll.hasHorizontalScroller = true
        scroll.hasVerticalScroller = false
        scroll.horizontalScrollElasticity = .allowed
        scroll.verticalScrollElasticity = .none
        scroll.drawsBackground = false
        scroll.documentView = columns
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.onLayout = { [weak self] in self?.relayoutBoardColumns() }
        boardScrollView = scroll
        boardColumnsStack = columns

        let clip = scroll.contentView
        // Columns size to their own width sum (so they can overflow → horizontal
        // scroll); only top/bottom/height are pinned to the clip.
        NSLayoutConstraint.activate([
            columns.topAnchor.constraint(equalTo: clip.topAnchor),
            columns.bottomAnchor.constraint(equalTo: clip.bottomAnchor),
            columns.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
            columns.heightAnchor.constraint(equalTo: clip.heightAnchor),
        ])
        DispatchQueue.main.async { [weak self] in self?.relayoutBoardColumns() }
        return scroll
    }

    /// Auto columns share the visible width equally (never below the min); manual
    /// columns keep their dragged width. When the total exceeds the viewport the
    /// board overflows and scrolls horizontally.
    private func relayoutBoardColumns() {
        guard let scroll = boardScrollView, let stack = boardColumnsStack else { return }
        let n = boardColumnConstraints.count
        guard n > 0 else { return }
        let clipW = scroll.contentView.bounds.width
        let spacing = stack.spacing * CGFloat(n - 1)
        var manualTotal: CGFloat = 0, autoCount = 0
        for (id, _) in boardColumnConstraints {
            if let w = boardColumnWidths[id] { manualTotal += w } else { autoCount += 1 }
        }
        let remaining = clipW - spacing - manualTotal
        let autoW = autoCount > 0 ? max(boardColumnWidth, remaining / CGFloat(autoCount)) : boardColumnWidth
        for (id, c) in boardColumnConstraints {
            let target = (boardColumnWidths[id] ?? autoW).rounded()
            if abs(c.constant - target) > 0.5 { c.constant = target }   // avoid layout thrash/loops
        }
    }

    private func currentColumnWidth(_ id: UUID) -> CGFloat {
        boardColumnConstraints.first { $0.id == id }?.c.constant ?? boardColumnWidth
    }
    private func setManualColumnWidth(_ id: UUID, _ width: CGFloat) {
        boardColumnWidths[id] = min(max(width, boardColumnWidth), boardColumnMaxWidth)
        relayoutBoardColumns()
    }
    private func clearManualColumnWidth(_ id: UUID) {
        boardColumnWidths[id] = nil
        relayoutBoardColumns()
        saveBoardColumnWidths()
    }
    /// Persist the manual board column widths so a tuned layout survives a restart.
    private func saveBoardColumnWidths() { BoardWidthsStore.save(boardColumnWidths) }

    private func makeBoardColumn(for member: WebApp) -> NSView {
        let content: NSView
        if let native = member.nativeKind {
            let v = nativeViews[member.id] ?? native.makeView(for: member)
            nativeViews[member.id] = v
            content = v
        } else if paused.contains(member.id) {
            content = boardPausedTile(for: member)
        } else {
            let wv = webViews[member.id] ?? makeWebView(for: member)
            wv.setAllMediaPlaybackSuspended(false)
            content = wv
        }
        content.removeFromSuperview()
        content.isHidden = false              // may be coming back from the keep-alive park
        content.translatesAutoresizingMaskIntoConstraints = false

        let col = NSStackView(views: hideAppHeaders ? [content] : [makeColumnHeader(for: member), content])
        col.orientation = .vertical
        col.spacing = 0
        col.distribution = .fill
        col.translatesAutoresizingMaskIntoConstraints = false
        content.setContentHuggingPriority(.defaultLow, for: .vertical)

        // A draggable strip on the trailing edge to resize this column by hand.
        let handle = ColumnResizeHandle()
        let mid = member.id
        handle.onBegin = { [weak self] in self?.boardResizeStart = self?.currentColumnWidth(mid) ?? 360 }
        handle.onDrag = { [weak self] dx in
            guard let self else { return }
            self.setManualColumnWidth(mid, self.boardResizeStart + dx)
        }
        handle.onReset = { [weak self] in self?.clearManualColumnWidth(mid) }
        handle.onEnd = { [weak self] in self?.saveBoardColumnWidths() }   // drag done → save layout
        handle.translatesAutoresizingMaskIntoConstraints = false
        col.addSubview(handle)
        NSLayoutConstraint.activate([
            handle.trailingAnchor.constraint(equalTo: col.trailingAnchor),
            handle.topAnchor.constraint(equalTo: col.topAnchor),
            handle.bottomAnchor.constraint(equalTo: col.bottomAnchor),
            handle.widthAnchor.constraint(equalToConstant: 7),
        ])
        return col
    }

    private func makeColumnHeader(for member: WebApp) -> NSView {
        let bar = DynamicBar()
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.heightAnchor.constraint(equalToConstant: 32).isActive = true
        // Opaque header that takes the panel's colour (no longer see-through),
        // with the two top corners rounded like a clean tab. DynamicBar re-resolves
        // the colour so it follows light/dark mode instead of freezing on launch.
        bar.wantsLayer = true
        bar.color = NSColor.windowBackgroundColor.withAlphaComponent(0.92)
        bar.layer?.cornerRadius = 12
        bar.layer?.cornerCurve = .continuous
        bar.layer?.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        let hairline = NSBox()
        hairline.boxType = .separator
        hairline.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(hairline)
        NSLayoutConstraint.activate([
            hairline.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            hairline.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
        ])

        let title = NSTextField(labelWithString: member.name)
        title.font = .systemFont(ofSize: 11, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        title.translatesAutoresizingMaskIntoConstraints = false

        func btn(_ symbol: String, _ tip: String, _ action: Selector) -> NSButton {
            let cfg = NSImage.SymbolConfiguration(pointSize: 10, weight: .medium)
            let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: tip)?
                .withSymbolConfiguration(cfg) ?? NSImage(), target: self, action: action)
            b.isBordered = false; b.toolTip = tip; b.contentTintColor = .secondaryLabelColor
            b.identifier = NSUserInterfaceItemIdentifier(member.id.uuidString)
            b.translatesAutoresizingMaskIntoConstraints = false
            b.widthAnchor.constraint(equalToConstant: 22).isActive = true
            return b
        }
        let mute = btn(muted.contains(member.id) ? "speaker.slash" : "speaker.wave.2", "Mute", #selector(columnMute(_:)))
        let home = btn("house", "Home", #selector(columnHome(_:)))
        let popOut = btn("arrow.down.left", "Move back to the sidebar", #selector(columnPopOut(_:)))
        let close = btn("xmark", "Remove from board", #selector(columnRemove(_:)))
        let buttons = NSStackView(views: [mute, home, popOut, close])
        buttons.spacing = 0
        buttons.translatesAutoresizingMaskIntoConstraints = false

        bar.addSubview(title); bar.addSubview(buttons)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 10),
            title.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            title.trailingAnchor.constraint(lessThanOrEqualTo: buttons.leadingAnchor, constant: -6),
            buttons.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -6),
            buttons.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        ])
        // Drag the header left/right to reorder this column among the board's members.
        bar.identifier = NSUserInterfaceItemIdentifier(member.id.uuidString)
        bar.toolTip = "Drag to reorder"
        let pan = NSPanGestureRecognizer(target: self, action: #selector(handleColumnDrag(_:)))
        bar.addGestureRecognizer(pan)
        return bar
    }

    /// Reorder board columns by dragging a column's title bar. The dragged column
    /// lifts (shadow), and the columns slide live as it passes neighbours — then it
    /// settles into place. No rebuild: only the column views reorder in the stack, so
    /// the live web views never re-parent or reload.
    @objc private func handleColumnDrag(_ gr: NSPanGestureRecognizer) {
        guard let bar = gr.view, let stack = boardColumnsStack,
              let column = bar.superview,
              let boardID = currentID, let bi = apps.firstIndex(where: { $0.id == boardID }) else { return }
        switch gr.state {
        case .began:
            column.wantsLayer = true
            column.layer?.zPosition = 100     // float above the neighbours
            column.layer?.shadowColor = NSColor.black.cgColor
            column.layer?.shadowOffset = .zero
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16; ctx.allowsImplicitAnimation = true
                column.alphaValue = 0.92
                column.layer?.shadowOpacity = 0.28
                column.layer?.shadowRadius = 16
            }
        case .changed:
            let x = gr.location(in: stack).x
            let cols = stack.arrangedSubviews
            guard let curIdx = cols.firstIndex(of: column) else { return }
            var target = 0
            for c in cols where c !== column { if c.frame.midX < x { target += 1 } }
            target = min(max(0, target), cols.count - 1)
            guard target != curIdx else { return }
            // Slide every column to its new place.
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2; ctx.allowsImplicitAnimation = true
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                stack.removeArrangedSubview(column)
                stack.insertArrangedSubview(column, at: target)
                stack.layoutSubtreeIfNeeded()
            }
        case .ended, .cancelled, .failed:
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.18; ctx.allowsImplicitAnimation = true
                column.alphaValue = 1
                column.layer?.shadowOpacity = 0
            }, completionHandler: { column.layer?.zPosition = 0 })
            // Commit the new order from the stack's current column order — no rebuild.
            let order = stack.arrangedSubviews.compactMap { col -> UUID? in
                (col as? NSStackView)?.arrangedSubviews.first?.identifier.flatMap { UUID(uuidString: $0.rawValue) }
            }
            guard order.count == apps[bi].memberIDs.count, order != apps[bi].memberIDs else { return }
            apps[bi].members = order
            currentBoardSignature = order     // keep in sync so we don't force a rebuild
            AppStore.save(apps)
            rebuildRail()                     // refresh the composite board icon order
        default:
            break
        }
    }

    private func memberID(of sender: NSView) -> UUID? {
        sender.identifier.flatMap { UUID(uuidString: $0.rawValue) }
    }
    @objc private func columnMute(_ sender: NSButton) {
        guard let id = memberID(of: sender) else { return }
        let nowMuted = !muted.contains(id)
        setMuted(nowMuted, for: id)
        // Update just this button in place — DON'T re-select the board (that would
        // re-parent every web view and cause a heavy flash).
        let cfg = NSImage.SymbolConfiguration(pointSize: 10, weight: .medium)
        sender.image = NSImage(systemSymbolName: nowMuted ? "speaker.slash" : "speaker.wave.2",
                               accessibilityDescription: "Mute")?.withSymbolConfiguration(cfg)
        rebuildRail()   // cheap: refreshes the composite board icon only
    }
    @objc private func columnHome(_ sender: NSButton) {
        guard let id = memberID(of: sender), let app = apps.first(where: { $0.id == id }),
              let url = app.homeURL else { return }
        webViews[id]?.load(URLRequest(url: url))
    }
    @objc private func columnRemove(_ sender: NSButton) {
        guard let id = memberID(of: sender), let board = currentID else { return }
        removeMember(id, from: board)
    }
    /// Pop a member out of the board and back into the sidebar, then open it solo.
    @objc private func columnPopOut(_ sender: NSButton) {
        guard let id = memberID(of: sender), let board = currentID else { return }
        boardColumnWidths[id] = nil
        saveBoardColumnWidths()
        removeMember(id, from: board)
        if let app = apps.first(where: { $0.id == id }) {
            currentBoardSignature = []
            select(app)
        }
    }

    private func boardPausedTile(for member: WebApp) -> NSView {
        let box = NSView()
        let label = NSTextField(labelWithString: "\(member.name) — paused")
        label.textColor = .secondaryLabelColor
        label.alignment = .center
        let load = NSButton(title: "Load", target: self, action: #selector(columnLoad(_:)))
        load.bezelStyle = .rounded
        load.identifier = NSUserInterfaceItemIdentifier(member.id.uuidString)
        let stack = NSStackView(views: [label, load])
        stack.orientation = .vertical; stack.alignment = .centerX; stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: box.centerYAnchor),
        ])
        return box
    }
    @objc private func columnLoad(_ sender: NSButton) {
        guard let id = memberID(of: sender) else { return }
        paused.remove(id); PausedStore.save(paused)
        if let board = currentID, let app = apps.first(where: { $0.id == board }) {
            currentBoardSignature = []
            select(app)
        }
    }

    /// Toggle an app between the shared session and its own isolated login.
    private func toggleIsolation(_ app: WebApp) {
        guard !app.isBoard, let idx = apps.firstIndex(where: { $0.id == app.id }) else { return }
        apps[idx].isolated = !apps[idx].usesIsolatedSession
        AppStore.save(apps)
        webViews[app.id]?.removeFromSuperview()
        webViews[app.id] = nil            // recreate with the new data store
        rebuildRail()
        if currentID == app.id { select(apps[idx]) }
    }

    /// Clone an app as a brand-new instance with its OWN isolated session, so the
    /// two run independently (a second account, or the same site doing two jobs).
    private func duplicateApp(_ app: WebApp) {
        guard !app.isBoard, app.nativeKind == nil else { return }
        let copy = WebApp(name: app.name, url: app.url, isolated: true,
                          icon: app.icon, kind: app.kind, home: app.home)
        insertDuplicate(copy, after: app)
    }

    /// Clone an app that SHARES the original's session: both stay logged into the
    /// same account, so you get a second live view of the same site without signing
    /// in again. Shared-session apps share via the default store; isolated apps share
    /// via the source's store id (sessionSource).
    private func duplicateAppSameSession(_ app: WebApp) {
        guard !app.isBoard, app.nativeKind == nil else { return }
        let copy = WebApp(name: app.name, url: app.url,
                          isolated: app.usesIsolatedSession ? true : nil,
                          icon: app.icon, kind: app.kind, home: app.home,
                          sessionSource: app.usesIsolatedSession ? app.sessionStoreID : nil)
        insertDuplicate(copy, after: app)
    }

    private func insertDuplicate(_ copy: WebApp, after app: WebApp) {
        if let idx = apps.firstIndex(where: { $0.id == app.id }) {
            apps.insert(copy, at: idx + 1)
        } else {
            apps.append(copy)
        }
        AppStore.save(apps)
        rebuildRail()
        select(copy)
    }

    /// Pin/unpin an app to stay loaded in the background so it keeps its live
    /// connection (e.g. WhatsApp ringing on incoming calls). Loads it now if off.
    private func toggleKeepAlive(_ id: UUID) {
        if keepAlive.contains(id) {
            keepAlive.remove(id)
        } else {
            keepAlive.insert(id)
            // Make sure it's actually loaded so it can receive calls right away — and
            // park it into the window immediately (not the current app) so it stays
            // connected from the start instead of loading detached and suspending.
            if webViews[id] == nil, let app = apps.first(where: { $0.id == id }), app.nativeKind == nil, !app.isBoard {
                let wv = makeWebView(for: app)
                if id != currentID { park(wv) }
            }
            // Connection is kept warm by the in-window holder + App-Nap opt-out. We leave
            // occlusion detection at its native default so background comms pages still report
            // document.hidden=true and keep firing their notifications (Telegram especially).
        }
        KeepAliveStore.save(keepAlive)
        updateKeepAliveActivity()
        rebuildRail()
    }

    // MARK: - Per-workspace Do Not Disturb

    /// True if the app (by id) belongs to a workspace currently in Do Not Disturb.
    /// Board members are matched through their workspace's app list too.
    private func workspaceIsDND(forAppID id: UUID) -> Bool {
        for ws in workspaces where (ws.dnd ?? false) {
            if ws.apps.contains(where: { $0.id == id || ($0.isBoard && $0.memberIDs.contains(id)) }) {
                return true
            }
        }
        return false
    }

    @objc private func toggleWorkspaceDND() {
        guard workspaces.indices.contains(contextWSIndex) else { return }
        let on = !(workspaces[contextWSIndex].dnd ?? false)
        workspaces[contextWSIndex].dnd = on
        WorkspacesStore.save(workspaces)
        rebuildWorkspaceBar()
        showHUD(on ? "“\(workspaces[contextWSIndex].name)” muted — Do Not Disturb"
                   : "“\(workspaces[contextWSIndex].name)” notifications on")
    }

    /// All app ids (incl. board members) living in a dormant workspace — excluded
    /// from keep-loaded so nothing keeps them resident.
    private func inactiveAppIDs() -> Set<UUID> {
        var ids = Set<UUID>()
        for ws in workspaces where (ws.isInactive ?? false) {
            for app in ws.apps { ids.insert(app.id); if app.isBoard { ids.formUnion(app.memberIDs) } }
        }
        return ids
    }

    /// Put a whole workspace to sleep (free its RAM) or wake it. Dormant = every app
    /// in it is unloaded and kept that way; the tab stays visible but dimmed.
    @objc private func toggleWorkspaceInactive() {
        guard workspaces.indices.contains(contextWSIndex) else { return }
        let idx = contextWSIndex
        if workspaces[idx].isInactive == true { switchWorkspace(to: idx); return }   // wake + enter
        // You can't sit inside a dormant workspace — hop to another active one first.
        if idx == activeWS {
            guard let other = workspaces.indices.first(where: { $0 != idx && !(workspaces[$0].isInactive ?? false) }) else {
                showHUD("Can't make your only workspace dormant"); return
            }
            switchWorkspace(to: other)
        }
        workspaces[idx].isInactive = true
        WorkspacesStore.save(workspaces)
        // Free RAM: drop every web/native view (and snapshot) of this workspace.
        for app in workspaces[idx].apps {
            let ids = [app.id] + (app.isBoard ? app.memberIDs : [])
            for id in ids {
                unloadWebView(id)
                nativeViews[id]?.removeFromSuperview(); nativeViews[id] = nil
                snapshots[id] = nil
            }
        }
        rebuildWorkspaceBar()
        showHUD("“\(workspaces[idx].name)” sleeping — RAM freed")
    }

    /// Sleep (or wake) EVERY workspace in a group at once — right-click a group header.
    /// Sleeping frees the RAM of all member workspaces; waking just un-dims them.
    @objc private func toggleGroupInactive() {
        guard let gid = contextGroupID else { return }
        let members = workspaces.indices.filter { workspaces[$0].groupID == gid }
        guard !members.isEmpty else { return }
        let allAsleep = members.allSatisfy { workspaces[$0].isInactive ?? false }
        if allAsleep {                                   // wake the whole group (un-dim)
            for i in members { workspaces[i].isInactive = false }
            WorkspacesStore.save(workspaces)
            rebuildWorkspaceBar()
            showHUD("Group woken")
            return
        }
        // Sleeping: you can't sit inside the group you're freeing — hop to an active
        // workspace OUTSIDE it first (refuse if there's nowhere else to go).
        if members.contains(activeWS) {
            guard let other = workspaces.indices.first(where: { !members.contains($0) && !(workspaces[$0].isInactive ?? false) }) else {
                showHUD("Can't sleep the group you're in — no other active workspace"); return
            }
            switchWorkspace(to: other)
        }
        for i in members where !(workspaces[i].isInactive ?? false) {
            workspaces[i].isInactive = true
            for app in workspaces[i].apps {              // free RAM: drop every view + snapshot
                let ids = [app.id] + (app.isBoard ? app.memberIDs : [])
                for id in ids {
                    unloadWebView(id)
                    nativeViews[id]?.removeFromSuperview(); nativeViews[id] = nil
                    snapshots[id] = nil
                }
            }
        }
        WorkspacesStore.save(workspaces)
        rebuildWorkspaceBar()
        showHUD("Group sleeping — RAM freed")
    }

    private var allWorkspacesAsleep: Bool {
        !workspaces.isEmpty && workspaces.allSatisfy { $0.isInactive ?? false }
    }

    @objc private func toggleSleepAllClicked(_ sender: NSButton) { toggleSleepAll() }

    /// The moon button: put EVERY workspace (and therefore every app and group) to
    /// sleep at once to free all RAM — or wake them all back. One-click RAM purge.
    func toggleSleepAll() {
        if allWorkspacesAsleep {                       // wake everything + re-enter active
            for i in workspaces.indices { workspaces[i].isInactive = false }
            WorkspacesStore.save(workspaces)
            reloadActiveWorkspace()
            rebuildWorkspaceBar()
            showHUD("All workspaces woken")
            return
        }
        for i in workspaces.indices {                  // sleep every workspace, drop all views
            workspaces[i].isInactive = true
            for app in workspaces[i].apps {
                let ids = [app.id] + (app.isBoard ? app.memberIDs : [])
                for id in ids {
                    unloadWebView(id)
                    nativeViews[id]?.removeFromSuperview(); nativeViews[id] = nil
                    snapshots[id] = nil
                }
            }
        }
        WorkspacesStore.save(workspaces)
        currentID = nil
        showAllAsleepState()
        rebuildRail()
        updateHeader()
        rebuildWorkspaceBar()
        showHUD("Everything sleeping — RAM freed")
    }

    // MARK: - Browser extensions (WKWebExtension, macOS 15.4+)

    private var extActionHandlers: [() -> Void] = []
    private var extRemoveIDs: [String] = []

    @available(macOS 15.4, *)
    @objc private func extensionsButtonClicked(_ sender: NSButton) {
        ExtensionManager.shared.popupAnchor = sender
        let menu = NSMenu()
        menu.addItem(withTitle: "Browser extensions", action: nil, keyEquivalent: "").isEnabled = false
        let list = ExtensionManager.shared.installed()
        if list.isEmpty {
            let empty = menu.addItem(withTitle: "No extensions yet", action: nil, keyEquivalent: ""); empty.isEnabled = false
        } else {
            extActionHandlers = ExtensionManager.shared.actionsForMenu().map { $0.perform }
            for (i, a) in ExtensionManager.shared.actionsForMenu().enumerated() {
                let it = menu.addItem(withTitle: a.name, action: #selector(runExtAction(_:)), keyEquivalent: "")
                it.target = self; it.tag = i
                if let img = NSImage(systemSymbolName: "puzzlepiece.fill", accessibilityDescription: nil) { img.size = NSSize(width: 13, height: 13); it.image = img }
            }
        }
        menu.addItem(.separator())
        let add = menu.addItem(withTitle: "Add from folder or .zip…", action: #selector(addExtensionTapped), keyEquivalent: ""); add.target = self
        let store = menu.addItem(withTitle: "Browse Chrome Web Store…", action: #selector(browseStoreTapped), keyEquivalent: ""); store.target = self
        if !list.isEmpty {
            extRemoveIDs = list.map { $0.id }
            let rem = menu.addItem(withTitle: "Remove", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for (i, ext) in list.enumerated() {
                let it = sub.addItem(withTitle: ext.name, action: #selector(removeExtAction(_:)), keyEquivalent: ""); it.target = self; it.tag = i
            }
            rem.submenu = sub
        }
        NSMenu.popUpContextMenu(menu, with: NSApp.currentEvent ?? NSEvent(), for: sender)
    }

    @objc private func runExtAction(_ sender: NSMenuItem) {
        guard extActionHandlers.indices.contains(sender.tag) else { return }
        extActionHandlers[sender.tag]()
    }

    @available(macOS 15.4, *)
    @objc private func removeExtAction(_ sender: NSMenuItem) {
        guard extRemoveIDs.indices.contains(sender.tag) else { return }
        ExtensionManager.shared.remove(id: extRemoveIDs[sender.tag])
        showHUD("Extension removed"); rebuildWorkspaceBar()
    }

    @available(macOS 15.4, *)
    @objc private func addExtensionTapped() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = true; panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.zip]          // …plus folders (canChooseDirectories)
        panel.prompt = "Add Extension"
        panel.message = "Pick an unpacked extension folder (with manifest.json) or a .zip of one."
        panel.begin { [weak self] resp in
            guard resp == .OK, let url = panel.url else { return }
            ExtensionManager.shared.install(from: url) { result in
                DispatchQueue.main.async {
                    switch result {
                    case .success(let meta):
                        self?.showHUD("Added “\(meta.name)”"); self?.rebuildWorkspaceBar()
                    case .failure(let e):
                        let a = NSAlert(); a.messageText = "Couldn't add extension"
                        a.informativeText = e.localizedDescription; a.runModal()
                    }
                }
            }
        }
    }

    @available(macOS 15.4, *)
    @objc private func browseStoreTapped() {
        ExtStoreWindow.present { [weak self] in self?.rebuildWorkspaceBar() }
    }

    /// Neutral panel shown after "sleep all": every workspace is dormant, so there's
    /// no app to display — just a cue to wake one.
    private func showAllAsleepState() {
        let box = NSView()
        let moon = NSImageView()
        moon.image = NSImage(systemSymbolName: "moon.zzz.fill", accessibilityDescription: nil)
        moon.contentTintColor = .tertiaryLabelColor
        moon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 42, weight: .regular)
        let name = NSTextField(labelWithString: "Everything’s asleep")
        name.font = .systemFont(ofSize: 15, weight: .semibold); name.alignment = .center
        let sub = NSTextField(labelWithString: "RAM freed — tap a workspace, or the moon, to wake")
        sub.font = .systemFont(ofSize: 12); sub.textColor = .secondaryLabelColor; sub.alignment = .center
        let stack = NSStackView(views: [moon, name, sub])
        stack.orientation = .vertical; stack.alignment = .centerX; stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: box.centerYAnchor),
        ])
        mount(box)
        placeholder = box
    }

    // MARK: - Per-app custom script (lightweight extension)

    func presentTweaks(_ id: UUID) {
        guard let app = apps.first(where: { $0.id == id }) else { return }
        let host = app.requestURL?.host?.lowercased() ?? app.host
        let ov = TweaksOverlay(
            appName: app.name, host: host,
            onToggle: { [weak self] tweakID, on in
                TweaksStore.set(tweakID, on: on)
                // Recreate the web view so the tweak applies/removes on next load.
                self?.webViews[id]?.removeFromSuperview(); self?.webViews[id] = nil
                self?.snapshots[id] = nil
                if self?.currentID == id, let app = self?.apps.first(where: { $0.id == id }) { self?.select(app) }
            },
            onClose: { [weak self] in self?.dismissOverlay() })
        mountOverlay(ov)
    }

    func presentScriptEditor(_ id: UUID) {
        guard let app = apps.first(where: { $0.id == id }) else { return }
        let ov = ScriptEditorOverlay(
            appName: app.name,
            initial: UserscriptStore.get(id),
            onApply: { [weak self] code in
                UserscriptStore.set(code, for: id)
                self?.dismissOverlay()
                // Reload so the new script takes effect immediately.
                self?.webViews[id]?.removeFromSuperview(); self?.webViews[id] = nil
                self?.snapshots[id] = nil
                if self?.currentID == id, let app = self?.apps.first(where: { $0.id == id }) { self?.select(app) }
                self?.rebuildRail()
                self?.showHUD(UserscriptStore.has(id) ? "Custom script applied" : "Custom script cleared")
            },
            onClose: { [weak self] in self?.dismissOverlay() })
        mountOverlay(ov)
    }

    /// Pick an image file and use it as this app's icon (persists across launches).
    private func changeIcon(_ app: WebApp) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image]
        panel.prompt = "Use icon"
        panel.begin { [weak self] resp in
            guard resp == .OK, let url = panel.url, let self,
                  let img = NSImage(contentsOf: url) else { return }
            if IconLoader.shared.setCustomIcon(img, for: app.id) {
                self.rebuildRail()
            } else {
                let a = NSAlert(); a.messageText = "Couldn't use that image"
                a.informativeText = "Try a PNG or JPG."; a.runModal()
            }
        }
    }

    /// Drop a custom icon (and the cached default) so the brand icon is re-fetched.
    private func resetIcon(_ app: WebApp) {
        IconLoader.shared.clearCustomIcon(for: app.id, host: app.host)
        rebuildRail()
    }

    private func remove(_ app: WebApp) {
        // If we're removing the floated app, tear the float down first so its live
        // view is detached cleanly before we destroy the underlying web/native view.
        if floatedAppID == app.id { floatController.extractView(); floatedAppID = nil; floatPlaceholder = nil }
        // Removing a board just removes the board shell (its members stay standalone).
        if app.isBoard {
            apps.removeAll { $0.id == app.id }
        } else {
            webViews[app.id]?.removeFromSuperview(); webViews[app.id] = nil
            nativeViews[app.id]?.removeFromSuperview(); nativeViews[app.id] = nil
            snapshots[app.id] = nil
            setAppZoom(nil, for: app.id)
            if musicSourceID == app.id { musicSourceID = nil; musicArtURL = ""; showMusicBar(false) }
            paused.remove(app.id); PausedStore.save(paused)
            muted.remove(app.id); MutedStore.save(muted)
            // Prune per-app bookkeeping so these don't accumulate stale UUID keys
            // across a long session of app removals.
            badgeCounts[app.id] = nil
            lruOrder.removeAll { $0 == app.id }
            lastActive[app.id] = nil
            apps.removeAll { $0.id == app.id }
            // Drop it from any board that contained it; dissolve boards left too small.
            for i in apps.indices where apps[i].isBoard {
                apps[i].members = apps[i].memberIDs.filter { $0 != app.id }
            }
            apps.removeAll { $0.isBoard && $0.memberIDs.count < 2 }
        }
        AppStore.save(apps)
        currentBoardSignature = []

        let memberSet = Set(apps.filter { $0.isBoard }.flatMap { $0.memberIDs })
        if currentID == app.id || (currentID.map { memberSet.contains($0) } ?? false) {
            currentID = apps.first { !memberSet.contains($0.id) }?.id
        }
        rebuildRail()
        if app.shortcut != nil { rebindAppShortcuts() }   // drop the removed app's global hotkey
        if let id = currentID, let a = apps.first(where: { $0.id == id }) { select(a) }
        else { mount(NSView()); updateHeader() }
    }

    // MARK: - Actions

    @objc func reloadCurrent() {
        if let id = currentID { webViews[id]?.reload() }
    }

    @objc func goBackCurrent() {
        if let id = currentID, let wv = webViews[id], wv.canGoBack { wv.goBack() }
    }
    @objc func goForwardCurrent() {
        if let id = currentID, let wv = webViews[id], wv.canGoForward { wv.goForward() }
    }

    /// Copy the current app's live URL to the clipboard (⌘L), with a brief HUD.
    @objc func copyCurrentURL() {
        guard let id = currentID,
              let url = webViews[id]?.url ?? apps.first(where: { $0.id == id })?.requestURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        showHUD("Link copied")
    }

    /// A small auto-dismissing toast centered in the content area.
    private func showHUD(_ text: String) {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 12, weight: .semibold)
        label.textColor = .onBrand
        label.alignment = .center
        let pad = NSView()
        pad.wantsLayer = true
        pad.layer?.backgroundColor = NSColor.brand.withAlphaComponent(0.9).cgColor
        pad.layer?.cornerRadius = 9
        pad.layer?.cornerCurve = .continuous
        pad.translatesAutoresizingMaskIntoConstraints = false
        label.translatesAutoresizingMaskIntoConstraints = false
        pad.addSubview(label)
        webContainer.addSubview(pad)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: pad.leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(equalTo: pad.trailingAnchor, constant: -14),
            label.topAnchor.constraint(equalTo: pad.topAnchor, constant: 8),
            label.bottomAnchor.constraint(equalTo: pad.bottomAnchor, constant: -8),
            pad.centerXAnchor.constraint(equalTo: webContainer.centerXAnchor),
            pad.bottomAnchor.constraint(equalTo: webContainer.bottomAnchor, constant: -24),
        ])
        pad.alphaValue = 0
        NSAnimationContext.runAnimationGroup({ c in c.duration = 0.15; pad.animator().alphaValue = 1 })
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
            NSAnimationContext.runAnimationGroup({ c in c.duration = 0.3; pad.animator().alphaValue = 0 },
                                                 completionHandler: { pad.removeFromSuperview() })
        }
    }

    @objc private func pipCurrent() { pipApp(currentID) }

    // MARK: - Zoom (⌘+ / ⌘− / ⌘0)

    private func installZoomMonitor() {
        guard zoomMonitor == nil else { return }
        zoomMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] e in
            guard let self, e.modifierFlags.contains(.command) else { return e }
            switch e.charactersIgnoringModifiers {
            case "=", "+": return self.zoomCurrent(0.1) ? nil : e
            case "-", "_": return self.zoomCurrent(-0.1) ? nil : e
            case "0":      return self.zoomReset() ? nil : e
            case "k", "K": self.presentCommandPalette(); return nil
            default:       return e
            }
        }
    }

    private func removeZoomMonitor() {
        if let m = zoomMonitor { NSEvent.removeMonitor(m); zoomMonitor = nil }
    }

    // MARK: - Quick switcher (⌥Tab between recent apps)

    private func installQuickSwitchMonitor() {
        guard quickSwitchMonitor == nil else { return }
        quickSwitchMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] e in
            guard let self else { return e }
            if e.type == .flagsChanged {
                // Releasing Option commits the highlighted app.
                if self.quickSwitch != nil, !e.modifierFlags.contains(.option) { self.commitQuickSwitch() }
                return e
            }
            // keyDown
            if self.quickSwitch != nil, e.keyCode == 53 { self.cancelQuickSwitch(); return nil }  // Esc
            // Custom per-workspace shortcuts (right-click a workspace tab → Assign shortcut).
            if self.quickSwitch == nil, let wi = self.workspaceForShortcut(e) {
                self.switchWorkspace(to: wi); return nil
            }
            // ⌘⌥←/→ switch workspaces, ⌘⌥↑/↓ switch apps in the rail (Command+Option).
            if e.modifierFlags.contains(.command), e.modifierFlags.contains(.option), !e.modifierFlags.contains(.control) {
                switch e.keyCode {
                case 123: self.switchWorkspaceRelative(-1); return nil   // ⌘⌥←  previous workspace
                case 124: self.switchWorkspaceRelative(1);  return nil   // ⌘⌥→  next workspace
                case 126: self.switchAppRelative(-1);       return nil   // ⌘⌥↑  previous app
                case 125: self.switchAppRelative(1);        return nil   // ⌘⌥↓  next app
                default: break
                }
            }
            guard e.keyCode == 48, e.modifierFlags.contains(.option) else { return e }              // ⌥Tab
            let back = e.modifierFlags.contains(.shift)
            if self.quickSwitch == nil { self.presentQuickSwitch(startBack: back) }
            else { self.quickSwitch?.advance(by: back ? -1 : 1) }
            // Open the highlighted app on EVERY tap (not only on release) so a single ⌥Tab
            // already switches — the hold-then-release dance felt like "tap twice to open".
            if let app = self.quickSwitch?.selectedApp { self.select(app) }
            return nil
        }
    }

    private func removeQuickSwitchMonitor() {
        if let m = quickSwitchMonitor { NSEvent.removeMonitor(m); quickSwitchMonitor = nil }
        quickSwitchPoll?.invalidate(); quickSwitchPoll = nil
        quickSwitch?.removeFromSuperview(); quickSwitch = nil
    }

    /// ⌘⌥←/→ : move to the previous/next workspace, skipping sleeping ones (so arrow
    /// navigation doesn't wake a workspace you parked). Wraps around.
    private func switchWorkspaceRelative(_ delta: Int) {
        let n = workspaces.count
        guard n > 1 else { return }
        var i = activeWS
        for _ in 0..<n {
            i = ((i + delta) % n + n) % n
            if !(workspaces[i].isInactive ?? false) { switchWorkspace(to: i); return }
        }
        switchWorkspace(to: ((activeWS + delta) % n + n) % n)   // all others asleep → go anyway (wakes it)
    }

    /// ⌘⌥↑/↓ : move to the previous/next app in the current workspace's rail. Wraps.
    private func switchAppRelative(_ delta: Int) {
        let list = apps
        guard list.count > 1 else { return }
        let cur = list.firstIndex { $0.id == currentID } ?? 0
        let n = list.count
        select(list[((cur + delta) % n + n) % n])
    }

    /// Apps in recency order (most-recent first), excluding board members.
    private func recentAppOrder() -> [WebApp] {
        let topLevel = apps.filter { !isMember($0.id) }
        func rank(_ id: UUID) -> Int { lruOrder.firstIndex(of: id) ?? -1 }
        return topLevel.sorted { rank($0.id) > rank($1.id) }
    }

    private func presentQuickSwitch(startBack: Bool) {
        let order = recentAppOrder()
        guard order.count > 1 else { return }
        quickSwitchOrder = order.map { $0.id }
        let items: [(WebApp, NSImage?)] = order.map { app in
            if let native = app.nativeKind { return (app, IconLoader.shared.customIcon(app.id) ?? native.icon) }
            var img: NSImage?
            IconLoader.shared.icon(for: app) { i in if img == nil { img = i } }
            return (app, img)
        }
        let start = startBack ? order.count - 1 : 1     // ⌥Tab → previous app, ⌥⇧Tab → last
        let view = QuickSwitchView(items: items, index: start)
        view.translatesAutoresizingMaskIntoConstraints = false
        guard let host = panel.contentView else { return }
        host.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: host.topAnchor),
            view.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        ])
        quickSwitch = view
        // Backstop for the modifier-release commit (the flagsChanged can be eaten by a
        // focused WKWebView): poll the live Option state and commit the moment it's let go.
        quickSwitchPoll?.invalidate()
        // 4 Hz is plenty for a key-RELEASE backstop (a held modifier isn't a hot path) and
        // keeps the run loop from waking ~16×/s while the switcher is open.
        let t = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, self.quickSwitch != nil else { return }
            if !NSEvent.modifierFlags.contains(.option) { self.commitQuickSwitch() }
        }
        t.tolerance = 0.05
        quickSwitchPoll = t
    }

    private func commitQuickSwitch() {
        quickSwitchPoll?.invalidate(); quickSwitchPoll = nil
        let app = quickSwitch?.selectedApp
        quickSwitch?.removeFromSuperview(); quickSwitch = nil
        if let app { select(app) }
    }

    private func cancelQuickSwitch() {
        quickSwitchPoll?.invalidate(); quickSwitchPoll = nil
        quickSwitch?.removeFromSuperview(); quickSwitch = nil
    }

    @discardableResult private func zoomCurrent(_ delta: Double) -> Bool {
        guard let id = currentID else { return false }
        if let term = nativeViews[id] as? TerminalApp { term.zoomFont(delta > 0 ? 1 : -1); return true }
        if let wv = webViews[id] {
            let z = min(2.5, max(0.4, wv.pageZoom + delta))
            wv.pageZoom = z
            setAppZoom(z, for: id)        // remember this app's zoom
            return true
        }
        return false
    }

    @discardableResult private func zoomReset() -> Bool {
        guard let id = currentID else { return false }
        if let term = nativeViews[id] as? TerminalApp { term.resetFont(); return true }
        if let wv = webViews[id] { wv.pageZoom = zoom; setAppZoom(nil, for: id); return true }
        return false
    }

    @objc private func goHome() {
        guard let id = currentID, let app = apps.first(where: { $0.id == id }),
              app.nativeKind == nil, let url = app.homeURL else { return }
        webViews[id]?.load(URLRequest(url: url))
    }

    @objc private func setHomePage() { setHomeApp(currentID) }
    @objc private func tweaksCurrent() { if let id = currentID { presentTweaks(id) } }

    // Per-app actions (used by the rail right-click menu).
    private func toggleMuteForApp(_ id: UUID?) {
        guard let id else { return }
        // Saving the pref is enough; it applies now if loaded, or on next load.
        setMuted(!muted.contains(id), for: id)
        railItems[id]?.isMuted = muted.contains(id)
    }

    /// Picture-in-Picture = a VIDEO-ONLY floating mini-player. Robust design: we
    /// open a FRESH, dedicated web view in the float (same session, so still logged
    /// in), loading the same page and seeking to the same spot, then isolate just
    /// its video. The ORIGINAL app view never leaves the panel — it's only paused —
    /// so there is no live-web-view re-parenting (the cause of the GPU/IOSurface
    /// corruption where other videos bled into the popped-out view). Toggle: calling
    /// again while popped out brings it back.
    private func pipApp(_ id: UUID?) {
        guard let id, let app = apps.first(where: { $0.id == id }), app.nativeKind == nil, !app.isBoard else { return }
        // Already popped out this app → toggle it back (FloatController.returnView
        // fires our onReturn → closePiP, which resumes the original).
        if pipSourceID == id { floatController.returnView(); return }
        if currentID != id || webViews[id] == nil { select(app) }
        // Grab the current page URL + playback position + aspect from the live view.
        let probe = """
        (function(){var v=document.querySelector('video');
          if(!v||!(v.videoWidth>0||v.readyState>0))return '';
          return JSON.stringify({url:location.href,t:v.currentTime||0,
            ar:(v.videoWidth>0&&v.videoHeight>0)?(v.videoWidth/v.videoHeight):1.7777});})();
        """
        webViews[id]?.evaluateJavaScript(probe) { [weak self] res, _ in
            guard let self else { return }
            guard let s = res as? String, !s.isEmpty,
                  let data = s.data(using: .utf8),
                  let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let urlStr = info["url"] as? String, let url = URL(string: urlStr) else {
                self.showHUD("No video to pop out"); return
            }
            let startAt = (info["t"] as? Double) ?? 0
            let ratio = (info["ar"] as? Double) ?? (16.0 / 9.0)
            // Close any existing float (a PiP of another app, or a whole-app float)
            // BEFORE we set the new PiP state, so its teardown can't wipe it.
            if self.floatController.isFloating { self.floatController.returnView() }
            // Pause the original so we don't get double audio; it stays in the panel.
            self.webViews[id]?.evaluateJavaScript("(function(){var v=document.querySelector('video');if(v)v.pause();})();")
            // For YouTube, host the lightweight EMBED player inside an <iframe> on a
            // youtube.com-origin page — far faster than the full watch page, no page
            // flash, and crucially it gives the embed a valid `origin` (loading
            // /embed/ID as a top-level page triggers "Error 153 / configuration
            // error"). Other sites use the full page + isolation.
            let ytID = self.youtubeID(from: url)
            let wv = self.makePiPWebView(for: app, startAt: startAt, embed: ytID != nil)
            self.pipWebView = wv
            self.pipSourceID = id
            self.pipSourceURL = url
            self.pipStartAt = startAt
            self.pipFellBack = false
            if let ytID {
                wv.loadHTMLString(Self.youtubeEmbedHTML(id: ytID, start: Int(startAt)),
                                  baseURL: URL(string: "https://www.youtube.com/"))
            } else {
                wv.load(URLRequest(url: url))
            }
            let icon: NSImage? = IconLoader.monogram(for: app)
            self.floatController.detach(
                view: wv,
                title: app.name,
                icon: icon,
                onReturn: { [weak self] in self?.finishPiP() })
            self.floatController.setAspect(CGFloat(ratio))
            self.refinePiPAspect(attempt: 0)   // correct to the REAL video aspect once loaded
            IconLoader.shared.icon(for: app) { _ in }
            // Replace the panel's page with a placeholder so the user never sees a
            // second (paused) copy of the video — only the PiP plays. "Return here"
            // brings it back inline, synced to the PiP position.
            if self.currentID == id {
                self.showFloatPlaceholder(for: app,
                                          subtitle: "Playing in Picture-in-Picture",
                                          action: #selector(self.returnPiPTapped))
            }
        }
    }

    /// After the PiP video really loads, read its true aspect and resize the float to
    /// match, so a wrong/stale initial ratio doesn't leave a black letterbox bar.
    private func refinePiPAspect(attempt: Int) {
        guard attempt < 12, let wv = pipWebView else { return }
        wv.evaluateJavaScript("(function(){var v=document.querySelector('[data-lpvid]')||document.querySelector('video');return (v&&v.videoWidth>0&&v.videoHeight>0)?(v.videoWidth/v.videoHeight):0;})()") { [weak self] res, _ in
            guard let self, self.pipWebView === wv else { return }
            let r = (res as? Double) ?? 0
            if r > 0.2 && r < 6 { self.floatController.setAspect(CGFloat(r)) }
            else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.refinePiPAspect(attempt: attempt + 1) } }
        }
    }

    @objc private func returnPiPTapped() { returnPiP() }

    /// Bring the PiP video back inline (tears down the mini-player via FloatController,
    /// which fires our onReturn → finishPiP).
    func returnPiP() {
        guard pipSourceID != nil else { return }
        floatController.returnView()
    }

    /// The YouTube embed reported it can't play (embedding disabled / unavailable):
    /// swap the mini-player to the FULL watch page + isolation, which plays anything.
    private func pipFallbackToFullPage() {
        guard !pipFellBack, pipWebView != nil, let url = pipSourceURL,
              let id = pipSourceID, let app = apps.first(where: { $0.id == id }) else { return }
        pipFellBack = true
        let wv = makePiPWebView(for: app, startAt: pipStartAt, embed: false)   // full-page isolate path
        pipWebView = wv
        floatController.swapView(wv)
        wv.load(URLRequest(url: url))
        refinePiPAspect(attempt: 0)
    }

    /// A minimal youtube.com-origin page that hosts the embed player in an <iframe>.
    /// The iframe context + matching `origin` is what the player needs to configure
    /// itself (loading `/embed/ID` top-level fails with "Error 153"). The iframe
    /// fills the window; the float is already sized to the video aspect.
    private static func youtubeEmbedHTML(id: String, start: Int) -> String {
        let s = max(0, start)
        return """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <style>html,body{margin:0;padding:0;height:100%;width:100%;background:#000;overflow:hidden}
        #player,#player iframe{position:fixed!important;top:0!important;left:0!important;width:100vw!important;height:100vh!important;border:0}</style></head>
        <body><div id="player"></div>
        <script>
          var tag=document.createElement('script');tag.src="https://www.youtube.com/iframe_api";
          document.head.appendChild(tag);
          function onYouTubeIframeAPIReady(){
            new YT.Player('player',{videoId:'\(id)',width:'100%',height:'100%',
              playerVars:{autoplay:1,start:\(s),playsinline:1,rel:0,modestbranding:1},
              events:{
                onReady:function(e){try{e.target.unMute();e.target.playVideo();}catch(_){}},
                // Embedding disabled / unavailable (101,150,152,153…) → tell native to
                // fall back to the full watch page.
                onError:function(e){try{window.webkit.messageHandlers.lpfs.postMessage({err:e.data});}catch(_){}}
              }});
          }
        </script></body></html>
        """
    }

    /// Extract a YouTube video id from a watch / youtu.be / shorts / embed URL.
    private func youtubeID(from url: URL) -> String? {
        let parts = url.pathComponents.filter { $0 != "/" }
        if url.host?.lowercased().contains("youtu.be") == true { return parts.first }
        if let v = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "v" })?.value, !v.isEmpty { return v }
        if let first = parts.first, first == "embed" || first == "shorts", parts.count >= 2 { return parts[1] }
        return nil
    }

    /// Fired by FloatController when the PiP mini-player is returned/closed. Reads
    /// the PiP's playback position, then re-mounts the ORIGINAL page in the panel
    /// (replacing the placeholder) and resumes it AT that position, so returning is
    /// seamless and there is never a second video out of sync.
    private func finishPiP() {
        let pip = pipWebView
        let src = pipSourceID
        pipWebView = nil
        pipSourceID = nil
        guard let src, let app = apps.first(where: { $0.id == src }) else { return }
        let resume: (Double) -> Void = { [weak self] t in
            guard let self else { return }
            if self.currentID == src { self.select(app) }   // swap placeholder → live page
            let secs = Int(t)
            self.webViews[src]?.evaluateJavaScript(
                "(function(){var v=document.querySelector('video');if(v){try{if(\(secs)>1)v.currentTime=\(secs);}catch(e){} var p=v.play();if(p&&p.catch)p.catch(function(){});}})();")
        }
        if let pip {
            pip.evaluateJavaScript("(function(){var v=document.querySelector('video');return v?(v.currentTime||0):0;})()") { res, _ in
                resume((res as? Double) ?? 0)
            }
        } else {
            resume(0)
        }
    }

    /// A standalone web view for the video PiP float: same session as the source app
    /// (so it's logged in), autoplay allowed, and a self-installing script that seeks
    /// to `startAt`, plays, and isolates the video to fill the window. Re-applies on
    /// a timer to survive single-page-app re-renders (e.g. YouTube).
    private func makePiPWebView(for app: WebApp, startAt: Double, embed: Bool = false) -> WKWebView {
        let config = WKWebViewConfiguration()
        if app.usesIsolatedSession, #available(macOS 14.0, *) {
            config.websiteDataStore = persistentStore(for: app.sessionStoreID)
        } else if #available(macOS 14.0, *), let profile = profileForApp(app) {
            config.websiteDataStore = persistentStore(for: profile)
        } else {
            config.websiteDataStore = sharedSessionStore()   // per-account shared session
        }
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.mediaTypesRequiringUserActionForPlayback = []   // allow autoplay with sound in PiP
        config.preferences.isElementFullscreenEnabled = true
        config.allowsAirPlayForMediaPlayback = true
        // Seed YouTube/Google consent so the fresh load doesn't hit the cookie wall.
        config.userContentController.addUserScript(
            WKUserScript(source: Self.consentAutoDismissJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        // Tell Swift when the video enters/leaves native full-screen, so we can hide
        // the float window (the full-screen video is its own WebKit window; the float
        // would otherwise linger as a grey "Click to Exit Full Screen" box on top).
        config.userContentController.add(WeakScriptMessageHandler(self), name: "lpfs")
        config.userContentController.addUserScript(
            WKUserScript(source: Self.pipFullscreenJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        // Same ad blocking as the main views: content rules + the YouTube ad-skipper
        // (runs inside the embed iframe too via forMainFrameOnly:false).
        Adblock.attach(to: config.userContentController)
        if Adblock.enabled {
            config.userContentController.addUserScript(
                WKUserScript(source: Adblock.youtubeAdSkipJS, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }

        // Embed player (YouTube): it's already video-only, so just make it fill the
        // window and unmute — no destructive isolation, no page flash. Much faster.
        if embed {
            let fill = """
            (function(){var t=0;function f(){
              var v=document.querySelector('video');
              // Only AUTOPLAY for the first few ticks — forcing play() every tick would
              // immediately undo a user pause.
              if(v&&t<3){try{v.muted=false;var p=v.play();if(p&&p.catch)p.catch(function(){});}catch(e){}}
              // Write the stylesheet ONCE (re-assigning textContent every tick forced a
              // full style recalc each time = the in-float stutter).
              if(!document.getElementById('__lpFill')){
                var s=document.createElement('style');s.id='__lpFill';(document.head||document.documentElement).appendChild(s);
                s.textContent='html,body{margin:0!important;padding:0!important;background:#000!important;'+
                  'width:100%!important;height:100%!important;overflow:hidden!important}'+
                  '.html5-video-player,#movie_player,#player,video{position:fixed!important;top:0!important;left:0!important;'+
                  'width:100vw!important;height:100vh!important;max-width:none!important;max-height:none!important}';
              }
              if(t++<24)setTimeout(f,500);
            }f();})();
            """
            config.userContentController.addUserScript(
                WKUserScript(source: fill, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
            let wv = AppWebView(frame: .zero, configuration: config)
            wv.customUserAgent = youTubeFriendlyUA(for: app)
            wv.translatesAutoresizingMaskIntoConstraints = false
            if wv.responds(to: NSSelectorFromString("setDrawsBackground:")) {
                wv.setValue(false, forKey: "drawsBackground")
            }
            return wv
        }

        let start = Int(startAt)
        let isolate = """
        (function(){
          var START=\(start), seeked=(START<=1), tries=0, moved=false;
          // Pick the PLAYING or LARGEST video (YouTube has tiny preview <video>s too).
          function pick(){
            var vs=[].slice.call(document.querySelectorAll('video'));
            var ready=vs.filter(function(x){return x.videoWidth>0;});
            if(!ready.length) ready=vs;
            return ready.find(function(x){return !x.paused&&!x.ended;}) ||
                   ready.sort(function(a,b){return b.videoWidth*b.videoHeight-a.videoWidth*a.videoHeight;})[0] || null;
          }
          function apply(){
            var v=pick();
            if(v){
              // Move the <video> to be a direct child of <body>: escapes any ancestor
              // with a CSS transform (YouTube has one), which otherwise makes
              // position:fixed resolve against that box instead of the viewport —
              // the cause of the video not filling and the black bar / page showing.
              if(!moved && document.body){ try{ document.body.appendChild(v); moved=true; }catch(e){} }
              // Seek ONCE, never a short pre-roll ad (guard on duration > START).
              if(!seeked && v.readyState>=1 && isFinite(v.duration) && v.duration>START+3){
                try{ v.currentTime=START; }catch(e){} seeked=true;
              }
              // Only AUTOPLAY for the first few ticks — otherwise forcing play() every
              // tick would immediately undo a user pause (the pause/play bug).
              if(tries<3){ try{ v.muted=false; var p=v.play(); if(p&&p.catch)p.catch(function(){}); }catch(e){} }
              try{ v.setAttribute('data-lpvid','1'); v.controls=true; }catch(e){}
              // Write the isolation stylesheet ONCE — re-assigning textContent (with the
              // `body *{visibility:hidden}` rule) every 600ms forced a full-document style
              // recalc each tick = the in-float stutter on YouTube watch pages.
              if(!document.getElementById('__lpVidStyle')){
                var s=document.createElement('style'); s.id='__lpVidStyle'; (document.head||document.documentElement).appendChild(s);
                s.textContent='html,body{overflow:hidden!important;background:#000!important;margin:0!important}'+
                  'body *{visibility:hidden!important}'+
                  'video[data-lpvid]{visibility:visible!important;position:fixed!important;top:0!important;left:0!important;'+
                  'right:0!important;bottom:0!important;width:100vw!important;height:100vh!important;'+
                  'max-width:none!important;max-height:none!important;margin:0!important;padding:0!important;'+
                  'z-index:2147483647!important;background:#000!important;object-fit:contain!important;transform:none!important}';
              }
            }
            // Stop polling once the video is moved, seeked and styled (was a hard 50×600ms
            // = 30s of needless ticks); a few extra ticks let SPA re-renders settle.
            var locked = moved && (seeked||START<=1) && !!document.getElementById('__lpVidStyle');
            if((!locked || tries < 6) && tries++ < 50) setTimeout(apply, 600);
          }
          apply();
        })();
        """
        config.userContentController.addUserScript(
            WKUserScript(source: isolate, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        let wv = AppWebView(frame: .zero, configuration: config)
        wv.customUserAgent = youTubeFriendlyUA(for: app)
        wv.translatesAutoresizingMaskIntoConstraints = false
        if wv.responds(to: NSSelectorFromString("setDrawsBackground:")) {
            wv.setValue(false, forKey: "drawsBackground")
        }
        return wv
    }

    private func goHomeApp(_ id: UUID?) {
        guard let id, let app = apps.first(where: { $0.id == id }), app.nativeKind == nil,
              let url = app.homeURL else { return }
        if currentID != id { select(app) }
        webViews[id]?.load(URLRequest(url: url))
    }

    private func setHomeApp(_ id: UUID?) {
        guard let id, let idx = apps.firstIndex(where: { $0.id == id }),
              let url = webViews[id]?.url else { return }
        apps[idx].home = url.absoluteString
        AppStore.save(apps)
    }

    @objc private func openInBrowser() {
        guard let id = currentID, let app = apps.first(where: { $0.id == id }), app.nativeKind == nil
        else { return }
        if let url = webViews[id]?.url ?? app.requestURL { NSWorkspace.shared.open(url) }
    }

    /// Clear website caches (optionally all data, incl. logins) across the shared
    /// store and every per-app isolated session, across ALL workspaces.
    private func clearCaches(everything: Bool) {
        let confirm = NSAlert()
        confirm.messageText = everything ? "Clear all website data?" : "Clear cache?"
        confirm.informativeText = everything
            ? "Every app's cookies and local data are removed — you'll be signed out everywhere. Your apps and workspaces stay."
            : "Frees disk space and forces fresh page loads. You stay signed in."
        confirm.addButton(withTitle: everything ? "Clear & sign out" : "Clear cache")
        confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }

        // Drop all live web views first (they hold the data we're about to wipe).
        for (id, _) in webViews { unloadWebView(id) }
        var allIDs = workspaces.flatMap { $0.apps }.filter { $0.nativeKind == nil && $0.usesIsolatedSession }.map(\.id)
        allIDs += workspaces.compactMap { $0.profileID }    // workspace-profile sessions too
        if everything {
            // Release the cached stores so their in-memory session cookies don't
            // outlive the wipe (a fresh store re-reads only what's left on disk).
            dataStores.removeAll()
        }

        let done: () -> Void = { [weak self] in
            guard let self else { return }
            if let id = self.currentID, let app = self.apps.first(where: { $0.id == id }) { self.select(app) }
            let a = NSAlert(); a.messageText = everything ? "All website data cleared." : "Cache cleared."
            a.addButton(withTitle: "OK"); a.runModal()
        }
        if everything { CacheManager.clearEverything(appIDs: allIDs, completion: done) }
        else { CacheManager.clearCaches(appIDs: allIDs, completion: done) }
    }

    // MARK: - In-panel overlays (Add app / Settings)

    private func mountOverlay(_ view: NSView, focus: NSView? = nil) {
        dismissOverlay()
        // Round EVERY overlay to match the content card, and mount it on the rounded
        // chrome container ABOVE the content (so no app view can ever cover it).
        view.wantsLayer = true
        view.layer?.cornerRadius = 18
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        view.translatesAutoresizingMaskIntoConstraints = false
        let parent = chromeContainer ?? webContainer
        parent.addSubview(view)               // topmost — above webCard / app webviews
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: webCard.topAnchor),
            view.leadingAnchor.constraint(equalTo: webCard.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: webCard.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: webCard.bottomAnchor),
        ])
        webCard.isHidden = true
        activeOverlay = view
        if let focus { panel.makeFirstResponder(focus) }
    }

    private func dismissOverlay() {
        activeOverlay?.removeFromSuperview()
        activeOverlay = nil
        webCard.isHidden = false
    }

    @objc private func donate() {
        if let url = URL(string: "https://paypal.me/agentikos") { NSWorkspace.shared.open(url) }
    }

    @objc func presentAddApp() {
        if activeOverlay is AddAppOverlay { dismissOverlay(); return }
        let ov = AddAppOverlay(
            onAdd: { [weak self] app in self?.addApp(app); self?.dismissOverlay() },
            onClose: { [weak self] in self?.dismissOverlay() })
        mountOverlay(ov, focus: ov.searchField)
    }

    @objc func presentSettings() {
        if activeOverlay is SettingsOverlay { dismissOverlay(); return }
        let ov = SettingsOverlay(
            onChange: { [weak self] in self?.refreshSettings(); self?.onSettingsChanged?() },
            onClose: { [weak self] in self?.dismissOverlay() },
            onFeedback: { [weak self] in self?.presentFeedback() })
        ov.onExport = { [weak self] in self?.exportSetup() }
        ov.onImport = { [weak self] in self?.importSetup() }
        ov.onCheckUpdates = { Updater.shared.checkForUpdates() }
        ov.onShowOnboarding = { [weak self] in
            UserDefaults.standard.set(false, forKey: "liquidpad.onboarded")
            self?.presentOnboarding()
        }
        ov.onLiveCapChanged = { [weak self] in self?.enforceLiveCap() }
        ov.onClearCaches = { [weak self] in self?.clearCaches(everything: false) }
        ov.onClearEverything = { [weak self] in self?.clearCaches(everything: true) }
        mountOverlay(ov)
    }

    /// Export the whole setup to a .liquidpad JSON file (Pro).
    private func exportSetup() {
        guard Entitlement.isPro else { Entitlement.promptUpgrade("Workspace export is a Pro feature"); return }
        let save = NSSavePanel()
        save.nameFieldStringValue = "My LiquidPad.\(WorkspaceIO.fileExtension)"
        save.allowedContentTypes = []
        save.begin { [weak self] resp in
            guard resp == .OK, let url = save.url, self != nil else { return }
            do { try WorkspaceIO.encode(WorkspaceIO.currentSnapshot()).write(to: url) }
            catch {
                let a = NSAlert(); a.messageText = "Export failed"
                a.informativeText = error.localizedDescription; a.runModal()
            }
        }
    }

    /// Import a .liquidpad file, merging its apps and applying its settings (Pro).
    private func importSetup() {
        guard Entitlement.isPro else { Entitlement.promptUpgrade("Workspace import is a Pro feature"); return }
        let open = NSOpenPanel()
        open.allowsMultipleSelection = false
        open.canChooseDirectories = false
        open.begin { [weak self] resp in
            guard resp == .OK, let url = open.url, let self else { return }
            guard let data = try? Data(contentsOf: url),
                  let snap = try? WorkspaceIO.decode(data) else {
                let a = NSAlert(); a.messageText = "Import failed"
                a.informativeText = "The file is invalid or corrupted."; a.runModal(); return
            }
            // Collision-safe import: dedup EVERY imported app id against the union of ALL
            // existing workspaces (carried forward in `used`), not just the active one — the
            // old code appended workspaces 2..N with their ORIGINAL ids, so an imported app
            // sharing a UUID with an existing one ended up in two workspaces (webViews[id]
            // collisions, "remove here also removes there"). `cumulativeRemap` keeps
            // paused/muted/current pointing at the right (possibly remapped) apps.
            var used = Set(self.workspaces.flatMap { $0.apps.map(\.id) })
            var cumulativeRemap: [UUID: UUID] = [:]

            // First imported workspace merges into the ACTIVE workspace.
            var firstApps = snap.apps
            cumulativeRemap.merge(WorkspaceIO.dedup(&firstApps, against: &used)) { _, n in n }
            self.apps += firstApps
            AppStore.save(self.apps)
            WorkspaceIO.applySettings(snap)

            // v2: additional workspaces become new ones, each deduped against the cumulative set.
            if let wsList = snap.workspaces, wsList.count > 1 {
                for w in wsList.dropFirst() {
                    var ws = w
                    var wsApps = ws.apps
                    cumulativeRemap.merge(WorkspaceIO.dedup(&wsApps, against: &used)) { _, n in n }
                    ws.apps = wsApps
                    self.workspaces.append(ws)
                }
                WorkspacesStore.save(self.workspaces)
            }

            func remapIDs(_ raw: [String]) -> Set<UUID> {
                Set(raw.compactMap { UUID(uuidString: $0) }.map { cumulativeRemap[$0] ?? $0 })
            }
            self.paused.formUnion(remapIDs(snap.paused)); PausedStore.save(self.paused)
            self.muted.formUnion(remapIDs(snap.muted)); MutedStore.save(self.muted)

            self.dismissOverlay()
            self.refreshSettings()
            self.rebuildRail()
            // Restore the previously-active app (remapped) if it survived the merge.
            let curUUID = snap.current.flatMap { UUID(uuidString: $0) }
            let curID = curUUID.flatMap { cumulativeRemap[$0] ?? $0 }
            if let id = curID, let app = self.apps.first(where: { $0.id == id }) { self.select(app) }
            else if let first = self.apps.first { self.select(first) }
        }
    }

    /// Adopt a setup pulled from the cloud (Pro sync), replacing the local one
    /// wholesale. Called on the main thread by `CloudSync` when the signed-in
    /// account has a newer snapshot than this Mac.
    /// `ownerChanged` = the account that owns the web-session stores is switching
    /// (sign-in to a different account, sign-out, factory reset). A cached WKWebView's
    /// data store is fixed at creation and cannot be rebound, and the default apps carry
    /// PROCESS-STABLE UUIDs, so id-membership teardown would wrongly KEEP views still bound
    /// to the PREVIOUS owner's cookie jar (account B reusing account A's logged-in views).
    /// On an owner change we therefore drop EVERY view; each rebuilds against the new store.
    func applyRemoteSnapshot(_ snap: WorkspaceSnapshot, ownerChanged: Bool = false) {
        if ownerChanged {
            for id in Array(webViews.keys) { unloadWebView(id) }
        } else {
            // Same-account cloud pull: only views whose app is gone from the incoming setup
            // are orphaned (WebContent process still alive — a 30-100 MB leak per app). Free
            // just those; keep the rest warm.
            let incomingIDs: Set<UUID> = Set(
                (snap.workspaces?.flatMap { $0.apps } ?? snap.apps).map { $0.id })
            for id in Array(webViews.keys) where !incomingIDs.contains(id) { unloadWebView(id) }
        }

        if let ws = snap.workspaces, !ws.isEmpty {
            workspaces = ws
            activeWS = min(max(0, activeWS), workspaces.count - 1)
            WorkspacesStore.save(workspaces)
            if !isSecondary { WorkspacesStore.activeIndex = activeWS }
        } else {
            apps = snap.apps            // v1 snapshot → the single active workspace
        }
        WorkspaceIO.applySettings(snap)
        paused = Set(snap.paused.compactMap { UUID(uuidString: $0) }); PausedStore.save(paused)
        muted = Set(snap.muted.compactMap { UUID(uuidString: $0) }); MutedStore.save(muted)

        dismissOverlay()
        refreshSettings()
        rebuildRail()
        rebindAppShortcuts()   // a synced setup may have changed per-app jump shortcuts

        // Restore the active app. When the panel is hidden, stay lazy (just record
        // the selection) so we don't spin up web views in the background.
        let curID = snap.current.flatMap { UUID(uuidString: $0) }
        let target = curID.flatMap { id in apps.first { $0.id == id } } ?? apps.first
        if let target {
            if panel.isVisible {
                select(target)
            } else {
                currentID = target.id
                if !isSecondary { UserDefaults.standard.set(target.id.uuidString, forKey: Self.currentKey) }
                rebuildRail()
            }
        }
        updateHeader()
    }

    // MARK: - Per-account interface

    /// The email owning the CURRENT interface. Empty string = the clean signed-out
    /// state (an explicit sign-out happened); key ABSENT = legacy/anonymous setup
    /// from before this feature (or a never-signed-in install).
    private static let setupOwnerKey = "liquidpad.setup.account"
    /// The account that inherited the HISTORICAL `.default()` web session (set once,
    /// for whoever owned the interface when per-account sessions shipped) — so the
    /// update never logs anyone out of their apps.
    private static let defaultSessionOwnerKey = "liquidpad.defaultSession.owner"

    /// The data store behind "shared session" (non-isolated, non-profile) apps.
    /// Each ACCOUNT gets its own shared cookie jar (deterministic id from the email),
    /// so switching accounts switches every app's logins too — account B never lands
    /// in account A's Gmail. The default-session owner (and the signed-out state)
    /// keeps the historical `.default()` store.
    /// The session profile that applies to an app: its OWN workspace's profile.
    private func profileForApp(_ app: WebApp) -> UUID? {
        if let ws = workspaces.first(where: { w in w.apps.contains { $0.id == app.id } }) { return ws.profileID }
        return workspaces.indices.contains(activeWS) ? workspaces[activeWS].profileID : nil
    }

    private func sharedSessionStore() -> WKWebsiteDataStore {
        let d = UserDefaults.standard
        let owner = d.string(forKey: Self.setupOwnerKey) ?? ""
        if d.string(forKey: Self.defaultSessionOwnerKey) == nil {
            // One-time: the first signed-in owner inherits the historical store.
            if !owner.isEmpty { d.set(owner, forKey: Self.defaultSessionOwnerKey) }
            return .default()
        }
        let defaultOwner = d.string(forKey: Self.defaultSessionOwnerKey) ?? ""
        guard !owner.isEmpty, owner != defaultOwner else { return .default() }
        return persistentStore(for: AccountProfiles.sessionStoreID(for: owner))
    }

    /// A live account landed (fires on every probe, not just transitions — dedupe
    /// against the setup owner). On a real switch: stash the previous owner's
    /// interface, then bring up this account's (local stash now, cloud pull next).
    private func handleAccountSignIn(_ email: String) {
        let d = UserDefaults.standard
        let owner = d.string(forKey: Self.setupOwnerKey)
        guard owner != email else { return }                  // same account refreshing
        if owner == nil {
            // First sign-in over a legacy/anonymous setup → ADOPT the current
            // interface as this account's. No reset, no rev reset: an existing
            // sync pairing keeps its continuity, and an empty cloud gets seeded
            // from this device. Stash a recovery copy under the account.
            AccountProfiles.stash(WorkspaceIO.currentSnapshot(), for: email)
            d.set(email, forKey: Self.setupOwnerKey)
            // Anchor the historical .default() store to THIS first-adopted account NOW, at
            // the moment of sign-in — not lazily on first shared-app open. Otherwise an
            // account that signs in but never opens a shared app before signing out leaves
            // the anchor unset, and the NEXT account would claim .default() (and its logins)
            // on first open — a cross-account session leak. Stamp-once is safe: a later
            // distinct account finds the anchor set and gets its own isolated jar.
            if d.string(forKey: Self.defaultSessionOwnerKey) == nil {
                d.set(email, forKey: Self.defaultSessionOwnerKey)
            }
            return
        }
        if let owner, !owner.isEmpty { AccountProfiles.stash(WorkspaceIO.currentSnapshot(), for: owner) }
        d.set(email, forKey: Self.setupOwnerKey)
        CloudSync.shared.resetRev()                           // this account's cloud must win the next pull
        if let snap = AccountProfiles.restore(for: email) {
            // Restoring a stash is not a local edit — don't bounce it back as a push
            // (a fresh-stamped push would beat the account's real cloud setup).
            CloudSync.shared.isApplyingRemote = true
            applyRemoteSnapshot(snap, ownerChanged: true)     // store ownership is switching → drop all views
            CloudSync.shared.isApplyingRemote = false
        } else {
            resetToDefaultSetup()                             // account never seen on this Mac → clean slate
        }
    }

    /// Explicit sign-out: keep the account's interface in the local stash (and its
    /// cloud copy, pushed by the flush in signOut), then reset to a clean slate so
    /// the next person/account starts from zero.
    private func handleAccountSignOut(_ email: String) {
        AccountProfiles.stash(WorkspaceIO.currentSnapshot(), for: email)
        UserDefaults.standard.set("", forKey: Self.setupOwnerKey)
        CloudSync.shared.resetRev()
        resetToDefaultSetup()
    }

    /// Factory interface: one default workspace with the default apps, nothing
    /// paused/muted, first app selected. Reuses the cloud-apply path (battle-tested
    /// for live workspace swaps), flagged as remote so it never pushes to sync.
    private func resetToDefaultSetup() {
        let fresh = WorkspaceSnapshot(
            version: WorkspaceSnapshot.currentVersion,
            exportedAt: Date(),
            apps: AppStore.defaults,
            workspaces: [Workspace(name: "Workspace 1", apps: AppStore.defaults)],
            settings: [:], paused: [], muted: [], current: nil)
        CloudSync.shared.isApplyingRemote = true
        applyRemoteSnapshot(fresh, ownerChanged: true)        // sign-out / reset → drop all views (store owner changed)
        CloudSync.shared.isApplyingRemote = false
        activeWS = 0
        if !isSecondary { WorkspacesStore.activeIndex = 0 }
    }

    @objc func presentFeedback() {
        if let url = URL(string: Entitlement.issuesURL) { NSWorkspace.shared.open(url) }
    }


    /// First-launch onboarding (shown once, ONLY when the user finishes/skips it).
    func presentOnboardingIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: "liquidpad.onboarded") else { return }
        presentOnboarding()
    }

    /// Show onboarding as a rounded content-area modal (above any app view, via
    /// mountOverlay). Used at first launch and by Settings → "Show onboarding again".
    func presentOnboarding() {
        autoHideOnResignKey = false
        let sc = ShortcutStore.get("toggle", default: .toggleDefault).display
        let ov = OnboardingOverlay(shortcut: sc) { [weak self] in
            guard let self else { return }
            UserDefaults.standard.set(true, forKey: "liquidpad.onboarded")
            self.autoHideOnResignKey = true
            self.dismissOverlay()
        }
        mountOverlay(ov)
    }

    // MARK: - Universal Float (PiP for any app)

    /// True while the current app's view is detached into the float panel.
    var isFloatingCurrent: Bool { floatedAppID != nil && floatedAppID == currentID }

    /// Detach the CURRENT app's live view into the always-on-top float panel.
    /// Works for web apps, native tools AND boards (the whole live view is
    /// re-parented, never recreated). Toggles: if the current app is already
    /// floating, this returns it. Only one float exists at a time.
    @objc func presentFloat() {
        // Already floating the current app → bring it back.
        if floatedAppID != nil && floatedAppID == currentID { returnFloat(); return }
        // Floating a *different* app → return that one first, then float this.
        if floatedAppID != nil { returnFloat() }

        guard let id = currentID, let app = apps.first(where: { $0.id == id }) else { return }
        // A paused web app has no live view to float.
        if app.nativeKind == nil && !app.isBoard && paused.contains(id) {
            select(app)   // resume so there is a live view
        }
        // The live, mounted content view is the sole subview of webCard.
        guard let live = webCard.subviews.first(where: { $0 !== floatPlaceholder }) else { return }

        floatedAppID = id
        let icon: NSImage? = IconLoader.shared.customIcon(app.id) ?? app.nativeKind?.icon ?? IconLoader.monogram(for: app)
        floatController.detach(
            view: live,
            title: app.name,
            icon: icon,
            onReturn: { [weak self] in self?.handleFloatReturned() })
        IconLoader.shared.icon(for: app) { _ in }   // warm cache; icon already set above

        // Leave a placeholder in the main panel telling the user where it went.
        showFloatPlaceholder(for: app)
        dismissOverlay()
    }

    /// Pull the floated view back into the main slide-over.
    func returnFloat() {
        guard floatedAppID != nil else { return }
        floatController.returnView()   // fires onReturn → handleFloatReturned()
    }

    /// Re-mount the previously-floated app. The live web/native view is still in
    /// `webViews`/`nativeViews` (kept alive because it stayed `currentID`), so
    /// `select` re-parents the SAME instance. Boards rebuild their container, but
    /// their member web views persist, so nothing reloads.
    private func handleFloatReturned() {
        let returnedID = floatedAppID
        floatedAppID = nil
        floatPlaceholder = nil
        guard let id = returnedID, let app = apps.first(where: { $0.id == id }) else { return }
        if app.id == currentID {
            // Force a clean re-mount of the live view into webCard.
            if app.isBoard { currentBoardSignature = [] }   // rebuild board container
            select(app)
        }
    }

    private weak var floatPlaceholder: NSView?

    private func showFloatPlaceholder(for app: WebApp,
                                      subtitle: String = "Floating in a separate window",
                                      action: Selector = #selector(returnFloatTapped)) {
        let box = NSView()
        let icon = NSImageView()
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.wantsLayer = true
        icon.layer?.cornerRadius = 14
        icon.layer?.masksToBounds = true
        if let ni = IconLoader.shared.customIcon(app.id) ?? app.nativeKind?.icon { icon.image = ni }
        else { IconLoader.shared.icon(for: app) { [weak icon] in icon?.image = $0 } }

        let name = NSTextField(labelWithString: app.name)
        name.font = .systemFont(ofSize: 15, weight: .semibold)
        name.alignment = .center
        let sub = NSTextField(labelWithString: subtitle)
        sub.font = .systemFont(ofSize: 12)
        sub.textColor = .secondaryLabelColor
        sub.alignment = .center

        let back = GlassCapsuleButton(title: "Return here", accent: true)
        back.target = self
        back.action = action

        let stack = NSStackView(views: [icon, name, sub, back])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(stack)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 60),
            icon.heightAnchor.constraint(equalToConstant: 60),
            back.heightAnchor.constraint(equalToConstant: 32),
            back.widthAnchor.constraint(greaterThanOrEqualToConstant: 120),
            stack.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: box.centerYAnchor),
        ])
        mount(box)
        floatPlaceholder = box
        placeholder = box
    }

    /// Float a specific app (from its context card): make it current, then float.
    /// Terminal "Set as home": snapshot the live tabs so reopening restores them exactly.
    private func saveTerminalArrangement(_ id: UUID) {
        if let term = nativeViews[id] as? TerminalApp {
            let n = term.saveArrangement()
            showHUD("Saved \(n) tab\(n == 1 ? "" : "s") as home — they'll reopen here")
        } else {
            showHUD("Open the terminal first, then set its tabs as home")
        }
    }

    /// Forget a terminal's sticky home arrangement (back to "reopen where you were last").
    private func clearTerminalArrangement(_ id: UUID) {
        (nativeViews[id] as? TerminalApp)?.clearHomeArrangement()
        showHUD("Cleared the saved home arrangement")
    }

    private func floatApp(_ id: UUID) {
        guard let app = apps.first(where: { $0.id == id }) else { return }
        if id != currentID { select(app) }
        presentFloat()
    }

    @objc private func returnFloatTapped() { returnFloat() }

    // MARK: - Command palette (⌘K) + workspace scenes

    /// Toggle the centred ⌘K command palette overlay.
    @objc func presentCommandPalette() {
        if activeOverlay is CommandPaletteOverlay { dismissOverlay(); return }
        let ov = CommandPaletteOverlay(
            actions: { [weak self] in self?.paletteActions() ?? [] },
            onSaveScene: { [weak self] name in
                self?.saveCurrentAsScene(named: name)
                // Refresh the palette so the new "Open scene:" row appears at once.
                (self?.activeOverlay as? CommandPaletteOverlay)?.reloadActions()
            },
            onClose: { [weak self] in self?.dismissOverlay() })
        mountOverlay(ov, focus: ov.searchField.field)
    }

    /// Build the full action list for the palette: every app/board, the standard
    /// commands, and one "Open scene:" row per saved scene.
    private func paletteActions() -> [PaletteAction] {
        var actions: [PaletteAction] = []

        for app in apps {
            // Board members are reached via their board, so skip them here.
            if isMember(app.id) { continue }
            let symbol = app.isBoard ? "rectangle.split.3x1"
                       : (app.nativeKind?.symbol ?? "globe")
            let sub = app.isBoard ? "Board" : (app.nativeKind?.title ?? app.host)
            actions.append(PaletteAction(title: "Open \(app.name)", subtitle: sub, symbol: symbol) { [weak self] in
                guard let self else { return }
                self.dismissOverlay()
                self.select(app)
            })
        }

        if let id = currentID, let app = apps.first(where: { $0.id == id }), app.nativeKind == nil, !app.isBoard {
            actions.append(PaletteAction(title: "Tweaks…", subtitle: "1-click site tweaks for \(app.name)",
                                         symbol: "wand.and.stars") { [weak self] in self?.dismissOverlay(); self?.presentTweaks(id) })
        }
        actions.append(PaletteAction(title: "Add app…", subtitle: "Add a web app or tool",
                                     symbol: "plus") { [weak self] in self?.presentAddApp() })
        actions.append(PaletteAction(title: "Settings…", subtitle: "Preferences",
                                     symbol: "gearshape") { [weak self] in self?.presentSettings() })
        actions.append(PaletteAction(title: "Report a bug or suggest a feature…", subtitle: "Opens GitHub Issues",
                                     symbol: "ladybug") { [weak self] in self?.presentFeedback() })
        actions.append(PaletteAction(title: "Save current as scene…",
                                     subtitle: "Remember these apps as a workspace",
                                     symbol: "square.stack.3d.up") { [weak self] in
            (self?.activeOverlay as? CommandPaletteOverlay)?.beginNamingScene()
        })

        for scene in ScenesStore.load() {
            actions.append(PaletteAction(title: "Open scene: \(scene.name)",
                                         subtitle: "\(scene.appIDs.count) app\(scene.appIDs.count == 1 ? "" : "s")",
                                         symbol: "square.stack.3d.up.fill") { [weak self] in
                guard let self else { return }
                self.dismissOverlay()
                self.openScene(scene)
            })
        }

        return actions
    }

    private func isMember(_ id: UUID) -> Bool {
        apps.contains { $0.isBoard && $0.memberIDs.contains(id) }
    }

    /// Save the current workspace (all non-member apps + the active one) as a scene.
    private func saveCurrentAsScene(named name: String) {
        let ids = apps.filter { !isMember($0.id) }.map { $0.id }
        var scenes = ScenesStore.load()
        if let idx = scenes.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            scenes[idx] = WorkspaceScene(id: scenes[idx].id, name: name, appIDs: ids, activeID: currentID)
        } else {
            scenes.append(WorkspaceScene(name: name, appIDs: ids, activeID: currentID))
        }
        ScenesStore.save(scenes)
    }

    /// Open a scene: select its saved active app (or the first that still exists).
    /// Simple & robust — it never adds or deletes apps.
    private func openScene(_ scene: WorkspaceScene) {
        let existing = scene.appIDs.filter { id in apps.contains { $0.id == id } }
        let targetID = scene.activeID.flatMap { id in existing.contains(id) ? id : nil } ?? existing.first
        guard let id = targetID, let app = apps.first(where: { $0.id == id }) else { NSSound.beep(); return }
        select(app)
    }

    private func menuItem(_ title: String, _ symbol: String, _ action: Selector) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: "")
        let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        it.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
        return it
    }

    @objc private func showMenu(_ sender: NSButton) {
        let menu = NSMenu()
        // The old top toolbar, now living here.
        if let id = currentID, let app = apps.first(where: { $0.id == id }), app.nativeKind == nil, !app.isBoard {
            menu.addItem(menuItem("Home", "house", #selector(goHome)))
            menu.addItem(menuItem("Reload", "arrow.clockwise", #selector(reloadCurrent)))
            menu.addItem(menuItem("Picture in Picture", "pip.enter", #selector(pipCurrent)))
            menu.addItem(menuItem("Tweaks…", "wand.and.stars", #selector(tweaksCurrent)))
            menu.addItem(menuItem(muted.contains(id) ? "Unmute" : "Mute",
                                  muted.contains(id) ? "speaker.slash" : "speaker.wave.2", #selector(toggleMuteCurrent)))
            menu.addItem(menuItem(paused.contains(id) ? "Resume" : "Pause (free RAM)",
                                  paused.contains(id) ? "play.circle" : "pause.circle", #selector(togglePauseCurrent)))
            menu.addItem(.separator())
            menu.addItem(menuItem("Set this page as home", "house.circle", #selector(setHomePage)))
            menu.addItem(menuItem("Open in browser", "arrow.up.forward.app", #selector(openInBrowser)))
            menu.addItem(.separator())
        }
        if currentID != nil {
            let floating = (floatedAppID == currentID)
            menu.addItem(menuItem(floating ? "Return from Float" : "Float (always on top)",
                                  floating ? "arrow.down.right.and.arrow.up.left" : "macwindow.on.rectangle",
                                  #selector(presentFloat)))
        }
        if currentID != nil { menu.addItem(menuItem("Remove this app", "trash", #selector(removeCurrent))); menu.addItem(.separator()) }

        menu.addItem(menuItem("Command Palette…", "command", #selector(presentCommandPalette)))
        menu.addItem(menuItem("Add app…", "plus", #selector(presentAddApp)))
        menu.addItem(menuItem("Settings…", "gearshape", #selector(presentSettings)))
        menu.addItem(menuItem("Report a bug…", "ladybug", #selector(presentFeedback)))
        menu.addItem(menuItem("Refresh all icons", "arrow.triangle.2.circlepath", #selector(refreshAllIcons)))
        menu.addItem(menuItem("Reset apps to defaults", "arrow.counterclockwise", #selector(resetApps)))
        menu.addItem(.separator())
        let launch = NSMenuItem(title: "Launch at login",
                                action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launch.state = Self.launchAtLoginEnabled ? .on : .off
        menu.addItem(launch)
        menu.addItem(menuItem("Support LiquidPad ♥", "heart", #selector(donate)))
        menu.addItem(menuItem("Quit LiquidPad", "power", #selector(NSApplication.terminate(_:))))
        menu.items.forEach { if $0.target == nil { $0.target = self } }
        menu.popUp(positioning: nil,
                   at: NSPoint(x: sender.bounds.midX, y: sender.bounds.minY), in: sender)
    }

    @objc private func removeCurrent() {
        if let id = currentID, let app = apps.first(where: { $0.id == id }) { remove(app) }
    }

    @objc private func refreshAllIcons() {
        IconLoader.shared.autoRefresh(workspaces.flatMap { $0.apps }, force: true)
        rebuildRail()
    }

    @objc private func resetApps() {
        if floatedAppID != nil { floatController.extractView(); floatedAppID = nil; floatPlaceholder = nil }
        webViews.values.forEach { $0.removeFromSuperview() }
        webViews.removeAll()
        nativeViews.values.forEach { $0.removeFromSuperview() }
        nativeViews.removeAll()
        musicSourceID = nil; musicArtURL = ""; showMusicBar(false)
        currentBoardSignature = []
        paused.removeAll(); PausedStore.save(paused)
        muted.removeAll(); MutedStore.save(muted)
        apps = AppStore.defaults
        AppStore.save(apps)
        currentID = apps.first?.id
        rebuildRail()
        if let app = apps.first { select(app) }
    }

    // MARK: - Window delegate / persistence

    /// Run the live "extra glass" backdrop blur whenever the panel is on screen. Focus
    /// must NOT change the look (the glass has to stay identical when you click away),
    /// so the only gate is occlusion: when the panel is fully covered or hidden the
    /// per-frame backdrop capture is dropped — invisible, so no visual difference.
    private func refreshGlassActivity() {
        glassBlur.active = panel.occlusionState.contains(.visible)
    }

    func windowDidBecomeKey(_ notification: Notification) { refreshGlassActivity() }
    func windowDidChangeOcclusionState(_ notification: Notification) { refreshGlassActivity() }

    func windowDidResignKey(_ notification: Notification) {
        if windowMode { refreshGlassActivity(); return }   // a real app window stays open when it loses focus
        let prefHide = UserDefaults.standard.object(forKey: "liquidpad.autohide") as? Bool ?? true
        // Never auto-hide while an OAuth / options popup is open — otherwise the
        // sign-in window's focus collapses the panel and the flow looks broken.
        if isVisible && autoHideOnResignKey && prefHide && popupWindows.isEmpty { hide() }
        else { refreshGlassActivity() }   // pinned + visible but unfocused → glass stays fully active
    }

    /// Release everything a closed (secondary) controller holds. Timers/monitors capture
    /// self weakly so they never blocked dealloc — but a non-invalidated Timer keeps firing
    /// on the run loop forever, a live DispatchSource must be cancelled before release, and
    /// event monitors stay registered until removeMonitor. This makes closing a window
    /// actually reclaim its resources instead of leaking them for the process lifetime.
    deinit {
        statsTimer?.invalidate()
        idleTimer?.invalidate()
        evictionTimer?.invalidate()
        maintenanceTimer?.invalidate()
        quickSwitchPoll?.invalidate()
        memoryPressureSource?.cancel()         // GCD sources MUST be cancelled, not just released
        if let m = zoomMonitor { NSEvent.removeMonitor(m) }
        if let m = quickSwitchMonitor { NSEvent.removeMonitor(m) }
        if let m = dragMonitor { NSEvent.removeMonitor(m) }
        if let tok = termTabObserver { NotificationCenter.default.removeObserver(tok) }
        if let token = keepAliveActivity { ProcessInfo.processInfo.endActivity(token) }
        // Tear down web views (each owns a WebContent process + message handlers).
        for id in Array(webViews.keys) { unloadWebView(id) }
        // Drop the delegate before closing so windowWillClose can't re-enter us mid-dealloc.
        let popups = popupWindows; popupWindows = [:]
        for (_, win) in popups { win.delegate = nil; win.close() }
        // NOTE: app-level singleton callbacks (AccountSession/CloudSync/Updater) are only
        // ever set by the PRIMARY (which lives for the whole process), so they are not
        // nilled here — a secondary must never clobber the primary's live callbacks.
    }

    func windowWillClose(_ notification: Notification) {
        guard let win = notification.object as? NSWindow else { return }
        popupWindows = popupWindows.filter { $0.value !== win }
        // A secondary "new window" was closed → let the app delegate release us, which
        // triggers deinit above to tear down timers/monitors/web views. We just stop
        // loading here so teardown is immediate, then hand back to the delegate.
        if isSecondary, win === panel {
            webViews.values.forEach { $0.stopLoading() }
            onClose?()
        }
    }

    /// Clamp every manual resize to the screen so dragging can't exceed it.
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        let m = screenMax()
        return NSSize(width: min(frameSize.width, m.width), height: min(frameSize.height, m.height))
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard !inNativeFullScreen else { return }
        let f = panel.frame
        panelWidth = f.width
        panelHeight = f.height
        Self.saveSize(f.size)
        // Slide-over re-anchors to the right edge after a resize; a desktop window is a real
        // window the user can place anywhere, so leave it where they dragged it.
        if !windowMode, let screen = panel.screen {
            let vf = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: vf.maxX - f.width - edgeMargin, y: f.origin.y))
        }
    }

    // MARK: - Native full-screen lifecycle

    /// Captured ON ENTRY to native full screen: the exact frame and the mode the
    /// window was in. Exit restores THESE — not a recomputed default (which shrank
    /// the slide-over to its factory size), and not the live pref (which can change
    /// while full screen and leave a slide panel wearing the desktop window config).
    private var preNativeFSFrame: NSRect?
    private var preNativeFSWindowMode = false

    func windowWillEnterFullScreen(_ notification: Notification) {
        if !inNativeFullScreen {
            preNativeFSFrame = panel.frame
            preNativeFSWindowMode = windowMode
        }
        inNativeFullScreen = true
        setTrafficLights(visible: true)   // let macOS manage them in full screen (kept perfect)
    }
    func windowDidEnterFullScreen(_ notification: Notification) { inNativeFullScreen = true }
    func windowWillExitFullScreen(_ notification: Notification) { inNativeFullScreen = true }
    func windowDidExitFullScreen(_ notification: Notification) {
        inNativeFullScreen = false
        setTrafficLights(visible: false)   // back to windowed → hide them again (reveal on hover)
        let restore = preNativeFSFrame
        preNativeFSFrame = nil
        if windowMode {
            // Desktop mode: come back as a normal app window — at the exact pre-FS
            // frame when we entered from desktop mode, else a sane centered one.
            restoreDesktopWindow(frame: preNativeFSWindowMode ? restore : nil)
        } else {
            // Slide-over: fully re-assert the overlay window config (level, floating
            // panel, collection behavior, size caps). Only patching collectionBehavior
            // here let a leftover desktop config (normal level, no auto-hide) survive
            // on the slide panel — the "desktop window AND slide panel" hybrid.
            configurePanel()
            autoHideOnResignKey = true
            if !preNativeFSWindowMode, let f = restore.map(clampedToVisible) {
                // The EXACT pre-full-screen panel: same size, same spot — no reset.
                panelWidth = f.width; panelHeight = f.height
                Self.saveSize(f.size)
                panel.setFrame(f, display: true)
            } else {
                resetWindowSize()             // entered from desktop mode → no slide frame to restore
            }
        }
    }

    /// Clamp a restored frame into the current screen so it can never come back
    /// degenerate or fully off-screen (e.g. the display changed while full screen).
    private func clampedToVisible(_ restore: NSRect) -> NSRect {
        let vf = (panel.screen ?? screenForMouse() ?? NSScreen.main)?.visibleFrame ?? restore
        var f = restore
        f.size.width = max(360, min(f.width, vf.width))
        f.size.height = max(420, min(f.height, vf.height))
        if !vf.intersects(f) {
            f.origin = NSPoint(x: vf.maxX - f.width - edgeMargin, y: vf.minY + (vf.height - f.height) / 2)
        }
        return f
    }

    /// Desktop mode: a real, centered app window — normal level, no overlay/all-Spaces, no
    /// auto-hide. Used after exiting full screen so it never collapses into the slide look.
    /// Pass the pre-full-screen `frame` to come back exactly where the window was.
    private func restoreDesktopWindow(frame: NSRect? = nil) {
        autoHideOnResignKey = false
        panel.isFloatingPanel = false
        panel.level = .normal
        panel.collectionBehavior = [.fullScreenPrimary]
        let vf = (panel.screen ?? screenForMouse() ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let f: NSRect
        if let frame {
            f = clampedToVisible(frame)       // the exact pre-FS desktop window
        } else {
            let w = min(max(1000, panelWidth), vf.width - 80)
            let h = min(max(720, panelHeight), vf.height - 80)
            f = NSRect(x: vf.minX + (vf.width - w) / 2, y: vf.minY + (vf.height - h) / 2, width: w, height: h)
        }
        panelWidth = f.width; panelHeight = f.height
        Self.saveSize(f.size)
        panel.setFrame(f, display: true)
    }
    /// Any resize that isn't a user drag or full-screen is content-driven (AppKit
    /// auto-fitting the window to its content). Snap it straight back to the size
    /// the user actually wants, so add-app / add-workspace can't move the window.
    func windowDidResize(_ notification: Notification) {
        guard !inNativeFullScreen, !panel.inLiveResize else { return }
        let f = panel.frame
        // Only auto-snap the slide-over back to size; a desktop window manages its own size
        // (and the snap is what made it collapse to a thin panel when leaving full screen).
        if !windowMode, f.width < 320 || f.height < 340 { resetWindowSize() }
    }

    /// Moving to another display re-caps the panel and shrinks it if it no longer
    /// fits, so it never spills off a smaller screen.
    func windowDidChangeScreen(_ notification: Notification) {
        let m = screenMax()
        panel.maxSize = m
        var f = panel.frame
        if f.width > m.width || f.height > m.height {
            f.size = NSSize(width: min(f.width, m.width), height: min(f.height, m.height))
            if let vf = panel.screen?.visibleFrame { f.origin.x = vf.maxX - f.width - edgeMargin }
            panel.setFrame(f, display: true)
        }
    }

    private static let currentKey = "liquidpad.current"
    private static let sizeKey = "liquidpad.size"

    static var launchAtLoginEnabled: Bool { SMAppService.mainApp.status == .enabled }

    @objc func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() }
            else { try service.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't update launch at login"
            alert.informativeText = "Move LiquidPad.app into /Applications, then try again."
            alert.runModal()
        }
    }

    private static func savedSize() -> NSSize {
        let arr = UserDefaults.standard.array(forKey: sizeKey) as? [Double]
        if let arr, arr.count == 2, arr[0] >= 340, arr[1] >= 360 {
            // Honour a saved size, but never let it exceed the current screen
            // (e.g. a size saved on a big external display, reopened on a laptop).
            let vf = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            return NSSize(width: min(arr[0], vf.width - 40), height: min(arr[1], vf.height))
        }
        // Compact, screen-aware default: a slim column that never dominates a
        // small laptop display, so Settings / account stay reachable. ~420pt,
        // shrinking further on 11"/13" MacBooks.
        let vf = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w = min(420, max(360, vf.width * 0.30))
        let h = min(vf.height * 0.90, 1000)
        return NSSize(width: w, height: h)
    }

    private static func saveSize(_ size: NSSize) {
        UserDefaults.standard.set([Double(size.width), Double(size.height)], forKey: sizeKey)
    }

    private func screenForMouse() -> NSScreen? {
        let loc = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(loc, $0.frame, false) } ?? NSScreen.main
    }
}

// MARK: - WebKit delegates (OAuth popups + persistent mute)

extension SlideOverController: WKScriptMessageHandler {
    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "lpfs" {
            guard message.webView === pipWebView else { return }
            let body = message.body as? [String: Any]
            // Embed failed (owner disabled embedding / unavailable) → fall back to
            // the full watch page, which plays any video.
            if body?["err"] != nil { pipFallbackToFullPage(); return }
            // Full-screen enter/exit → hide/show the float window so its placeholder
            // box doesn't sit on top of the full-screen video.
            floatController.setPanelHidden((body?["fs"] as? Bool) ?? false)
            return
        }
        if message.name == "lpplay" {
            guard let wv = message.webView, let id = webViews.first(where: { $0.value === wv })?.key,
                  let body = message.body as? [String: Any] else { return }
            let playing = body["playing"] as? Bool ?? false
            if playing {
                lastPlayingAt[id] = Date()   // hysteresis anchor (see applyMediaSuspension)
                if playingApps.insert(id).inserted { applyMediaSuspension() }
            } else {
                // Do NOT suspend the instant a page reports not-playing: a backgrounded
                // music/video player reports a brief not-playing between tracks, during an
                // ad, or while buffering/seeking — and suspending in that gap freezes the
                // page so the NEXT track can never start (a suspended page can't play), which
                // silently kills background playback. The hysteresis window in
                // applyMediaSuspension keeps it alive across the gap; we just re-evaluate
                // once the window elapses so a genuinely-stopped page is still released.
                if playingApps.remove(id) != nil { applyMediaSuspension() }
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.mediaKeepAliveGrace + 0.2) { [weak self] in
                    self?.applyMediaSuspension()
                }
            }
            return
        }
        // "Add to LiquidPad" pressed on a Chrome Web Store page (our injected button).
        if message.name == "lpextinstall" {
            guard #available(macOS 15.4, *), let body = message.body as? [String: Any],
                  let id = body["id"] as? String else { return }
            // SECURITY: only honor installs posted FROM an actual Chrome Web Store page.
            // The handler is registered on every web view, so without this any malicious
            // page could silently install an attacker-published extension that then runs
            // content scripts across ALL the user's logged-in apps.
            let srcHost = (message.frameInfo.request.url?.host ?? message.webView?.url?.host)?.lowercased()
            guard let host = srcHost,
                  host == "chromewebstore.google.com" || host.hasSuffix(".chromewebstore.google.com") else { return }
            // The store ID alphabet is 32 chars of a-p; reject anything else outright.
            guard id.count == 32, id.allSatisfy({ ("a"..."p").contains($0) }) else { return }
            showHUD("Installing extension…")
            ExtensionManager.shared.installFromStore(extensionID: id) { [weak self] result in
                DispatchQueue.main.async {
                    switch result {
                    case .success(let m): self?.showHUD("Added “\(m.name)” ✓"); self?.rebuildWorkspaceBar()
                    case .failure(let e): self?.showHUD("Couldn't add: \(e.localizedDescription)")
                    }
                }
            }
            return
        }
        // A blob:/data: download intercepted in the page (Telegram etc.).
        if message.name == "lpdownload" {
            guard let body = message.body as? [String: Any], let dataUrl = body["dataUrl"] as? String else { return }
            saveDataURLDownload(name: (body["name"] as? String) ?? "", dataUrl: dataUrl)
            return
        }
        if message.name == Badges.channel {
            guard let wv = message.webView,
                  let id = webViews.first(where: { $0.value === wv })?.key else { return }
            setBadge(Badges.parseCount(message.body), for: id)
            return
        }
        if message.name == NotificationBridge.channel {
            let b = message.body as? [String: Any]
            // A web page controls these strings; strip control chars and cap length
            // before they reach the native banner so a page can't inject control
            // sequences or spam an oversized system-wide notification.
            let title = Self.sanitizeNotificationText(b?["title"] as? String ?? "", max: 200)
            let body = Self.sanitizeNotificationText(b?["body"] as? String ?? "", max: 500)
            let tag = Self.sanitizeNotificationText(b?["tag"] as? String ?? "", max: 200)
            // Carry the POSTING app's icon (WhatsApp, Gmail…) on the notification.
            // We present INSIDE the icon callback (guarded once) so the icon is
            // actually resolved — even if it wasn't cached yet. Respect DND.
            if let wv = message.webView, let id = webViews.first(where: { $0.value === wv })?.key {
                // Muting an app (toolbar) now also silences its notifications.
                if muted.contains(id) { return }
                if workspaceIsDND(forAppID: id) { return }
                // Maintenance reload in progress: the page replays its backlog as it
                // reconnects — swallow those banners (badges still update).
                if let until = maintenanceMutedUntil[id], until > Date() { return }
                if !allowNotification(appID: id, title: title, body: body, tag: tag) { return }   // dedup + rate-limit
                // Resolve across ALL workspaces: a kept-alive app in another
                // workspace can fire while you're elsewhere, and we still want its
                // name/icon + correct tap-routing.
                if let app = workspaces.flatMap({ $0.apps }).first(where: { $0.id == id }) {
                    if let native = app.nativeKind {
                        NotificationBridge.present(title: title, body: body, appName: app.name,
                                                   icon: IconLoader.shared.customIcon(id) ?? native.icon, appID: id)
                    } else {
                        var done = false
                        IconLoader.shared.icon(for: app) { img in
                            guard !done else { return }   // icon(for:) may call back twice
                            done = true
                            NotificationBridge.present(title: title, body: body, appName: app.name, icon: img, appID: id)
                        }
                    }
                    return
                }
            }
            NotificationBridge.present(title: title, body: body)
            return
        }
        guard message.name == "lpmusic",
              let wv = message.webView,
              let id = webViews.first(where: { $0.value === wv })?.key,
              let body = message.body as? [String: Any] else { return }
        updateMusic(appID: id,
                    title: body["title"] as? String ?? "",
                    artist: body["artist"] as? String ?? "",
                    art: body["art"] as? String ?? "",
                    playing: body["playing"] as? Bool ?? false,
                    has: body["has"] as? Bool ?? false)
    }

    /// Strip control characters (newlines/escape sequences a page could inject) and
    /// cap length before web-supplied text reaches a native system notification.
    static func sanitizeNotificationText(_ s: String, max: Int) -> String {
        let stripped = String(s.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.count > max ? String(stripped.prefix(max)) : stripped
    }
}

extension SlideOverController: WKUIDelegate, WKNavigationDelegate {

    /// Google/OAuth sign-in opens a popup window. Give it a real web view sharing
    /// the same (isolated) session, in a small floating panel that self-closes.
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        // A link the user CLICKED (target="_blank" / window.open from a gesture →
        // .linkActivated) opens in the default browser when the pref is on. OAuth /
        // account popups are opened by JS (.other), so they fall through and stay
        // in-app below, preserving session linkage.
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url,
           let s = url.scheme?.lowercased(), s == "http" || s == "https" {
            let sameSite: Bool = {
                guard let host = url.host, let home = homeHost(for: webView) else { return false }
                return Self.isSameSite(host, home)
            }()
            if sameSite {
                // A same-site "open in new tab/window" link the user CLICKED (e.g. a
                // Bandcamp artist on its own <name>.bandcamp.com subdomain) → navigate
                // IN PLACE in the app's own web view. LiquidPad runs one view per app
                // (no tabs), so spawning a popup panel for ordinary in-site navigation is
                // the wrong model — Arc/Safari-style in-app navigation is what's expected.
                // OAuth / account popups are JS-driven (.other), not .linkActivated, so
                // they still fall through to the real popup path below.
                webView.load(navigationAction.request)
                return nil
            }
            // External clicked link → the system browser when the pref is on; otherwise
            // it falls through to an in-app popup window below (unchanged).
            if openLinksInBrowser {
                NSWorkspace.shared.open(url)
                return nil
            }
        }
        // Open new windows IN-APP so account / OAuth flows (e.g. adding a second
        // Google account) stay inside LiquidPad and keep their session linkage,
        // instead of jumping out to the system browser. Downloads opened via a
        // new window are caught by the popup's download handler below.
        // Nested popups (some Google flows open a second window) need this too.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        let popup = WKWebView(frame: NSRect(x: 0, y: 0, width: 560, height: 680),
                              configuration: configuration)
        popup.customUserAgent = safariUA
        popup.uiDelegate = self
        popup.navigationDelegate = self

        let win = NSPanel(contentRect: popup.frame,
                          styleMask: [.titled, .closable, .resizable],
                          backing: .buffered, defer: false)
        win.title = "LiquidPad"
        win.contentView = popup
        win.center()
        win.level = .modalPanel        // above the slide-over panel so it's visible
        win.isReleasedWhenClosed = false
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        win.delegate = self            // clean up if closed via the red button
        // Let the user pop this in-app window out to their default browser.
        let accVC = NSTitlebarAccessoryViewController()
        let openBtn = NSButton(title: "Open in Browser \u{2197}", target: self,
                               action: #selector(openPopupInBrowser(_:)))
        openBtn.bezelStyle = .rounded
        openBtn.controlSize = .small
        openBtn.translatesAutoresizingMaskIntoConstraints = false
        // Wrap in a container so the button keeps a margin from the window's right
        // edge instead of being glued to it.
        let accView = NSView()
        accView.addSubview(openBtn)
        NSLayoutConstraint.activate([
            openBtn.leadingAnchor.constraint(equalTo: accView.leadingAnchor),
            openBtn.trailingAnchor.constraint(equalTo: accView.trailingAnchor, constant: -12),
            openBtn.topAnchor.constraint(equalTo: accView.topAnchor),
            openBtn.bottomAnchor.constraint(equalTo: accView.bottomAnchor),
        ])
        accVC.view = accView
        accVC.layoutAttribute = .trailing
        win.addTitlebarAccessoryViewController(accVC)
        popupWindows[ObjectIdentifier(popup)] = win
        // The slide-over is a non-activating agent panel, so the app is usually
        // INACTIVE. An OAuth popup you can't type your password into is the result:
        // it opens unfocused or behind. Activate the app and make the popup key so
        // the Google/X/Claude sign-in is interactive like a normal browser window.
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()
        DispatchQueue.main.async { popup.window?.makeFirstResponder(popup) }
        return popup
    }

    func webViewDidClose(_ webView: WKWebView) {
        let key = ObjectIdentifier(webView)
        popupWindows[key]?.close()
        popupWindows[key] = nil
    }

    /// File uploads (`<input type="file">`): macOS WKWebView shows NO file picker
    /// unless the app implements this — without it, clicking "choose a photo" does
    /// nothing. Present an open panel and hand the chosen URLs back to the page.
    func webView(_ webView: WKWebView,
                 runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canCreateDirectories = false
        // Two things broke file uploads (Telegram / Reddit / anywhere with <input type=file>):
        // 1) the picker was a SHEET on the borderless non-activating panel, which doesn't
        //    present reliably; present it as its own window instead.
        // 2) the moment the picker took key focus, the slide-over resigned key and auto-hid,
        //    taking the picker down with it. Suspend auto-hide until the picker closes.
        let prevAutoHide = autoHideOnResignKey
        autoHideOnResignKey = false
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] resp in
            completionHandler(resp == .OK ? panel.urls : nil)
            self?.autoHideOnResignKey = prevAutoHide
        }
    }

    /// Pop the current in-app popup window's page out to the system default browser.
    @objc func openPopupInBrowser(_ sender: NSButton) {
        guard let wv = sender.window?.contentView as? WKWebView, let url = wv.url else { return }
        NSWorkspace.shared.open(url)
        sender.window?.close()
    }

    /// Home host of the app owning a (main) web view — lets us tell an external link
    /// click apart from in-app navigation. Nil for popups (not tracked in `webViews`).
    private func homeHost(for webView: WKWebView) -> String? {
        guard let id = webViews.first(where: { $0.value === webView })?.key,
              let app = apps.first(where: { $0.id == id }) else { return nil }
        return app.requestURL?.host
    }

    /// Same-registrable-site test for routing clicked links (in-app vs browser/popup).
    /// Case-insensitive (DNS is) and dot-boundary anchored so a look-alike domain can't
    /// pass: "evil-bandcamp.com" must NOT match "bandcamp.com" — only "bandcamp.com"
    /// itself or a real "<sub>.bandcamp.com" subdomain (and the www↔bare pair) do.
    static func isSameSite(_ a: String, _ b: String) -> Bool {
        let x = a.lowercased(), y = b.lowercased()
        return x == y || x.hasSuffix("." + y) || y.hasSuffix("." + x)
    }

    /// Grant camera / microphone to web apps (Google Meet, Whereby, etc.). Without
    /// this WKWebView denies getUserMedia by default. The OS still gates the real
    /// hardware behind its own TCC prompt (driven by the Info.plist usage strings).
    @available(macOS 12.0, *)
    func webView(_ webView: WKWebView,
                 requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(.grant)
    }

    /// Route non-web schemes (mailto:, tel:, zoommtg:, slack:, msteams:, facetime:
    /// …) to the system so links that open other apps work, instead of failing
    /// inside the web view. Download links become downloads; http/https proceed.
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.shouldPerformDownload { decisionHandler(.download); return }
        if let url = navigationAction.request.url, let scheme = url.scheme?.lowercased(),
           scheme != "http", scheme != "https", scheme != "about", scheme != "blob", scheme != "data" {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        // A same-frame link click to a DIFFERENT site opens in the default browser when
        // enabled; navigation within the same app/site stays in-app.
        if openLinksInBrowser, navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url,
           let s = url.scheme?.lowercased(), s == "http" || s == "https",
           let host = url.host, let home = homeHost(for: webView),
           !Self.isSameSite(host, home) {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    /// A response WebKit can't display (a file with Content-Disposition: attachment,
    /// a zip/dmg/pdf forced download, …) becomes a download to ~/Downloads.
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        // Honor `Content-Disposition: attachment` even for displayable types (image / pdf /
        // video) — e.g. Telegram serves file downloads through a service worker that streams
        // an attachment response; without this WebKit would just SHOW it instead of saving.
        if let http = navigationResponse.response as? HTTPURLResponse,
           let cd = http.value(forHTTPHeaderField: "Content-Disposition"),
           cd.lowercased().contains("attachment") {
            decisionHandler(.download); return
        }
        decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = downloadHandler
    }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = downloadHandler
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Re-sync the mute flag for this app after every navigation.
        if let id = webViews.first(where: { $0.value === webView })?.key {
            // A page just (re)loaded → it's about to replay its whole unread backlog as
            // notifications (Telegram does this on every reconnect). Mark the load time so
            // allowNotification() drops that burst; real-time messages arrive later and ring.
            lastWebLoadAt[id] = Date()
            Self.nativeSetMuted(webView, muted.contains(id))
            webView.evaluateJavaScript(Self.muteJS(muted.contains(id)))
            // The reloaded app has painted: drop the snapshot we showed on return.
            if restoreOverlayID == id {
                // A hair of delay lets the fresh page paint before the cross-fade.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                    if self?.restoreOverlayID == id { self?.clearRestoreSnapshot() }
                }
            }
        }
    }
}


extension NSView {
    /// Recursively mark this view and every descendant as needing display — used to
    /// repaint custom-drawn, brand-tinted views (tabs, toggles, pills) after the
    /// accent or color mode changes.
    func setNeedsDisplayDeep() {
        needsDisplay = true
        subviews.forEach { $0.setNeedsDisplayDeep() }
    }
}

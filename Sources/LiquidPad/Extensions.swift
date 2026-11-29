import AppKit
import WebKit

// Chrome-format browser extensions (the WebExtensions standard: MV2/MV3) running
// natively in LiquidPad's WebKit views via the WKWebExtension API (macOS 15.4+).
// No Chromium. Content scripts, background service workers, action popups and
// storage all work; install an UNPACKED extension folder (the one with
// manifest.json). Proven against a WKWebView probe before shipping.

@available(macOS 15.4, *)
final class ExtTab: NSObject, WKWebExtensionTab {
    weak var wv: WKWebView?
    weak var win: ExtWindow?
    weak var hostWindow: NSWindow?      // the macOS window (for tabs an extension opens)
    init(_ wv: WKWebView, _ win: ExtWindow) { self.wv = wv; self.win = win }
    func webView(for context: WKWebExtensionContext) -> WKWebView? { wv }
    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { win }
    func url(for context: WKWebExtensionContext) -> URL? { wv?.url }
    func title(for context: WKWebExtensionContext) -> String? { wv?.title }
    func isSelected(for context: WKWebExtensionContext) -> Bool { win?.active === self }
    // Navigation — without loadURL, a login/OAuth page an extension opens just shows
    // a blank window (the extension navigates the tab through these methods).
    func loadURL(_ url: URL, for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        wv?.load(URLRequest(url: url)); completionHandler(nil)
    }
    func reload(fromOrigin: Bool, for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        if fromOrigin { wv?.reloadFromOrigin() } else { wv?.reload() }; completionHandler(nil)
    }
    func goBack(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) { wv?.goBack(); completionHandler(nil) }
    func goForward(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) { wv?.goForward(); completionHandler(nil) }
    func activate(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        hostWindow?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); completionHandler(nil)
    }
    func close(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        hostWindow?.close(); completionHandler(nil)
    }
}

@available(macOS 15.4, *)
final class ExtWindow: NSObject, WKWebExtensionWindow {
    var tabs: [ExtTab] = []
    weak var active: ExtTab?
    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] { tabs }
    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? { active ?? tabs.first }
    func windowType(for context: WKWebExtensionContext) -> WKWebExtension.WindowType { .normal }
    func windowState(for context: WKWebExtensionContext) -> WKWebExtension.WindowState { .normal }
    func isPrivate(for context: WKWebExtensionContext) -> Bool { false }
}

/// Installed-extension metadata persisted in UserDefaults; the unpacked files live
/// in Application Support/LiquidPad/Extensions/<id>/.
struct InstalledExtension: Codable {
    var id: String
    var name: String
    var dir: String        // folder name under the Extensions root
    var enabled: Bool = true
}

@available(macOS 15.4, *)
final class ExtensionManager: NSObject, WKWebExtensionControllerDelegate, WKUIDelegate, WKNavigationDelegate, NSPopoverDelegate, NSWindowDelegate {
    static let shared = ExtensionManager()

    let controller = WKWebExtensionController()
    private let window = ExtWindow()
    private var tabsByView: [ObjectIdentifier: ExtTab] = [:]
    private var contextsByID: [String: WKWebExtensionContext] = [:]

    /// Where action popups anchor (the puzzle button in the bar). Set by the controller.
    weak var popupAnchor: NSView?
    /// Called after install/remove so the UI (Settings / puzzle button) can refresh.
    var onChange: (() -> Void)?

    private static let metaKey = "liquidpad.extensions.v1"

    static var root: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LiquidPad/Extensions", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    override init() {
        super.init()
        controller.delegate = self
        controller.didOpenWindow(window)
        loadInstalled()
    }

    // MARK: persistence

    func installed() -> [InstalledExtension] {
        guard let data = UserDefaults.standard.data(forKey: Self.metaKey),
              let list = try? JSONDecoder().decode([InstalledExtension].self, from: data) else { return [] }
        return list
    }
    private func saveInstalled(_ list: [InstalledExtension]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: Self.metaKey)
    }

    private func loadInstalled() {
        for ext in installed() where ext.enabled {
            let dir = Self.root.appendingPathComponent(ext.dir, isDirectory: true)
            Self.flattenWasm(in: dir)      // fix already-installed extensions too (e.g. Dashlane)
            load(resourceBaseURL: dir, id: ext.id)
        }
    }

    /// WKWebExtension resolves some resources — notably `.wasm` — only from the
    /// extension ROOT, but bundlers place them in subfolders. So an extension that
    /// fetches e.g. `argon2.wasm` (Dashlane's password-hashing module) fails with
    /// "Unable to find … invalid path", and its background never finishes loading.
    /// Mirror every .wasm to the root by basename so those fetches resolve.
    static func flattenWasm(in dir: URL) {
        let fm = FileManager.default
        guard let en = fm.enumerator(at: dir, includingPropertiesForKeys: nil) else { return }
        for case let url as URL in en where url.pathExtension == "wasm" {
            let dest = dir.appendingPathComponent(url.lastPathComponent)
            if !fm.fileExists(atPath: dest.path) { try? fm.copyItem(at: url, to: dest) }
        }
    }

    // MARK: install / remove

    private func fail(_ msg: String) -> Error {
        NSError(domain: "LiquidPad", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
    }

    /// Find the folder that actually holds manifest.json (root, or one level down —
    /// zips/crx often wrap their files in a subfolder).
    private func manifestDir(in root: URL) -> URL? {
        let fm = FileManager.default
        if fm.fileExists(atPath: root.appendingPathComponent("manifest.json").path) { return root }
        if let items = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey]) {
            for item in items where (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                if fm.fileExists(atPath: item.appendingPathComponent("manifest.json").path) { return item }
            }
        }
        return nil
    }

    private func unzip(_ zip: URL, to dest: URL) throws {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-x", "-k", zip.path, dest.path]
        try p.run(); p.waitUntilExit()
        if p.terminationStatus != 0 { throw fail("Couldn't unzip the extension.") }
    }

    /// A .crx is a small header followed by a ZIP. Strip the header → ZIP bytes.
    private func zipBytes(fromCRX data: Data) -> Data? {
        let b = [UInt8](data.prefix(16))
        guard b.count >= 16, b[0] == 0x43, b[1] == 0x72, b[2] == 0x32, b[3] == 0x34 else { // "Cr24"
            return data.starts(with: [0x50, 0x4B]) ? data : nil                            // already a zip?
        }
        // Parse length fields as UInt32 (avoid sign extension) and fold into the start
        // offset with overflow checks so a malformed header can't produce an OOB slice.
        func u32(_ o: Int) -> UInt32 { UInt32(b[o]) | (UInt32(b[o+1]) << 8) | (UInt32(b[o+2]) << 16) | (UInt32(b[o+3]) << 24) }
        let start: UInt32
        if b[4] == 3 {                                        // CRX3: 12 + headerLen
            let (s, ov) = UInt32(12).addingReportingOverflow(u32(8))
            if ov { return nil }; start = s
        } else {                                              // CRX2: 16 + pubKeyLen + sigLen
            let (s1, ov1) = UInt32(16).addingReportingOverflow(u32(8))
            if ov1 { return nil }
            let (s2, ov2) = s1.addingReportingOverflow(u32(12))
            if ov2 { return nil }; start = s2
        }
        let startInt = Int(start)
        return startInt < data.count ? data.subdata(in: startInt..<data.count) : nil
    }

    /// Common tail: copy an unpacked dir into Application Support, load + persist it.
    private func installUnpacked(sourceDir: URL, completion: @escaping (Result<InstalledExtension, Error>) -> Void) {
        guard FileManager.default.fileExists(atPath: sourceDir.appendingPathComponent("manifest.json").path) else {
            completion(.failure(fail("No manifest.json found — that isn't an unpacked extension."))); return
        }
        let id = UUID().uuidString
        let dest = Self.root.appendingPathComponent(id, isDirectory: true)
        do { try FileManager.default.copyItem(at: sourceDir, to: dest) }
        catch { completion(.failure(error)); return }
        Self.flattenWasm(in: dest)        // make .wasm modules resolvable (Dashlane's argon2 etc.)
        Task { @MainActor in
            do {
                let ext = try await WKWebExtension(resourceBaseURL: dest)
                let ctx = self.configure(ext)
                try self.controller.load(ctx)
                if !ctx.errors.isEmpty { NSLog("LiquidPad ext '%@' load errors: %@", ext.displayName ?? "?", ctx.errors.map { ($0 as NSError).localizedDescription }.joined(separator: " | ")) }
                self.contextsByID[id] = ctx
                let meta = InstalledExtension(id: id, name: ext.displayName ?? "Extension", dir: id)
                var list = self.installed(); list.append(meta); self.saveInstalled(list)
                self.onChange?()
                completion(.success(meta))
            } catch {
                try? FileManager.default.removeItem(at: dest)
                completion(.failure(error))
            }
        }
    }

    /// Install from a folder OR a .zip the user picked.
    func install(from url: URL, completion: @escaping (Result<InstalledExtension, Error>) -> Void) {
        let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        if isDir { installUnpacked(sourceDir: url, completion: completion); return }
        // a .zip
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cleanup: () -> Void = { try? FileManager.default.removeItem(at: tmp) }
        do { try unzip(url, to: tmp) } catch { cleanup(); completion(.failure(error)); return }
        guard let dir = manifestDir(in: tmp) else {
            cleanup(); completion(.failure(fail("No manifest.json inside that zip."))); return
        }
        installUnpacked(sourceDir: dir) { result in cleanup(); completion(result) }
    }

    /// Install straight from the Chrome Web Store: download the extension's .crx by
    /// its store ID, strip the header, unzip and load it.
    func installFromStore(extensionID id: String, completion: @escaping (Result<InstalledExtension, Error>) -> Void) {
        // Store IDs are exactly 32 chars from [a-p]; reject anything else before it
        // reaches URL construction (the id arrives from a web message handler too).
        guard id.count == 32, id.allSatisfy({ ("a"..."p").contains($0) }) else {
            completion(.failure(fail("Bad extension id."))); return
        }
        // The full os/arch param set is required, otherwise Google answers 204 (no content).
        let s = "https://clients2.google.com/service/update2/crx?response=redirect&os=mac&arch=x86-64&os_arch=x86-64&nacl_arch=x86-64&prod=chromiumcrx&prodchannel=unknown&prodversion=120.0.0.0&acceptformat=crx2,crx3&x=id%3D\(id)%26installsource%3Dondemand%26uc"
        guard let url = URL(string: s) else { completion(.failure(fail("Bad extension id."))); return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, err in
            guard let self else { return }
            // Unzip (a synchronous `ditto` subprocess + waitUntilExit) and the full-tree
            // copyItem must NOT run on the main thread — they froze the UI (beachball) for
            // the whole multi-MB install. Both callers re-dispatch their completion to main,
            // and installUnpacked hops to @MainActor itself, so off-main is safe here.
            DispatchQueue.global(qos: .userInitiated).async {
                guard let data, err == nil, let zip = self.zipBytes(fromCRX: data) else {
                    completion(.failure(self.fail("Couldn't download that extension (\(err?.localizedDescription ?? "no data")).")));return
                }
                let zipURL = FileManager.default.temporaryDirectory.appendingPathComponent(id + ".zip")
                let outDir = FileManager.default.temporaryDirectory.appendingPathComponent(id, isDirectory: true)
                // installUnpacked copies the dir into Application Support, so the temp
                // extraction is always disposable — clean it up on every exit path.
                let cleanup: () -> Void = {
                    try? FileManager.default.removeItem(at: zipURL)
                    try? FileManager.default.removeItem(at: outDir)
                }
                do {
                    try zip.write(to: zipURL)
                    try? FileManager.default.removeItem(at: outDir)
                    try self.unzip(zipURL, to: outDir)
                } catch { cleanup(); completion(.failure(error)); return }
                guard let dir = self.manifestDir(in: outDir) else {
                    cleanup(); completion(.failure(self.fail("That download didn't contain a valid extension."))); return
                }
                self.installUnpacked(sourceDir: dir) { result in cleanup(); completion(result) }
            }
        }.resume()
    }

    func remove(id: String) {
        if let ctx = contextsByID[id] { try? controller.unload(ctx); contextsByID[id] = nil }
        try? FileManager.default.removeItem(at: Self.root.appendingPathComponent(id, isDirectory: true))
        saveInstalled(installed().filter { $0.id != id })
        onChange?()
    }

    private func load(resourceBaseURL dir: URL, id: String) {
        Task { @MainActor in
            do {
                let ext = try await WKWebExtension(resourceBaseURL: dir)
                let ctx = self.configure(ext)
                try self.controller.load(ctx)
                if !ctx.errors.isEmpty { NSLog("LiquidPad ext '%@' load errors: %@", ext.displayName ?? "?", ctx.errors.map { ($0 as NSError).localizedDescription }.joined(separator: " | ")) }
                self.contextsByID[id] = ctx
            } catch { NSLog("LiquidPad: failed to load extension \(id): \(error)") }
        }
    }

    /// Build a context and grant the host access + requested permissions so content
    /// scripts inject and APIs work without a per-page prompt.
    private func configure(_ ext: WKWebExtension) -> WKWebExtensionContext {
        let ctx = WKWebExtensionContext(for: ext)
        ctx.isInspectable = true       // debuggable via Safari ▸ Develop ▸ (this app)
        let forever = Date.distantFuture
        ctx.grantedPermissionMatchPatterns = [
            WKWebExtension.MatchPattern.allURLs(): forever,
            WKWebExtension.MatchPattern.allHostsAndSchemes(): forever,
        ]
        var perms: [WKWebExtension.Permission: Date] = [:]
        for p in ext.requestedPermissions { perms[p] = forever }
        ctx.grantedPermissions = perms
        return ctx
    }

    // MARK: tab plumbing (so content scripts inject into the app's web views)

    func registerTab(_ wv: WKWebView) {
        guard tabsByView[ObjectIdentifier(wv)] == nil else { return }
        let tab = ExtTab(wv, window)
        tabsByView[ObjectIdentifier(wv)] = tab
        window.tabs.append(tab)
        controller.didOpenTab(tab)
    }
    func unregisterTab(_ wv: WKWebView) {
        guard let tab = tabsByView.removeValue(forKey: ObjectIdentifier(wv)) else { return }
        window.tabs.removeAll { $0 === tab }
        if window.active === tab { window.active = window.tabs.first }
        controller.didCloseTab(tab, windowIsClosing: false)
    }
    func setActiveTab(_ wv: WKWebView?) {
        guard let wv, let tab = tabsByView[ObjectIdentifier(wv)] else { return }
        let prev = window.active
        guard prev !== tab else { return }
        window.active = tab
        controller.didActivateTab(tab, previousActiveTab: prev)
    }

    // MARK: action popups (browser-action button)

    /// Extensions with a toolbar action, for the puzzle-button menu.
    func actionsForMenu() -> [(name: String, perform: () -> Void)] {
        contextsByID.map { (id, ctx) in
            let name = ctx.webExtension.displayName ?? "Extension"
            // Capture the id (not a weak ctx) and re-resolve at click time: the menu
            // can outlive a context that got uninstalled/disabled, and a weak ctx
            // could be deallocated before the user clicks.
            return (name, { [weak self] in
                guard let self, let ctx = self.contextsByID[id] else { return }
                ctx.performAction(for: self.window.active)
            })
        }
    }

    func webExtensionController(_ c: WKWebExtensionController, openWindowsFor ctx: WKWebExtensionContext) -> [any WKWebExtensionWindow] { [window] }
    func webExtensionController(_ c: WKWebExtensionController, focusedWindowFor ctx: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { window }

    private var actionPopover: NSPopover?
    private var currentAction: WKWebExtension.Action?

    func webExtensionController(_ c: WKWebExtensionController, presentActionPopup action: WKWebExtension.Action,
                                for ctx: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        // Present `action.popupWebView` in our OWN popover — Apple's `popupPopover`
        // leaves some popups stuck loading (Dashlane "taking longer…"); the raw
        // popupWebView works. BUT for a manually-presented popup we MUST call
        // `action.closePopup()` when it dismisses, else WebKit thinks it's still open
        // and the next click toggles it shut instead of re-opening (the "second click
        // does nothing" bug).
        dismissActionPopover()        // close any popup already up, keeping state in sync
        guard action.presentsPopup, let webView = action.popupWebView else { completionHandler(nil); return }
        // The popup opens its login / OAuth flow with window.open(); without a
        // uiDelegate that call is dropped (Dashlane "Sign in" stayed blank). Route it
        // through our createWebViewWith so it opens a real, loaded window.
        webView.uiDelegate = self

        // A stable anchor: the puzzle button if it's still in a window, otherwise the
        // window's content view (top-right), so a bar rebuild can't orphan the popover.
        let anchorView: NSView
        let anchorRect: NSRect
        if let a = popupAnchor, a.window != nil {
            anchorView = a; anchorRect = a.bounds
        } else if let cv = popupAnchor?.window?.contentView ?? NSApp.keyWindow?.contentView {
            anchorView = cv; anchorRect = NSRect(x: cv.bounds.maxX - 44, y: cv.bounds.maxY - 6, width: 1, height: 1)
        } else { completionHandler(nil); return }

        let size = NSSize(width: 384, height: 600)
        let box = NSView(frame: NSRect(origin: .zero, size: size))
        webView.frame = box.bounds
        webView.autoresizingMask = [.width, .height]
        box.addSubview(webView)
        let vc = NSViewController(); vc.view = box
        let pop = NSPopover()
        pop.contentViewController = vc
        pop.contentSize = size
        pop.behavior = .transient
        pop.delegate = self
        actionPopover = pop
        currentAction = action
        pop.show(relativeTo: anchorRect, of: anchorView, preferredEdge: .maxY)
        completionHandler(nil)
    }

    /// Close the action popover (if any) AND tell WebKit, so the popup's lifecycle
    /// stays in sync and the next click re-opens it.
    func dismissActionPopover() {
        if let pop = actionPopover { pop.performClose(nil) }   // → popoverDidClose
        else { currentAction?.closePopup(); currentAction = nil }
    }
    func popoverDidClose(_ notification: Notification) {
        currentAction?.closePopup()
        currentAction = nil
        actionPopover = nil
    }

    // Auto-grant anything an extension asks for at runtime (we already pre-granted
    // host access on load; this keeps optional-permission prompts non-blocking).
    func webExtensionController(_ c: WKWebExtensionController, promptForPermissions perms: Set<WKWebExtension.Permission>,
                                in tab: (any WKWebExtensionTab)?, for ctx: WKWebExtensionContext,
                                completionHandler: @escaping (Set<WKWebExtension.Permission>, Date?) -> Void) {
        completionHandler(perms, Date.distantFuture)
    }
    func webExtensionController(_ c: WKWebExtensionController, promptForPermissionToAccess urls: Set<URL>,
                                in tab: (any WKWebExtensionTab)?, for ctx: WKWebExtensionContext,
                                completionHandler: @escaping (Set<URL>, Date?) -> Void) {
        completionHandler(urls, Date.distantFuture)
    }
    func webExtensionController(_ c: WKWebExtensionController, promptForPermissionMatchPatterns patterns: Set<WKWebExtension.MatchPattern>,
                                in tab: (any WKWebExtensionTab)?, for ctx: WKWebExtensionContext,
                                completionHandler: @escaping (Set<WKWebExtension.MatchPattern>, Date?) -> Void) {
        completionHandler(patterns, Date.distantFuture)
    }

    // Let extensions open tabs/options pages (login, setup, OAuth) — without these an
    // extension whose popup tries to open a page just does "nothing".
    private var tabWindows: [NSWindow] = []
    private static let signInUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    /// Wrap a (already-configured) web view in a titled window and register it as an
    /// extension tab so the extension can drive it and the session sticks.
    @discardableResult
    private func hostInWindow(_ wv: WKWebView) -> ExtTab {
        wv.customUserAgent = Self.signInUA
        wv.uiDelegate = self
        wv.navigationDelegate = self
        wv.allowsBackForwardNavigationGestures = true
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 700),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        win.title = "Sign in"; win.contentView = wv; win.center()
        // Own the lifecycle explicitly (tabWindows array) instead of letting AppKit auto-
        // release race it, and clean up on BOTH close paths (red button + programmatic
        // .close()) via windowWillClose — otherwise every extension login/options window
        // leaked an NSWindow + a stale ExtTab + a live WKWebView for the app's lifetime.
        win.isReleasedWhenClosed = false; win.delegate = self
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        tabWindows.append(win)
        let tab = ExtTab(wv, window)
        tab.hostWindow = win
        tabsByView[ObjectIdentifier(wv)] = tab
        window.tabs.append(tab); window.active = tab
        controller.didOpenTab(tab)
        return tab
    }

    /// Open a fresh extension tab window for a known URL (tabs.create / options page).
    /// Extension pages use the `webkit-extension://` scheme, which only resolves from
    /// a web-view config tied to the extension's CONTEXT — a plain config fails to
    /// load it (NSURLError -1008 → blank window). So base the config on the context's
    /// own `webViewConfiguration` template when we have it.
    @discardableResult
    private func openTabWindow(_ url: URL?, context ctx: WKWebExtensionContext? = nil) -> ExtTab {
        let cfg = (ctx?.webViewConfiguration?.copy() as? WKWebViewConfiguration) ?? WKWebViewConfiguration()
        if cfg.webExtensionController == nil { cfg.webExtensionController = controller }
        let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 920, height: 700), configuration: cfg)
        let tab = hostInWindow(wv)
        if let url { wv.load(URLRequest(url: url)) }
        return tab
    }
    func webExtensionController(_ c: WKWebExtensionController, openNewTabUsing config: WKWebExtension.TabConfiguration,
                                for ctx: WKWebExtensionContext, completionHandler: @escaping ((any WKWebExtensionTab)?, (any Error)?) -> Void) {
        NSLog("[Ext] tabs.create → new window (url=%@)", config.url?.absoluteString ?? "nil")
        completionHandler(openTabWindow(config.url, context: ctx), nil)
    }
    func webExtensionController(_ c: WKWebExtensionController, openNewWindowUsing config: WKWebExtension.WindowConfiguration,
                                for ctx: WKWebExtensionContext, completionHandler: @escaping ((any WKWebExtensionWindow)?, (any Error)?) -> Void) {
        completionHandler(window, nil)
    }
    func webExtensionController(_ c: WKWebExtensionController, openOptionsPageFor ctx: WKWebExtensionContext,
                                completionHandler: @escaping ((any Error)?) -> Void) {
        if let url = ctx.optionsPageURL { openTabWindow(url, context: ctx) }
        completionHandler(nil)
    }

    // MARK: WKUIDelegate / WKNavigationDelegate for extension-opened login/setup windows
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // window.open() / target=_blank (e.g. Dashlane's "Sign in"). WebKit REQUIRES
        // the new view be built with THIS `configuration` and RETURNED — then it
        // drives the navigation itself, including the common pattern of opening
        // about:blank first and assigning location.href afterwards. Building our own
        // config or just loading in-place left the window blank. The returned view
        // gets its own window + tab registration via hostInWindow.
        NSLog("[Ext] window.open → new sign-in window (url=%@)", navigationAction.request.url?.absoluteString ?? "deferred")
        if configuration.webExtensionController == nil { configuration.webExtensionController = controller }
        let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 920, height: 700), configuration: configuration)
        hostInWindow(wv)
        return wv
    }
    func webViewDidClose(_ webView: WKWebView) {
        tabWindows.first { ($0.contentView as? WKWebView) === webView }?.close()
        // .close() fires windowWillClose below, which does the unregister + array removal.
    }

    /// Covers BOTH the red close button and the programmatic .close() above: prune the
    /// window from tabWindows and route the web view through unregisterTab (which removes
    /// the ExtTab from window.tabs/tabsByView, reassigns the active tab, and fires
    /// didCloseTab) so nothing is leaked when an extension login/options window closes.
    func windowWillClose(_ note: Notification) {
        guard let win = note.object as? NSWindow else { return }
        if let wv = win.contentView as? WKWebView { unregisterTab(wv) }
        tabWindows.removeAll { $0 === win }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let w = tabWindows.first(where: { ($0.contentView as? WKWebView) === webView }),
           let t = webView.title, !t.isEmpty { w.title = t }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        NSLog("LiquidPad ext tab failed to load %@: %@", webView.url?.absoluteString ?? "?", error.localizedDescription)
    }
}

/// A built-in Chrome Web Store browser: navigate to an extension's page, click
/// "Add to LiquidPad", and it downloads + installs that extension's .crx natively.
@available(macOS 15.4, *)
final class ExtStoreWindow: NSObject, WKNavigationDelegate, NSWindowDelegate {
    static var current: ExtStoreWindow?
    private let window: NSWindow
    private var web: WKWebView!
    private let status = NSTextField(labelWithString: "Open an extension's page and click “Add”, or paste a Store URL / ID.")
    private let addBtn = NSButton(title: "  Add", target: nil, action: nil)
    private let field = NSTextField()
    var onInstalled: (() -> Void)?

    // Make the Store believe it's Chrome (it blocks non-Chrome with "Item currently
    // unavailable") by faking navigator.userAgentData on top of the Chrome UA string.
    private static let chromeShim = """
    (function(){try{
    var d={brands:[{brand:'Chromium',version:'120'},{brand:'Google Chrome',version:'120'},{brand:'Not?A_Brand',version:'24'}],mobile:false,platform:'macOS',
    getHighEntropyValues:function(h){return Promise.resolve({architecture:'x86_64',bitness:'64',model:'',platform:'macOS',platformVersion:'15.0.0',uaFullVersion:'120.0.0.0',fullVersionList:[{brand:'Chromium',version:'120.0.0.0'},{brand:'Google Chrome',version:'120.0.0.0'}],wow64:false});},
    toJSON:function(){return{brands:this.brands,mobile:false,platform:'macOS'};}};
    Object.defineProperty(navigator,'userAgentData',{configurable:true,get:function(){return d;}});
    }catch(e){}})();
    """

    static func present(onInstalled: (() -> Void)?) {
        if let c = current { c.onInstalled = onInstalled; c.window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let c = ExtStoreWindow(); c.onInstalled = onInstalled; current = c
        c.window.center(); c.window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 760),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Chrome Web Store — add to LiquidPad"
        super.init()
        window.delegate = self
        window.isReleasedWhenClosed = false

        addBtn.bezelStyle = .rounded
        addBtn.image = NSImage(systemSymbolName: "plus.circle.fill", accessibilityDescription: nil)
        addBtn.imagePosition = .imageLeading
        addBtn.target = self; addBtn.action = #selector(addCurrent)
        status.font = .systemFont(ofSize: 12); status.textColor = .secondaryLabelColor; status.lineBreakMode = .byTruncatingTail

        field.placeholderString = "…or paste a Chrome Web Store URL / extension ID"
        field.font = .systemFont(ofSize: 12)
        field.target = self; field.action = #selector(installFromField)
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 320).isActive = true

        let cfg = WKWebViewConfiguration()
        cfg.userContentController.addUserScript(WKUserScript(source: Self.chromeShim, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        web = WKWebView(frame: .zero, configuration: cfg)
        web.navigationDelegate = self
        web.translatesAutoresizingMaskIntoConstraints = false
        web.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

        let bar = NSStackView(views: [addBtn, field, status])
        bar.orientation = .horizontal; bar.spacing = 12; bar.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        bar.translatesAutoresizingMaskIntoConstraints = false

        let content = NSView()
        content.addSubview(bar); content.addSubview(web)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: content.topAnchor),
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            web.topAnchor.constraint(equalTo: bar.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            web.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        window.contentView = content
        web.load(URLRequest(url: URL(string: "https://chromewebstore.google.com/")!))
    }

    /// The 32-char [a-p] store id from a /detail/ URL.
    private func extensionID(from url: URL?) -> String? {
        guard let url, url.absoluteString.contains("/detail/") else { return nil }
        return url.pathComponents.last { $0.count == 32 && $0.allSatisfy { ("a"..."p").contains($0) } }
    }
    /// Pull an id out of a pasted URL or a bare id.
    private func extractID(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.count == 32, s.allSatisfy({ ("a"..."p").contains($0) }) { return s }
        if let url = URL(string: s) { return extensionID(from: url) }
        if let m = s.range(of: "[a-p]{32}", options: .regularExpression) { return String(s[m]) }
        return nil
    }

    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        if extensionID(from: w.url) != nil {
            status.stringValue = "Ready — click “Add” to install this extension (works even if the page says “unavailable”)."
        } else {
            status.stringValue = "Open an extension's page and click “Add”, or paste a Store URL / ID."
        }
    }

    @objc private func addCurrent() {
        if let id = extensionID(from: web.url) { installID(id) }
        else { status.stringValue = "Open an extension's page first, or paste its URL / ID on the right." }
    }
    @objc private func installFromField() {
        guard let id = extractID(field.stringValue) else {
            status.stringValue = "That doesn't look like a Store URL or a 32-character extension ID."; return
        }
        installID(id)
    }
    private func installID(_ id: String) {
        addBtn.isEnabled = false; status.stringValue = "Downloading & installing…"
        ExtensionManager.shared.installFromStore(extensionID: id) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let m): self.status.stringValue = "Added “\(m.name)” ✓  — it's live now."; self.field.stringValue = ""; self.onInstalled?()
                case .failure(let e): self.status.stringValue = "Couldn't add it: \(e.localizedDescription)"
                }
                self.addBtn.isEnabled = true
            }
        }
    }

    func windowWillClose(_ notification: Notification) { ExtStoreWindow.current = nil }
}

import AppKit
import ServiceManagement
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var controller: SlideOverController!
    /// Extra, fully-independent LiquidPad windows opened with ⌘N (app mode). Each has its
    /// own web views; the primary `controller` owns the status item, hotkey and persistence.
    private var secondaryControllers: [SlideOverController] = []
    private weak var backMenuItem: NSMenuItem?
    private weak var forwardMenuItem: NSMenuItem?

    /// The window the user is looking at (frontmost LiquidPad window), so menu commands and
    /// shortcuts act on it; falls back to the primary.
    private var activeController: SlideOverController {
        ([controller] + secondaryControllers).first { $0.ownsKeyWindow } ?? controller
    }

    /// ⌘N — open a new independent LiquidPad window (Chrome/Arc style), cascaded.
    @objc private func newWindow() {
        let c = SlideOverController(secondary: true)
        c.onClose = { [weak self, weak c] in self?.secondaryControllers.removeAll { $0 === c } }
        secondaryControllers.append(c)
        c.show()
        let off = CGFloat(secondaryControllers.count) * 28
        var f = c.window.frame
        f.origin = NSPoint(x: f.origin.x + off, y: f.origin.y - off)
        c.window.setFrame(f, display: false)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Multi-view (Settings): keep a persistent desktop window open ALONGSIDE the slide-over.
    /// The desktop companion is a secondary (always window-mode) controller; the summon
    /// shortcut only toggles the slide-over primary, so the desktop window is never touched.
    private func openMultiViewCompanionIfNeeded() {
        guard UserDefaults.standard.bool(forKey: "liquidpad.multiview") else { return }
        let c = SlideOverController(secondary: true)
        c.onClose = { [weak self, weak c] in self?.secondaryControllers.removeAll { $0 === c } }
        secondaryControllers.append(c)
        c.show()
    }

    /// ⌘W — close the focused secondary window (or just hide the primary slide-over).
    @objc private func closeWindow() {
        if let c = secondaryControllers.first(where: { $0.ownsKeyWindow }) {
            c.window.performClose(nil)
        } else {
            controller.hide()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A generous shared HTTP cache so repeated fetches (favicons, album art,
        // account/cloud calls) come from disk instead of the network. WKWebView pages
        // are cached separately by their persistent data store.
        URLCache.shared = URLCache(memoryCapacity: 64 * 1024 * 1024,
                                   diskCapacity: 512 * 1024 * 1024)
        installMainMenu()        // gives Cmd+C/V/X/A/Z a place to route (fixes copy-paste)
        controller = SlideOverController()
        controller.onSettingsChanged = { [weak self] in self?.applyShortcuts() }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            // Custom LiquidPad menu-bar glyph (template → auto-tints to light/dark menu bar).
            // Falls back to an SF Symbol when run as a bare binary (no bundle resources).
            if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"),
               let glyph = NSImage(contentsOf: url) {
                glyph.isTemplate = true
                glyph.size = NSSize(width: 18, height: 18)
                button.image = glyph
            } else {
                let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
                button.image = NSImage(systemSymbolName: "sidebar.trailing",
                                       accessibilityDescription: "LiquidPad")?
                    .withSymbolConfiguration(cfg)
            }
            button.target = self
            button.action = #selector(statusClick)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            let sc = ShortcutStore.get("toggle", default: .toggleDefault)
            button.toolTip = "LiquidPad — \(sc.display) to toggle, right-click for menu"
        }

        applyShortcuts()

        // Start Sparkle: it checks on a schedule and installs signed updates
        // silently in the background (per the Info.plist SUFeedURL / SUPublicEDKey).
_ = Updater.shared

        // Become the notification-center delegate BEFORE requesting authorization,
        // so notifications actually appear even while LiquidPad is the active app
        // (without willPresent, macOS suppresses foreground notifications — which is
        // exactly when web-app notifications like WhatsApp fire). UNUserNotificationCenter
        // traps when run as a bare binary, so only touch it from a real .app bundle.
        if Bundle.main.bundleURL.pathExtension == "app" {
            UNUserNotificationCenter.current().delegate = self
        }
        // Ask for / verify notification permission so web-app notifications can show
        // as real macOS alerts. Never asked → system prompt; previously turned off →
        // a one-time alert that opens System Settings (see NotificationBridge).
        NotificationBridge.ensureAuthorized()

        // Compile the native ad/tracker block list so it's ready for new web views.
        if Adblock.enabled { Adblock.compile() }

        let envHooks = ["LIQUIDPAD_SHOW", "LIQUIDPAD_ADDAPP", "LIQUIDPAD_NATIVE", "LIQUIDPAD_SETTINGS"]
        let hasEnvHook = envHooks.contains { ProcessInfo.processInfo.environment[$0] != nil }

        // First launch → slide in and run the quick onboarding.
        if !UserDefaults.standard.bool(forKey: "liquidpad.onboarded") {
            NSApp.activate(ignoringOtherApps: true)
            controller.show()
            controller.presentOnboardingIfNeeded()
        } else if !hasEnvHook {
            // Normal launch: open the panel so LiquidPad is ready to use right away.
            NSApp.activate(ignoringOtherApps: true)
            controller.show()
        }

        if ProcessInfo.processInfo.environment["LIQUIDPAD_SHOW"] != nil {
            controller.autoHideOnResignKey = false
            NSApp.activate(ignoringOtherApps: true)
            controller.show()
        }
        if ProcessInfo.processInfo.environment["LIQUIDPAD_ADDAPP"] != nil {
            controller.autoHideOnResignKey = false
            NSApp.activate(ignoringOtherApps: true)
            controller.show()
            controller.presentAddApp()
        }
        if let k = ProcessInfo.processInfo.environment["LIQUIDPAD_NATIVE"] {
            controller.autoHideOnResignKey = false
            NSApp.activate(ignoringOtherApps: true)
            controller.show()
            controller.addApp(WebApp(name: NativeKind(rawValue: k)?.title ?? k, url: "", kind: k))
        }
        if ProcessInfo.processInfo.environment["LIQUIDPAD_SETTINGS"] != nil {
            controller.autoHideOnResignKey = false
            NSApp.activate(ignoringOtherApps: true)
            controller.show()
            controller.presentSettings()
        }

        // Multi-view: also bring up the persistent desktop window next to the slide-over.
        openMultiViewCompanionIfNeeded()
    }

    /// (Re)bind the single global toggle hot key from stored preferences.
    func applyShortcuts() {
        // In desktop (window) mode the panel doesn't slide, so the global summon shortcut has
        // no purpose — unbind it; in slide mode (re)bind it to toggle the slide-over.
        if controller.windowMode {
            HotKeyManager.shared.unbind("toggle")
        } else {
            let toggle = ShortcutStore.get("toggle", default: .toggleDefault)
            HotKeyManager.shared.bind("toggle", to: toggle) { [weak self] in self?.controller.toggle() }
        }
        applyNavShortcuts()
    }

    /// Apply the configurable Back / Forward shortcuts to their menu items (local
    /// key-equivalents, so they only fire while LiquidPad is the active app).
    func applyNavShortcuts() {
        let back = ShortcutStore.get("back", default: .backDefault)
        backMenuItem?.keyEquivalent = back.menuKeyEquivalent
        backMenuItem?.keyEquivalentModifierMask = back.menuModifierMask
        let fwd = ShortcutStore.get("forward", default: .forwardDefault)
        forwardMenuItem?.keyEquivalent = fwd.menuKeyEquivalent
        forwardMenuItem?.keyEquivalentModifierMask = fwd.menuModifierMask
    }

    func applicationWillTerminate(_ notification: Notification) {
        CloudSync.shared.flush()   // best-effort push of the latest setup on quit
    }

    @objc private func toggle() { controller.toggle() }

    /// A minimal main menu so standard editing key equivalents work app-wide.
    private func installMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appItem.submenu = appMenu
        appMenu.addItem(withTitle: "Hide LiquidPad", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        // Settings reachable from the keyboard even on small laptops where the
        // gear button can sit off-screen: ⌘, (the macOS convention) and ⌘.
        let settings = appMenu.addItem(withTitle: "Settings…", action: #selector(menuSettings), keyEquivalent: ",")
        settings.target = self
        let settingsDot = appMenu.addItem(withTitle: "Settings", action: #selector(menuSettings), keyEquivalent: ".")
        settingsDot.keyEquivalentModifierMask = [.command]
        settingsDot.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit LiquidPad", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // File: open / close independent LiquidPad windows (app mode), Chrome/Arc style.
        let fileItem = NSMenuItem()
        mainMenu.addItem(fileItem)
        let fileMenu = NSMenu(title: "File")
        fileItem.submenu = fileMenu
        let newWin = fileMenu.addItem(withTitle: "New Window", action: #selector(newWindow), keyEquivalent: "n")
        newWin.target = self
        let closeWin = fileMenu.addItem(withTitle: "Close Window", action: #selector(closeWindow), keyEquivalent: "w")
        closeWin.target = self

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editItem.submenu = editMenu
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: Selector(("cut:")), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: Selector(("copy:")), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: Selector(("paste:")), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: Selector(("selectAll:")), keyEquivalent: "a")

        // A "View" menu carries the ⌘K Command Palette shortcut. A main-menu key
        // equivalent fires reliably even when a WKWebView (separate process) has
        // focus — unlike a local event monitor.
        let viewItem = NSMenuItem()
        mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        viewItem.submenu = viewMenu
        let palette = viewMenu.addItem(withTitle: "Command Palette", action: #selector(menuCommandPalette), keyEquivalent: "k")
        palette.keyEquivalentModifierMask = [.command]
        palette.target = self

        let fs = viewMenu.addItem(withTitle: "Enter Full Screen", action: #selector(menuNativeFullScreen), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.control, .command]
        fs.target = self

        let reload = viewMenu.addItem(withTitle: "Reload Page", action: #selector(menuReload), keyEquivalent: "r")
        reload.keyEquivalentModifierMask = [.command]
        reload.target = self

        let copyURL = viewMenu.addItem(withTitle: "Copy Current URL", action: #selector(menuCopyURL), keyEquivalent: "l")
        copyURL.keyEquivalentModifierMask = [.command]
        copyURL.target = self

        let addApp = viewMenu.addItem(withTitle: "Add App…", action: #selector(menuAddAppShortcut), keyEquivalent: "t")
        addApp.keyEquivalentModifierMask = [.command]
        addApp.target = self

        // Back / Forward use a CONFIGURABLE shortcut (default ⌥← / ⌥→), set on these
        // menu items in applyNavShortcuts() so it's local to the panel.
        let back = viewMenu.addItem(withTitle: "Back", action: #selector(menuBack), keyEquivalent: "")
        back.target = self
        backMenuItem = back
        let fwd = viewMenu.addItem(withTitle: "Forward", action: #selector(menuForward), keyEquivalent: "")
        fwd.target = self
        forwardMenuItem = fwd

        // ⌘1…⌘9 switch top-level workspaces (Rambox-style). Static items; the
        // controller ignores indices past the current workspace count.
        let wsItem = NSMenuItem()
        mainMenu.addItem(wsItem)
        let wsMenu = NSMenu(title: "Workspace")
        wsItem.submenu = wsMenu
        for n in 1...9 {
            let it = wsMenu.addItem(withTitle: "Workspace \(n)", action: #selector(menuSwitchWorkspace(_:)), keyEquivalent: "\(n)")
            it.keyEquivalentModifierMask = [.command]
            it.target = self
            it.tag = n
        }

        // Window: standard window management + an auto-maintained list of every open
        // LiquidPad window (so ⌘` cycles them and they show in the menu) for app mode.
        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: "Window")
        windowItem.submenu = windowMenu
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    // These act on the window the user is looking at (the focused one in multi-window mode).
    @objc private func menuCommandPalette() { activeController.presentCommandPaletteFromMenu() }
    @objc private func menuSwitchWorkspace(_ sender: NSMenuItem) { activeController.switchWorkspace(to: sender.tag - 1) }
    @objc private func menuFullScreen() { activeController.toggleNativeFullScreen() }
    @objc private func menuResetSize() { activeController.resetWindowSize() }
    @objc private func menuNativeFullScreen() { activeController.toggleNativeFullScreen() }
    @objc private func menuReload() { activeController.reloadCurrent() }
    @objc private func menuCopyURL() { activeController.copyCurrentURL() }
    @objc private func menuAddAppShortcut() { activeController.presentAddAppFromMenu() }
    @objc private func menuBack() { activeController.goBackCurrent() }
    @objc private func menuForward() { activeController.goForwardCurrent() }

    // MARK: - Menu-bar control menu

    @objc private func statusClick() {
        let event = NSApp.currentEvent
        let isRight = event?.type == .rightMouseUp || (event?.modifierFlags.contains(.control) ?? false)
        if isRight { showStatusMenu() } else { controller.toggle() }
    }

    private func showStatusMenu() {
        let menu = NSMenu()

        let header = NSMenuItem(title: "LiquidPad", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(item("Open or close panel", #selector(toggle), symbol: "sidebar.trailing"))
        menu.addItem(item("Full screen  (⌃⌘F)", #selector(menuFullScreen), symbol: "arrow.up.left.and.arrow.down.right"))
        menu.addItem(item("Reset window size", #selector(menuResetSize), symbol: "arrow.counterclockwise"))
        menu.addItem(item("Add app or tool…", #selector(menuAddApp), symbol: "plus"))

        let apps = controller.webAppsSnapshot()
        if !apps.isEmpty {
            menu.addItem(.separator())
            let muteHeader = NSMenuItem(title: "Mute", action: nil, keyEquivalent: "")
            muteHeader.isEnabled = false
            menu.addItem(muteHeader)
            for app in apps {
                let it = NSMenuItem(title: app.name, action: #selector(menuToggleMute(_:)), keyEquivalent: "")
                it.target = self
                it.state = controller.isMuted(app.id) ? .on : .off
                it.representedObject = app.id.uuidString
                let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
                it.image = NSImage(systemSymbolName: controller.isMuted(app.id) ? "speaker.slash" : "speaker.wave.2",
                                   accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
                menu.addItem(it)
            }
        }

        menu.addItem(.separator())
        let autoClose = item("Auto-close when it loses focus", #selector(menuToggleAutoClose), symbol: "pin.slash")
        autoClose.state = controller.autoCloseEnabled ? .on : .off
        menu.addItem(autoClose)
        menu.addItem(item("Settings…", #selector(menuSettings), symbol: "gearshape"))
        menu.addItem(item("Check for Updates…", #selector(menuCheckUpdates), symbol: "arrow.down.circle"))
        let launch = item("Launch at login", #selector(menuToggleLaunch), symbol: "power")
        launch.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(launch)
        menu.addItem(item("Support LiquidPad ♥", #selector(menuDonate), symbol: "heart"))
        menu.addItem(.separator())
        menu.addItem(item("Quit LiquidPad", #selector(NSApplication.terminate(_:)), symbol: "power"))

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil          // reset so left-click toggles next time
    }

    private func item(_ title: String, _ action: Selector, symbol: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: "")
        it.target = (action == #selector(NSApplication.terminate(_:))) ? nil : self
        let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        it.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
        return it
    }

    @objc private func menuToggleMute(_ sender: NSMenuItem) {
        guard let s = sender.representedObject as? String, let id = UUID(uuidString: s) else { return }
        controller.setMuted(!controller.isMuted(id), for: id)
    }

    @objc private func menuCheckUpdates() { Updater.shared.checkForUpdates() }
    @objc private func menuAddApp() { controller.presentAddAppFromMenu() }
    @objc private func menuSettings() { controller.presentSettingsFromMenu() }
    @objc private func menuToggleAutoClose() { controller.toggleAutoClose() }
    @objc private func menuDonate() {
        if let url = URL(string: "https://paypal.me/agentikos") { NSWorkspace.shared.open(url) }
    }
    @objc private func menuToggleLaunch() {
        let s = SMAppService.mainApp
        do { if s.status == .enabled { try s.unregister() } else { try s.register() } } catch { NSSound.beep() }
    }
}

// MARK: - Notifications

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// Present web-app notifications even while LiquidPad is frontmost. Without this,
    /// macOS silently drops foreground notifications — which is most of them here.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound, .badge])
    }

    /// Tapping a notification lands on the app that sent it (right workspace + app);
    /// falls back to just opening the panel if the app id isn't present/known.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let raw = response.notification.request.content.userInfo["appID"] as? String,
           let id = UUID(uuidString: raw) {
            controller?.focusApp(id)
        } else {
            controller?.show()
        }
        completionHandler()
    }
}

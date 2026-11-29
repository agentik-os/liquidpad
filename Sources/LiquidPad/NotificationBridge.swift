import AppKit
import UserNotifications

/// Bridges the in-page web Notification API to real macOS banners.
///
/// WKWebView denies web notifications by default (and has no Push API), so apps
/// either error out ("Unable to enable push notifications") or stay silent. We
/// inject a shim that reports permission as granted and forwards every
/// `new Notification(...)` to native code, which posts a UNUserNotification.
enum NotificationBridge {
    static let channel = "lpnotify"

    /// UNUserNotificationCenter only works from a real .app bundle (it traps when
    /// run as a bare binary, e.g. dev smoke tests).
    private static var available: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    /// Ask the OS for permission once at launch (alert + sound + badge).
    static func requestAuthorization() {
        guard available else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// We only nag about a *denied* status once per launch (the system won't re-show
    /// its own prompt once denied, so we have to send the user to System Settings).
    private static var didNagDenied = false

    /// Proactively make sure notifications are usable. Call at launch AND whenever the
    /// panel opens. If the user has never been asked, show the system prompt. If they
    /// previously turned notifications OFF, surface a one-time alert that takes them
    /// straight to System Settings — otherwise WhatsApp/Slack/Gmail alerts silently
    /// never arrive. `force` (the Settings link) always opens Settings when not granted.
    static func ensureAuthorized(force: Bool = false) {
        guard available else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            DispatchQueue.main.async {
                switch settings.authorizationStatus {
                case .notDetermined:
                    center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
                case .denied:
                    if force { openSystemSettings() }
                    else if !didNagDenied { didNagDenied = true; promptOpenSettings() }
                case .authorized, .provisional, .ephemeral:
                    if force { openSystemSettings() }   // let them review/adjust
                @unknown default:
                    break
                }
            }
        }
    }

    /// Backwards-compatible name used by the Settings link.
    static func enableOrOpenSettings() { ensureAuthorized(force: true) }

    private static func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            NSWorkspace.shared.open(url)
        }
    }

    private static func promptOpenSettings() {
        let alert = NSAlert()
        alert.messageText = "Turn on notifications for LiquidPad"
        alert.informativeText = "Notifications are off, so alerts from your apps — WhatsApp, Slack, Gmail and the rest — won't come through. Open System Settings to turn them on for LiquidPad."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Later")
        if let icon = NSApp.applicationIconImage { alert.icon = icon }
        if alert.runModal() == .alertFirstButtonReturn { openSystemSettings() }
    }

    /// Show a native banner for a forwarded web notification.
    ///
    /// macOS won't let a Developer-ID app swap the corner icon to the sending app
    /// (that needs the restricted Communication-Notification entitlement, which
    /// stops the app from launching). An earlier attempt at that path actually made
    /// things WORSE: `content.updating(from: intent)` overwrote the title with the
    /// app name (losing the real sender) and dropped our image attachment. So we
    /// keep it simple and reliable:
    ///   • title    = the real sender (WhatsApp/Telegram put the person here)
    ///   • body     = the message
    ///   • thumbnail (right side) = the sending app's icon — which already says which
    ///     app it is, so we deliberately DON'T add an app-name subtitle (it just
    ///     duplicated the icon and pushed the sender + message apart).
    static func present(title: String, body: String, appName: String? = nil, icon: NSImage? = nil, appID: UUID? = nil) {
        guard available else { return }
        let content = UNMutableNotificationContent()
        // Keep the sender as the headline. Only fall back to the app name when the
        // web notification had no title at all.
        content.title = title.isEmpty ? (appName ?? "Notification") : title
        if !body.isEmpty { content.body = body }
        // No app-name subtitle: the right-hand thumbnail icon already identifies the
        // app, so the banner stays tight — just sender + message. (appName is still
        // used as the title fallback above when the web notification had no title.)
        // We play our OWN custom sound (NotificationSounds, e.g. the marimbas) at the call
        // site, so the banner itself must stay silent — otherwise macOS adds its default ding
        // on top of our sound and you hear two notifications at once.
        content.sound = nil
        // Carry the posting app's id so tapping the banner lands on the right app.
        if let appID { content.userInfo = ["appID": appID.uuidString] }
        // The posting app's icon as the banner's right-hand thumbnail.
        if let icon, let attachment = attachment(for: icon) { content.attachments = [attachment] }
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }

    /// Write the app icon to a temp PNG and wrap it as a notification attachment.
    private static func attachment(for icon: NSImage) -> UNNotificationAttachment? {
        // Render the app icon into a clean 256×256 PNG so it reads as a crisp
        // notification thumbnail regardless of the source size.
        let side = 256
        let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        guard let out else { return nil }
        out.size = NSSize(width: side, height: side)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
        icon.draw(in: NSRect(x: 0, y: 0, width: side, height: side),
                  from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        guard let png = out.representation(using: .png, properties: [:]) else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lpnotif", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(UUID().uuidString + ".png")
        guard (try? png.write(to: url)) != nil else { return nil }
        return try? UNNotificationAttachment(identifier: "icon", url: url, options: nil)
    }

    /// Injected at documentStart: make `Notification.permission` granted, resolve
    /// `requestPermission()` as granted, and route BOTH `new Notification(...)` AND
    /// `ServiceWorkerRegistration.showNotification(...)` (the path WhatsApp / push
    /// apps use) to native macOS alerts.
    static let shim = """
    (function(){
      if (window.__lpNotif) return; window.__lpNotif = 1;
      try {
        var post = function(t,o){ try{ window.webkit.messageHandlers.\(channel).postMessage(
          {title: String(t||''), body: (o && (o.body||o.message)) ? String(o.body||o.message) : '',
           tag: (o && o.tag) ? String(o.tag) : ''}); }catch(e){} };
        function LPNotification(title, options){ post(title, options);
          this.title = title; this.body = (options&&options.body)||'';
          this.onclick=null; this.onclose=null; this.onerror=null; this.onshow=null; }
        LPNotification.permission = 'granted';
        LPNotification.requestPermission = function(cb){
          if (cb) { try { cb('granted'); } catch(e){} }
          return Promise.resolve('granted');
        };
        LPNotification.prototype.close = function(){};
        try { Object.defineProperty(window, 'Notification', { value: LPNotification, writable:true, configurable:true }); }
        catch(e){ window.Notification = LPNotification; }

        // Service-worker / push notifications: forward showNotification() too, and
        // pretend permission is granted so apps don't bail before calling it.
        try {
          if (window.ServiceWorkerRegistration && ServiceWorkerRegistration.prototype) {
            var proto = ServiceWorkerRegistration.prototype;
            var orig = proto.showNotification;
            proto.showNotification = function(title, options){
              post(title, options);
              try { return orig ? orig.apply(this, arguments) : Promise.resolve(); }
              catch(e){ return Promise.resolve(); }
            };
          }
        } catch(e){}
        try {
          if (navigator.permissions && navigator.permissions.query) {
            var pq = navigator.permissions.query.bind(navigator.permissions);
            navigator.permissions.query = function(d){
              if (d && d.name === 'notifications') return Promise.resolve({ state:'granted', onchange:null });
              return pq(d);
            };
          }
        } catch(e){}
      } catch(e){}
    })();
    """
}

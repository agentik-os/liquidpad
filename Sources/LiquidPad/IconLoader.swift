import AppKit

/// Loads & caches app icons. Returns a monogram immediately, then upgrades to a
/// real brand icon by trying several sources in order (best brand match first).
final class IconLoader {
    static let shared = IconLoader()

    private var memory: [String: NSImage] = [:]
    private let dir: URL
    /// Per-app, user-chosen icons. Persistent (Application Support, not Caches) and
    /// keyed by the app's UUID so two apps on the same host can differ.
    private let customDir: URL

    private init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        dir = base.appendingPathComponent("LiquidPad/Icons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        customDir = support.appendingPathComponent("LiquidPad/CustomIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: customDir, withIntermediateDirectories: true)
    }

    private func customFile(_ id: UUID) -> URL { customDir.appendingPathComponent(id.uuidString + ".png") }

    /// True if the user set a custom icon for this app.
    func hasCustomIcon(_ id: UUID) -> Bool { FileManager.default.fileExists(atPath: customFile(id).path) }

    /// Synchronous: the user-chosen icon for this app, if any (memory- then disk-cached).
    /// Lets native tools (terminal, SSH…) — which never go through the async brand-icon
    /// pipeline — honour a custom icon too: `customIcon(id) ?? nativeKind.icon`.
    func customIcon(_ id: UUID) -> NSImage? {
        let key = "custom:\(id.uuidString)"
        if let img = memory[key] { return img }
        guard let data = try? Data(contentsOf: customFile(id)), let img = NSImage(data: data) else { return nil }
        memory[key] = img
        return img
    }

    /// Store a user-chosen icon for an app. Returns false if encoding failed.
    @discardableResult
    func setCustomIcon(_ image: NSImage, for id: UUID) -> Bool {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return false }
        do {
            try png.write(to: customFile(id))
            memory["custom:\(id.uuidString)"] = NSImage(data: png) ?? image
            return true
        } catch { return false }
    }

    /// Drop a custom icon and the cached default for `host`, so the next lookup
    /// re-fetches the brand icon from the network.
    func clearCustomIcon(for id: UUID, host: String) {
        try? FileManager.default.removeItem(at: customFile(id))
        memory["custom:\(id.uuidString)"] = nil
        memory[host] = nil
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(host.replacingOccurrences(of: "/", with: "_") + ".png"))
    }

    /// Auto-refresh brand icons so they stay current: at most once a day, drop the
    /// cached default icon for each web app so the next lookup re-fetches it.
    /// Skips apps with a user-chosen icon and WhatsApp (its pinned icon is fine).
    func autoRefresh(_ apps: [WebApp], force: Bool = false) {
        let key = "liquidpad.icons.lastRefresh"
        let last = UserDefaults.standard.double(forKey: key)
        let now = Date().timeIntervalSince1970
        guard force || now - last > 24 * 3600 else { return }
        UserDefaults.standard.set(now, forKey: key)
        for app in apps where app.nativeKind == nil && !app.isBoard {
            if hasCustomIcon(app.id) { continue }
            if app.host.contains("whatsapp") { continue }      // keep WhatsApp as-is
            memory[app.host] = nil
            let f = dir.appendingPathComponent(app.host.replacingOccurrences(of: "/", with: "_") + ".png")
            try? FileManager.default.removeItem(at: f)
        }
    }

    /// `update` may fire twice: once with a monogram, once with the fetched icon.
    func icon(for app: WebApp, update: @escaping (NSImage) -> Void) {
        // A user-chosen icon always wins.
        let customKey = "custom:\(app.id.uuidString)"
        if let img = memory[customKey] { update(img); return }
        if let data = try? Data(contentsOf: customFile(app.id)), let img = NSImage(data: data) {
            memory[customKey] = img
            update(img)
            return
        }

        let key = app.host

        if let img = memory[key] { update(img); return }

        let file = dir.appendingPathComponent(key.replacingOccurrences(of: "/", with: "_") + ".png")
        if let data = try? Data(contentsOf: file), let img = NSImage(data: data) {
            memory[key] = img
            update(img)
            return
        }

        update(Self.monogram(for: app))
        tryCandidates(candidates(for: app), index: 0, key: key, file: file, update: update)
    }

    private func candidates(for app: WebApp) -> [String] {
        guard let host = app.requestURL?.host else { return [] }
        let apex = Self.apexDomain(host)
        var list: [String] = []
        if let explicit = app.icon { list.append(explicit) }
        // DuckDuckGo handles subdomains well (mail.google.com → Gmail icon).
        list.append("https://icons.duckduckgo.com/ip3/\(host).ico")
        list.append("https://icons.duckduckgo.com/ip3/\(apex).ico")
        // Clearbit serves real, high-res brand logos.
        list.append("https://logo.clearbit.com/\(apex)?size=128")
        // Google favicon as a last resort.
        list.append("https://www.google.com/s2/favicons?domain=\(host)&sz=128")
        return list
    }

    private func tryCandidates(_ urls: [String], index: Int, key: String,
                               file: URL, update: @escaping (NSImage) -> Void) {
        guard index < urls.count, let url = URL(string: urls[index]) else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, resp, _ in
            guard let self else { return }
            // Reject 404/redirect placeholder icons (e.g. DuckDuckGo's fallback for
            // an unknown host) so we fall through to a source that has the real one.
            let ok = (resp as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? true
            if ok, let data, let img = NSImage(data: data), img.size.width >= 16 {
                try? data.write(to: file)
                DispatchQueue.main.async {
                    self.memory[key] = img
                    // Bound the in-memory icon cache (disk cache still backs everything);
                    // never drop user 'custom:' icons.
                    if self.memory.count > 250 {
                        let droppable = self.memory.keys.filter { !$0.hasPrefix("custom:") }
                        for k in droppable.prefix(self.memory.count - 200) { self.memory[k] = nil }
                    }
                    update(img)
                }
            } else {
                self.tryCandidates(urls, index: index + 1, key: key, file: file, update: update)
            }
        }.resume()
    }

    private static func apexDomain(_ host: String) -> String {
        let parts = host.split(separator: ".")
        guard parts.count > 2 else { return host }
        return parts.suffix(2).joined(separator: ".")
    }

    // MARK: - Monogram fallback

    static func monogram(for app: WebApp) -> NSImage {
        let size = NSSize(width: 128, height: 128)
        let letter = String(app.name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()
        let color = brandColor(for: app.host)

        let image = NSImage(size: size)
        image.lockFocus()
        let rect = NSRect(origin: .zero, size: size)
        let path = NSBezierPath(roundedRect: rect, xRadius: 30, yRadius: 30)
        color.setFill()
        path.fill()

        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 64, weight: .semibold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: para,
        ]
        let textSize = (letter as NSString).size(withAttributes: attrs)
        let textRect = NSRect(x: 0, y: (size.height - textSize.height) / 2,
                              width: size.width, height: textSize.height)
        (letter as NSString).draw(in: textRect, withAttributes: attrs)
        image.unlockFocus()
        return image
    }

    /// A composite board icon: up to four member icons in a 2x2 grid, with a
    /// "+N" tile when there are more. `count` is the true number of members.
    static func boardIcon(members: [NSImage], count: Int) -> NSImage {
        let size = NSSize(width: 128, height: 128)
        let image = NSImage(size: size)
        image.lockFocus()
        let full = NSRect(origin: .zero, size: size)
        NSBezierPath(roundedRect: full, xRadius: 30, yRadius: 30).addClip()
        NSColor(calibratedWhite: 0.28, alpha: 1).setFill()
        full.fill()

        let pad: CGFloat = 14, gap: CGFloat = 8
        let c = (size.width - pad * 2 - gap) / 2
        let cells = [
            NSRect(x: pad, y: size.height - pad - c, width: c, height: c),
            NSRect(x: pad + c + gap, y: size.height - pad - c, width: c, height: c),
            NSRect(x: pad, y: pad, width: c, height: c),
            NSRect(x: pad + c + gap, y: pad, width: c, height: c),
        ]
        let overflow = count - 4
        for i in 0..<4 {
            let cell = cells[i]
            if i == 3, overflow > 0 {
                let para = NSMutableParagraphStyle(); para.alignment = .center
                let text = "+\(overflow + 1)" as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 26, weight: .semibold),
                    .foregroundColor: NSColor.white, .paragraphStyle: para,
                ]
                let ts = text.size(withAttributes: attrs)
                text.draw(in: NSRect(x: cell.minX, y: cell.midY - ts.height / 2, width: cell.width, height: ts.height),
                          withAttributes: attrs)
            } else if i < min(members.count, 4) {
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect: cell, xRadius: 8, yRadius: 8).addClip()
                members[i].draw(in: cell, from: .zero, operation: .sourceOver, fraction: 1)
                NSGraphicsContext.restoreGraphicsState()
            }
        }
        image.unlockFocus()
        return image
    }

    private static func brandColor(for host: String) -> NSColor {
        var hash: UInt64 = 5381
        for b in host.utf8 { hash = (hash &* 33) ^ UInt64(b) }
        let hue = CGFloat(hash % 360) / 360.0
        return NSColor(calibratedHue: hue, saturation: 0.55, brightness: 0.72, alpha: 1)
    }
}

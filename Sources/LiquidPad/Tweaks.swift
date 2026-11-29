import AppKit

// MARK: - Curated 1-click tweaks ("the extension store you can't have")

/// A ready-made tweak the user can toggle per matching site — a native stand-in
/// for the Chrome extensions WKWebView can't run. Each injects a small style/script.
struct Tweak: Identifiable {
    let id: String
    let name: String
    let detail: String
    /// "*" = every site; otherwise a host substring (e.g. "youtube.com").
    let host: String
    let js: String
}

enum Tweaks {
    /// Helper: a snippet that appends a <style> with the given CSS (idempotent by id).
    private static func css(_ id: String, _ rules: String) -> String {
        let json = (try? JSONSerialization.data(withJSONObject: [rules])).flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
        return """
        (function(){try{if(document.getElementById('\(id)'))return;
          var s=document.createElement('style');s.id='\(id)';s.textContent=(\(json))[0];
          (document.head||document.documentElement).appendChild(s);}catch(e){}})();
        """
    }

    static let all: [Tweak] = [
        // Universal
        Tweak(id: "dark", name: "Force dark mode", detail: "Invert bright sites into a dark theme.", host: "*",
              js: css("lp-tw-dark", "html{filter:invert(1) hue-rotate(180deg)!important;background:#0e0e0e!important}img,video,picture,canvas,svg,[style*=\"background-image\"]{filter:invert(1) hue-rotate(180deg)!important}")),
        Tweak(id: "cookies", name: "Hide cookie banners", detail: "Strip common consent/cookie pop-ups.", host: "*",
              js: css("lp-tw-cookies", "[id*=\"cookie\" i],[class*=\"cookie\" i],[id*=\"consent\" i],[class*=\"consent\" i],#onetrust-banner-sdk,#onetrust-consent-sdk,.ot-sdk-row,.fc-consent-root,.cookie-banner,.cc-window{display:none!important}html,body{overflow:auto!important}")),
        Tweak(id: "zen", name: "Wider, calmer reading", detail: "Cap line length and quiet busy layouts.", host: "*",
              js: css("lp-tw-zen", "article,main,.post,.article-body{max-width:760px!important;margin-left:auto!important;margin-right:auto!important;line-height:1.7!important}")),

        // YouTube
        Tweak(id: "yt-shorts", name: "Hide YouTube Shorts", detail: "Remove Shorts shelves and the sidebar link.", host: "youtube.com",
              js: css("lp-tw-ytshorts", "ytd-reel-shelf-renderer,ytd-rich-shelf-renderer[is-shorts],ytd-guide-entry-renderer:has(a[title=\"Shorts\"]),ytd-mini-guide-entry-renderer[aria-label=\"Shorts\"],a[title=\"Shorts\"]{display:none!important}")),
        Tweak(id: "yt-recs", name: "Hide YouTube recommendations", detail: "Hide the related-videos sidebar & end screen.", host: "youtube.com",
              js: css("lp-tw-ytrecs", "#related,ytd-watch-next-secondary-results-renderer,.ytp-endscreen-content,#secondary{display:none!important}#primary{max-width:none!important}")),

        // X / Twitter
        Tweak(id: "x-following", name: "X: hide “For You”", detail: "Push you toward the Following timeline.", host: "x.com",
              js: css("lp-tw-xfy", "[role=\"tablist\"] [role=\"presentation\"]:first-child{opacity:.4!important}div[aria-label=\"Timeline: Your Home Timeline\"] [data-testid=\"placementTracking\"]{}")),

        // Gmail
        Tweak(id: "gmail-tabs", name: "Gmail: hide category tabs", detail: "Hide Promotions / Social / Updates tabs.", host: "mail.google.com",
              js: css("lp-tw-gmailtabs", ".aKz,.aJl,div[role=\"tablist\"].aKk{display:none!important}")),

        // LinkedIn
        Tweak(id: "li-feed", name: "LinkedIn: hide the feed", detail: "Replace the doomscroll with a calm home.", host: "linkedin.com",
              js: css("lp-tw-lifeed", ".scaffold-finite-scroll,.feed-shared-update-v2,main .feed-following-update{display:none!important}")),

        // Reddit
        Tweak(id: "reddit-promoted", name: "Reddit: hide promoted posts", detail: "Strip sponsored/promoted posts.", host: "reddit.com",
              js: css("lp-tw-redditads", "shreddit-ad-post,[data-promoted=\"true\"],.promotedlink{display:none!important}")),
    ]

    static func forHost(_ host: String) -> [Tweak] { all.filter { $0.host == "*" || host.contains($0.host) } }
}

enum TweaksStore {
    private static let key = "liquidpad.tweaks.enabled.v1"
    static func enabled() -> Set<String> { Set((UserDefaults.standard.array(forKey: key) as? [String]) ?? []) }
    static func isOn(_ id: String) -> Bool { enabled().contains(id) }
    static func set(_ id: String, on: Bool) {
        var e = enabled(); if on { e.insert(id) } else { e.remove(id) }
        UserDefaults.standard.set(Array(e), forKey: key)
        CloudSync.shared.localChanged()
    }
    /// The JS for every enabled tweak that matches `host` (universal + host-specific).
    static func enabledJS(forHost host: String) -> [String] {
        Tweaks.all.filter { ($0.host == "*" || host.contains($0.host)) && isOn($0.id) }.map(\.js)
    }
}

// MARK: - Toggle overlay

/// A glass list of the tweaks available for the current app's host, each a switch.
final class TweaksOverlay: NSView {
    private let appName: String
    private let host: String
    private let onToggle: (String, Bool) -> Void   // id, on
    private let onClose: () -> Void

    init(appName: String, host: String, onToggle: @escaping (String, Bool) -> Void, onClose: @escaping () -> Void) {
        self.appName = appName; self.host = host; self.onToggle = onToggle; self.onClose = onClose
        super.init(frame: .zero)
        wantsLayer = true
        build()
    }
    required init?(coder: NSCoder) { fatalError() }

    private var switches: [Int: String] = [:]   // tag -> tweak id

    private func build() {
        let glass = NSVisualEffectView()
        glass.material = .underWindowBackground; glass.blendingMode = .behindWindow; glass.state = .active
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

        let card = NSView()
        card.wantsLayer = true
        card.layer?.cornerRadius = 20; card.layer?.cornerCurve = .continuous
        card.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.55).cgColor
        card.layer?.borderWidth = 1; card.layer?.borderColor = NSColor.white.withAlphaComponent(0.10).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        let cardGlass = NSVisualEffectView()
        cardGlass.material = .menu; cardGlass.blendingMode = .behindWindow; cardGlass.state = .active
        cardGlass.wantsLayer = true; cardGlass.layer?.cornerRadius = 20; cardGlass.layer?.masksToBounds = true
        cardGlass.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(cardGlass)
        addSubview(card)

        let title = NSTextField(labelWithString: "Tweaks · \(appName)")
        title.font = .systemFont(ofSize: 16, weight: .semibold)
        title.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(title)

        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close") ?? NSImage(),
                             target: self, action: #selector(closeTapped))
        close.isBordered = false; close.contentTintColor = .tertiaryLabelColor
        close.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(close)

        let hint = NSTextField(labelWithString: "1-click tweaks for this site — a native stand-in for browser extensions. Toggling reloads the app.")
        hint.font = .systemFont(ofSize: 11); hint.textColor = .secondaryLabelColor
        hint.lineBreakMode = .byWordWrapping; hint.maximumNumberOfLines = 2
        hint.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(hint)

        let rows = NSStackView()
        rows.orientation = .vertical; rows.alignment = .leading; rows.spacing = 10
        rows.translatesAutoresizingMaskIntoConstraints = false

        for (i, tw) in Tweaks.forHost(host).enumerated() {
            let name = NSTextField(labelWithString: tw.name)
            name.font = .systemFont(ofSize: 13, weight: .semibold)
            let detail = NSTextField(labelWithString: tw.detail + (tw.host == "*" ? "  · every site" : ""))
            detail.font = .systemFont(ofSize: 11); detail.textColor = .secondaryLabelColor
            let text = NSStackView(views: [name, detail]); text.orientation = .vertical; text.alignment = .leading; text.spacing = 1

            let sw = NSSwitch()
            sw.state = TweaksStore.isOn(tw.id) ? .on : .off
            sw.tag = i; sw.target = self; sw.action = #selector(toggled(_:))
            switches[i] = tw.id

            let row = NSStackView(views: [text, NSView(), sw])
            row.orientation = .horizontal; row.alignment = .centerY; row.spacing = 12
            row.translatesAutoresizingMaskIntoConstraints = false
            rows.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
        }

        let scroll = NSScrollView()
        scroll.drawsBackground = false; scroll.hasVerticalScroller = false; scroll.borderType = .noBorder
        scroll.documentView = rows
        scroll.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(scroll)

        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor), glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor), glass.trailingAnchor.constraint(equalTo: trailingAnchor),

            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),

            cardGlass.topAnchor.constraint(equalTo: card.topAnchor), cardGlass.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            cardGlass.leadingAnchor.constraint(equalTo: card.leadingAnchor), cardGlass.trailingAnchor.constraint(equalTo: card.trailingAnchor),

            title.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            title.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            close.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            close.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            close.widthAnchor.constraint(equalToConstant: 22), close.heightAnchor.constraint(equalToConstant: 22),

            hint.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 6),
            hint.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            hint.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),

            scroll.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            scroll.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            scroll.heightAnchor.constraint(lessThanOrEqualToConstant: 320),
            scroll.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),
            rows.widthAnchor.constraint(equalTo: scroll.widthAnchor),
        ])
    }

    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onClose(); return }
        super.keyDown(with: event)
    }

    @objc private func toggled(_ sender: NSSwitch) {
        guard let id = switches[sender.tag] else { return }
        onToggle(id, sender.state == .on)
    }
    @objc private func closeTapped() { onClose() }
}

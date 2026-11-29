import AppKit

/// A card surface that reports hover so the grid can highlight under the cursor.
private final class HoverCard: NSView {
    var onHover: (Bool) -> Void = { _ in }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
            options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { onHover(true) }
    override func mouseExited(with event: NSEvent) { onHover(false) }
}

/// One grid cell: a Liquid-Glass card with a rounded icon and a name.
final class AppCard: NSCollectionViewItem {
    static let id = NSUserInterfaceItemIdentifier("AppCard")
    private let icon = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private var hover = false { didSet { refresh() } }
    private var token = 0

    override func loadView() {
        // No heavy card frame — just a square app-style icon + label, with a
        // soft rounded highlight on hover (Launchpad-like, reads as a clean square).
        let card = HoverCard()
        card.wantsLayer = true
        card.layer?.cornerRadius = 14
        card.layer?.cornerCurve = .continuous
        card.onHover = { [weak self] h in self?.hover = h }
        view = card

        icon.wantsLayer = true
        icon.layer?.cornerRadius = 13          // squircle, like a real app icon
        icon.layer?.cornerCurve = .continuous
        icon.layer?.masksToBounds = true
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false

        name.font = .systemFont(ofSize: 11, weight: .medium)
        name.alignment = .center
        name.lineBreakMode = .byTruncatingTail
        name.maximumNumberOfLines = 2
        name.cell?.truncatesLastVisibleLine = true
        name.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(icon); card.addSubview(name)
        NSLayoutConstraint.activate([
            icon.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            icon.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            icon.widthAnchor.constraint(equalToConstant: 52),   // square
            icon.heightAnchor.constraint(equalToConstant: 52),
            name.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 7),
            name.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 4),
            name.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -4),
        ])
        refresh()
    }

    private func refresh() {
        view.layer?.backgroundColor = NSColor.white.withAlphaComponent(hover ? 0.08 : 0).cgColor
    }

    func configure(app: WebApp) {
        token += 1; let t = token
        name.stringValue = app.name
        icon.image = nil
        icon.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.06).cgColor
        IconLoader.shared.icon(for: app) { [weak self] img in
            guard let self, self.token == t else { return }
            self.icon.image = img
        }
    }

    func configure(tool: NativeKind) {
        token += 1
        name.stringValue = tool.title
        let cfg = NSImage.SymbolConfiguration(pointSize: 22, weight: .regular)
        icon.image = NSImage(systemSymbolName: tool.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
        icon.contentTintColor = .brand
        icon.imageScaling = .scaleNone
        icon.layer?.backgroundColor = NSColor.brand.withAlphaComponent(0.14).cgColor
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        icon.imageScaling = .scaleProportionallyUpOrDown   // reset for web favicons
    }
}

/// In-panel "Add" picker: an Apps tab (Liquid-Glass search + category filter +
/// a responsive grid of ~300 tools, or any custom URL) and a Tools tab (built-in
/// tools as the same card grid).
final class AddAppOverlay: NSView, NSCollectionViewDataSource, NSCollectionViewDelegate {
    private let onAdd: (WebApp) -> Void
    private let onClose: () -> Void
    let searchField = LiquidSearchField(placeholder: "Search apps, paste a URL, or search the web…")
    private let appsTab = PillButton("Apps")
    private let toolsTab = PillButton("Tools")
    private let filterButton = PillButton("All  ▾")
    private lazy var tabControl: NSStackView = {
        let s = NSStackView(views: [appsTab, toolsTab])
        s.orientation = .horizontal; s.spacing = 6; s.alignment = .centerY
        return s
    }()
    private let appsContainer = NSView()
    private let toolsContainer = NSView()
    private let appsGrid = NSCollectionView()
    private let toolsGrid = NSCollectionView()
    private var selectedCategory: String? = nil
    private var results: [WebApp] = []
    private let tools = NativeKind.allCases

    init(onAdd: @escaping (WebApp) -> Void, onClose: @escaping () -> Void) {
        self.onAdd = onAdd
        self.onClose = onClose
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        build()
        reload("")
    }
    required init?(coder: NSCoder) { fatalError() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onClose() } else { super.keyDown(with: event) }
    }

    private func gridLayout() -> NSCollectionViewFlowLayout {
        let l = NSCollectionViewFlowLayout()
        l.itemSize = NSSize(width: 88, height: 96)
        l.minimumInteritemSpacing = 10
        l.minimumLineSpacing = 14
        l.sectionInset = NSEdgeInsets(top: 8, left: 16, bottom: 16, right: 16)
        return l
    }

    private func configure(_ grid: NSCollectionView) {
        grid.collectionViewLayout = gridLayout()
        grid.isSelectable = true
        grid.backgroundColors = [.clear]
        grid.register(AppCard.self, forItemWithIdentifier: AppCard.id)
        grid.dataSource = self
        grid.delegate = self
    }

    private func build() {
        let glass = NSVisualEffectView()
        glass.material = .menu; glass.blendingMode = .behindWindow; glass.state = .active
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

        let close = NSButton(image: NSImage(systemSymbolName: "xmark.circle.fill",
                                            accessibilityDescription: "Close") ?? NSImage(),
                             target: self, action: #selector(closeTapped))
        close.isBordered = false; close.contentTintColor = .tertiaryLabelColor
        close.translatesAutoresizingMaskIntoConstraints = false
        addSubview(close)

        appsTab.isOn = true
        appsTab.onClick = { [weak self] in self?.selectTab(apps: true) }
        toolsTab.onClick = { [weak self] in self?.selectTab(apps: false) }
        filterButton.onClick = { [weak self] in self?.showCategoryMenu() }
        searchField.onChange = { [weak self] q in self?.reload(q) }
        searchField.onSubmit = { [weak self] in self?.addFirst() }

        close.widthAnchor.constraint(equalToConstant: 20).isActive = true
        close.heightAnchor.constraint(equalToConstant: 20).isActive = true

        // Whole header on ONE row: [Apps][Tools]  [🔍 search…]  [All ▾]  ✕
        // A single horizontal stack with a fixed height makes the layout robust;
        // the search field takes the slack, the rest hug their content.
        let header = NSStackView(views: [appsTab, toolsTab, searchField, filterButton, close])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 8
        header.translatesAutoresizingMaskIntoConstraints = false
        searchField.setContentHuggingPriority(.init(10), for: .horizontal)
        searchField.setContentCompressionResistancePriority(.init(10), for: .horizontal)
        [appsTab, toolsTab, filterButton].forEach {
            $0.setContentHuggingPriority(.required, for: .horizontal)
            $0.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        addSubview(header)

        appsContainer.translatesAutoresizingMaskIntoConstraints = false
        toolsContainer.translatesAutoresizingMaskIntoConstraints = false
        toolsContainer.isHidden = true
        addSubview(appsContainer); addSubview(toolsContainer)

        buildAppsTab()
        buildToolsTab()

        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor), glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor), glass.trailingAnchor.constraint(equalTo: trailingAnchor),

            header.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            header.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            header.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            header.heightAnchor.constraint(equalToConstant: 28),

            appsContainer.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12),
            appsContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            appsContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            appsContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
            toolsContainer.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12),
            toolsContainer.leadingAnchor.constraint(equalTo: leadingAnchor),
            toolsContainer.trailingAnchor.constraint(equalTo: trailingAnchor),
            toolsContainer.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    private func selectTab(apps: Bool) {
        appsTab.isOn = apps; toolsTab.isOn = !apps
        appsContainer.isHidden = !apps
        toolsContainer.isHidden = apps
        // Search + filter only apply to the Apps tab.
        searchField.isHidden = !apps
        filterButton.isHidden = !apps
        if apps { window?.makeFirstResponder(searchField.field) }
    }

    // MARK: Apps tab

    private func buildAppsTab() {
        configure(appsGrid)
        let scroll = NSScrollView()
        scroll.documentView = appsGrid
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        appsContainer.addSubview(scroll)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: appsContainer.topAnchor, constant: 2),
            scroll.leadingAnchor.constraint(equalTo: appsContainer.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: appsContainer.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: appsContainer.bottomAnchor, constant: -6),
        ])
    }

    /// The category filter, now a compact dropdown menu on the header row.
    private func showCategoryMenu() {
        let menu = NSMenu()
        let all = menu.addItem(withTitle: "All", action: #selector(pickCategory(_:)), keyEquivalent: "")
        all.target = self; all.representedObject = ""
        all.state = (selectedCategory == nil) ? .on : .off
        menu.addItem(.separator())
        for cat in Catalog.categories {
            let it = menu.addItem(withTitle: cat, action: #selector(pickCategory(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = cat
            it.state = (selectedCategory == cat) ? .on : .off
        }
        let p = NSPoint(x: 0, y: filterButton.bounds.height + 4)
        menu.popUp(positioning: nil, at: p, in: filterButton)
    }

    @objc private func pickCategory(_ sender: NSMenuItem) {
        let cat = sender.representedObject as? String
        selectedCategory = (cat?.isEmpty ?? true) ? nil : cat
        filterButton.title = (selectedCategory ?? "All") + "  ▾"
        filterButton.needsDisplay = true
        filterButton.invalidateIntrinsicContentSize()
        reload(searchField.stringValue)
    }

    // MARK: Tools tab

    private func buildToolsTab() {
        let header = NSTextField(labelWithString: "Built-in native tools — no browser, just the panel.")
        header.font = .systemFont(ofSize: 12); header.textColor = .secondaryLabelColor
        header.translatesAutoresizingMaskIntoConstraints = false
        toolsContainer.addSubview(header)

        configure(toolsGrid)
        let scroll = NSScrollView()
        scroll.documentView = toolsGrid
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        toolsContainer.addSubview(scroll)

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: toolsContainer.topAnchor, constant: 4),
            header.leadingAnchor.constraint(equalTo: toolsContainer.leadingAnchor, constant: 16),
            header.trailingAnchor.constraint(equalTo: toolsContainer.trailingAnchor, constant: -16),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: toolsContainer.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: toolsContainer.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: toolsContainer.bottomAnchor, constant: -6),
        ])
        toolsGrid.reloadData()
    }

    // MARK: Search / data

    private func reload(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespaces)
        var r = Catalog.filtered(query: q, category: selectedCategory).map { Self.webApp(from: $0) }
        if !q.isEmpty {
            let looksLikeURL = q.contains("://") || (q.contains(".") && !q.contains(" "))
            if looksLikeURL {
                // A pasted/typed address → add it as a direct web app on top.
                r.insert(WebApp(name: prettyName(from: q), url: q), at: 0)
            } else if r.isEmpty && !q.contains(" ") {
                // A single unknown word → also offer the guessed .com domain.
                r.append(WebApp(name: prettyName(from: "\(q).com"), url: "\(q).com"))
            }
            // ALWAYS offer a Google search last, so an app you can't find in the
            // catalogue is one click away (navigate, then "Set current page as home"
            // to pin the page you actually want).
            let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
            r.append(WebApp(name: "Search “\(q)” on Google",
                            url: "https://www.google.com/search?q=\(encoded)",
                            icon: "https://www.google.com/favicon.ico"))
        }
        results = r
        appsGrid.reloadData()
        appsGrid.enclosingScrollView?.documentView?.scroll(.zero)
    }

    private func addFirst() {
        guard let first = results.first else { return }
        onAdd(first); onClose()
    }

    private static func webApp(from c: CatalogApp) -> WebApp {
        let host = URL(string: c.url)?.host ?? ""
        switch host {
        case "web.whatsapp.com":
            // web.whatsapp.com's own favicon is a near-invisible white glyph, so
            // pin the real brand logo (DuckDuckGo serves the green WhatsApp icon
            // for the apex domain).
            return WebApp(name: c.name, url: c.url, isolated: true, icon: "https://icons.duckduckgo.com/ip3/whatsapp.com.ico")
        case "web.telegram.org":
            return WebApp(name: c.name, url: c.url, icon: "https://web.telegram.org/favicon.ico")
        default:
            return WebApp(name: c.name, url: c.url, affiliateURL: c.affiliate)
        }
    }

    private func prettyName(from urlText: String) -> String {
        var s = urlText.replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .replacingOccurrences(of: "www.", with: "")
        if let slash = s.firstIndex(of: "/") { s = String(s[..<slash]) }
        if let dot = s.firstIndex(of: ".") { s = String(s[..<dot]) }
        return s.isEmpty ? "Web App" : s.prefix(1).uppercased() + s.dropFirst()
    }

    // MARK: NSCollectionView

    func collectionView(_ cv: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        cv === toolsGrid ? tools.count : results.count
    }

    func collectionView(_ cv: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let item = cv.makeItem(withIdentifier: AppCard.id, for: indexPath) as! AppCard
        if cv === toolsGrid { item.configure(tool: tools[indexPath.item]) }
        else { item.configure(app: results[indexPath.item]) }
        return item
    }

    func collectionView(_ cv: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
        guard let ip = indexPaths.first else { return }
        if cv === toolsGrid {
            let kind = tools[ip.item]
            onAdd(WebApp(name: kind.title, url: "", kind: kind.rawValue))
        } else {
            guard ip.item < results.count else { return }
            onAdd(results[ip.item])
        }
        onClose()
    }

    @objc private func closeTapped() { onClose() }
}

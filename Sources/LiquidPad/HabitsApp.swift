import AppKit

private final class FlippedView: NSView { override var isFlipped: Bool { true } }

private let habitFmt: DateFormatter = {
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); return f
}()
private let habitPretty: DateFormatter = {
    let f = DateFormatter(); f.dateFormat = "EEEE d MMM yyyy"; return f
}()
private let cal = Calendar.current
private func key(_ d: Date) -> String { habitFmt.string(from: d) }
private func startOfToday() -> Date { cal.startOfDay(for: Date()) }

/// 0 = week starts Sunday, 1 = week starts Monday.
enum WeekStart {
    static var mondayFirst: Bool { UserDefaults.standard.integer(forKey: "liquidpad.weekstart") == 1 }
}

/// Tints to pick from per habit.
enum HabitPalette {
    static let colors: [NSColor] = [
        NSColor(calibratedRed: 0.22, green: 0.70, blue: 0.40, alpha: 1),
        NSColor(calibratedRed: 0.27, green: 0.52, blue: 0.96, alpha: 1),
        NSColor(calibratedRed: 0.61, green: 0.35, blue: 0.92, alpha: 1),
        NSColor(calibratedRed: 0.92, green: 0.34, blue: 0.34, alpha: 1),
        NSColor(calibratedRed: 0.95, green: 0.55, blue: 0.20, alpha: 1),
        NSColor(calibratedRed: 0.18, green: 0.70, blue: 0.70, alpha: 1),
        NSColor(calibratedRed: 0.92, green: 0.40, blue: 0.68, alpha: 1),
        NSColor(calibratedRed: 0.85, green: 0.72, blue: 0.20, alpha: 1),
    ]
    static func color(_ i: Int?) -> NSColor { colors[(i ?? 0) % colors.count] }
}

// MARK: - Model

/// When a habit is "due". daily = every day; days = specific weekdays (1=Sun…7=Sat);
/// weekly = any N days per week.
struct HabitSchedule: Codable, Equatable {
    var kind: Int       // 0 daily, 1 specific weekdays, 2 N per week
    var days: [Int]     // weekdays (kind 1)
    var target: Int     // times per week (kind 2)
    static let daily = HabitSchedule(kind: 0, days: [], target: 0)

    /// Is this weekday eligible? (daily + weekly count every day as eligible.)
    func dueOn(weekday: Int) -> Bool { kind == 1 ? days.contains(weekday) : true }

    var label: String {
        switch kind {
        case 1:
            if Set(days) == Set(1...7) || days.isEmpty { return "Daily" }
            let names = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            let order = WeekStart.mondayFirst ? [2, 3, 4, 5, 6, 7, 1] : [1, 2, 3, 4, 5, 6, 7]
            return order.filter { days.contains($0) }.map { names[$0] }.joined(separator: " ")
        case 2: return "\(target)× / week"
        default: return "Daily"
        }
    }
}

struct Habit: Codable {
    var id: UUID
    var name: String
    var dates: [String]          // done days "yyyy-MM-dd"
    var color: Int?
    var emoji: String?
    var schedule: HabitSchedule?

    init(name: String, dates: [String] = [], color: Int? = nil, emoji: String? = nil, schedule: HabitSchedule? = nil) {
        self.id = UUID(); self.name = name; self.dates = dates; self.color = color; self.emoji = emoji; self.schedule = schedule
    }
    // Backward-compatible decode (old habits had only name/dates/color).
    enum CodingKeys: String, CodingKey { case id, name, dates, color, emoji, schedule }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        dates = (try? c.decode([String].self, forKey: .dates)) ?? []
        color = try? c.decode(Int.self, forKey: .color)
        emoji = try? c.decode(String.self, forKey: .emoji)
        schedule = try? c.decode(HabitSchedule.self, forKey: .schedule)
    }
    var sched: HabitSchedule { schedule ?? .daily }
    var done: Set<String> { Set(dates) }
    func dueOn(_ date: Date) -> Bool { sched.dueOn(weekday: cal.component(.weekday, from: date)) }
}

// MARK: - Stats engine

private enum HabitStats {
    /// Current streak. daily/days → consecutive due-days done (today not-yet-done is a
    /// grace, not a break). weekly → consecutive weeks that hit the target.
    static func currentStreak(_ h: Habit) -> Int {
        if h.sched.kind == 2 { return weeklyStreak(h) }
        let set = h.done
        var day = startOfToday()
        if h.dueOn(day) && !set.contains(key(day)) { day = cal.date(byAdding: .day, value: -1, to: day)! }
        var count = 0, guardN = 0
        while guardN < 366 * 6 {
            guardN += 1
            if h.dueOn(day) {
                if set.contains(key(day)) { count += 1 } else { break }
            }
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    static func bestStreak(_ h: Habit) -> Int {
        if h.sched.kind == 2 { return weeklyBest(h) }
        guard let first = h.dates.min(), let start = habitFmt.date(from: first) else { return 0 }
        let set = h.done
        var day = cal.startOfDay(for: start), best = 0, run = 0
        let end = startOfToday()
        var guardN = 0
        while day <= end && guardN < 366 * 12 {
            guardN += 1
            if h.dueOn(day) { if set.contains(key(day)) { run += 1; best = max(best, run) } else { run = 0 } }
            day = cal.date(byAdding: .day, value: 1, to: day)!
        }
        return best
    }

    /// % of due days in the last 30 days that were done.
    static func rate30(_ h: Habit) -> Int {
        if h.sched.kind == 2 {
            // last 4 weeks vs target
            var hit = 0
            for w in 0..<4 { if weekCount(h, weeksAgo: w) >= max(1, h.sched.target) { hit += 1 } }
            return Int((Double(hit) / 4.0 * 100).rounded())
        }
        let set = h.done
        var due = 0, done = 0
        for i in 0..<30 {
            let d = cal.date(byAdding: .day, value: -i, to: startOfToday())!
            if h.dueOn(d) { due += 1; if set.contains(key(d)) { done += 1 } }
        }
        return due == 0 ? 0 : Int((Double(done) / Double(due) * 100).rounded())
    }

    /// (done, target) for the current week.
    static func week(_ h: Habit) -> (Int, Int) {
        let days = weekDates(weeksAgo: 0)
        let set = h.done
        // Bound the numerator to DUE days so it can't exceed the (due-day) target — else a
        // scheduled-days habit logged on an off day showed e.g. "wk 4/3" (done > target).
        // dueOn is true for kind 0 and kind 2, so only kind 1 (scheduled weekdays) narrows.
        let done = days.filter { h.dueOn($0) && set.contains(key($0)) }.count
        let target = h.sched.kind == 2 ? max(1, h.sched.target) : days.filter { h.dueOn($0) }.count
        return (done, target)
    }

    static func doneToday(_ h: Habit) -> Bool { h.done.contains(key(startOfToday())) }
    static func dueToday(_ h: Habit) -> Bool { h.dueOn(startOfToday()) }

    // weekly helpers
    static func weekDates(weeksAgo: Int) -> [Date] {
        var c = cal; c.firstWeekday = WeekStart.mondayFirst ? 2 : 1
        let now = c.date(byAdding: .weekOfYear, value: -weeksAgo, to: Date())!
        let start = c.dateInterval(of: .weekOfYear, for: now)!.start
        return (0..<7).map { c.date(byAdding: .day, value: $0, to: start)! }
    }
    static func weekCount(_ h: Habit, weeksAgo: Int) -> Int {
        let set = h.done; return weekDates(weeksAgo: weeksAgo).filter { set.contains(key($0)) }.count
    }
    static func weeklyStreak(_ h: Habit) -> Int {
        let t = max(1, h.sched.target)
        var w = 0, count = 0
        if weekCount(h, weeksAgo: 0) < t { w = 1 }       // current week in progress = grace
        var guardN = 0
        while guardN < 520 { guardN += 1
            if weekCount(h, weeksAgo: w) >= t { count += 1; w += 1 } else { break }
            if w > 520 { break }
        }
        return count
    }
    static func weeklyBest(_ h: Habit) -> Int {
        let t = max(1, h.sched.target)
        guard let first = h.dates.min(), let firstDate = habitFmt.date(from: first) else { return 0 }
        // Start the scan at the FIRST logged week (capped ~3 years) instead of always
        // striding 156 weeks — a habit created yesterday was doing 156×7 date computations
        // on every subtitle render. Result-identical; just skips the empty tail.
        let weeksSinceFirst = cal.dateComponents([.weekOfYear], from: cal.startOfDay(for: firstDate), to: Date()).weekOfYear ?? 156
        var best = 0, run = 0
        for w in stride(from: min(156, max(0, weeksSinceFirst)), through: 0, by: -1) {
            if weekCount(h, weeksAgo: w) >= t { run += 1; best = max(best, run) } else { run = 0 }
        }
        return best
    }
}

// MARK: - Today check circle (the hero interaction)

private final class CheckCircle: NSButton {
    var tint: NSColor = .systemGreen { didSet { needsDisplay = true } }
    var on = false { didSet { needsDisplay = true } }
    var dimmed = false { didSet { needsDisplay = true } }   // not due today

    init() {
        super.init(frame: .zero)
        isBordered = false; title = ""; wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 30).isActive = true
        heightAnchor.constraint(equalToConstant: 30).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func pulse() {
        let a = CABasicAnimation(keyPath: "transform.scale")
        a.fromValue = 0.78; a.toValue = 1.0; a.duration = 0.22
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer?.add(a, forKey: "pulse")
    }

    override func draw(_ dirtyRect: NSRect) {
        let d: CGFloat = 24
        let rect = NSRect(x: (bounds.width - d) / 2, y: (bounds.height - d) / 2, width: d, height: d)
        if on {
            tint.withAlphaComponent(dimmed ? 0.5 : 1).setFill()
            NSBezierPath(ovalIn: rect).fill()
            let p = NSBezierPath()
            p.move(to: NSPoint(x: rect.minX + 6.5, y: rect.midY + 0.5))
            p.line(to: NSPoint(x: rect.midX - 1.5, y: rect.minY + 7))
            p.line(to: NSPoint(x: rect.maxX - 6, y: rect.maxY - 7))
            p.lineWidth = 2.2; p.lineCapStyle = .round; p.lineJoinStyle = .round
            NSColor.white.setStroke(); p.stroke()
        } else {
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1))
            ring.lineWidth = 2
            (dimmed ? NSColor.tertiaryLabelColor : tint.withAlphaComponent(0.55)).setStroke()
            ring.stroke()
        }
    }
}

// MARK: - Today summary ring (header)

private final class TodayRing: NSView {
    var done = 0 { didSet { needsDisplay = true } }
    var total = 0 { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        let d = min(bounds.width, bounds.height) - 4
        let rect = NSRect(x: (bounds.width - d) / 2, y: (bounds.height - d) / 2, width: d, height: d)
        let bg = NSBezierPath(ovalIn: rect.insetBy(dx: 2, dy: 2)); bg.lineWidth = 3
        NSColor.labelColor.withAlphaComponent(0.12).setStroke(); bg.stroke()
        guard total > 0 else { return }
        let frac = min(1, CGFloat(done) / CGFloat(total))
        let c = NSPoint(x: rect.midX, y: rect.midY), r = (d - 4) / 2
        let arc = NSBezierPath()
        arc.appendArc(withCenter: c, radius: r, startAngle: 90, endAngle: 90 - 360 * frac, clockwise: true)
        arc.lineWidth = 3; arc.lineCapStyle = .round
        (done >= total ? NSColor.systemGreen : NSColor.brand).setStroke(); arc.stroke()
    }
}

// MARK: - Year heatmap (responsive, schedule-aware)

private final class YearGridView: NSView {
    var habit = Habit(name: "") { didSet { needsDisplay = true } }
    var tint: NSColor = HabitPalette.colors[0] { didSet { needsDisplay = true } }
    var onToggle: (String) -> Void = { _ in }
    var onHover: (String?) -> Void = { _ in }

    private let cell: CGFloat = 12
    private let gap: CGFloat = 3
    private let rows = 7
    override var isFlipped: Bool { true }

    init() { super.init(frame: .zero); frame = NSRect(origin: .zero, size: intrinsicContentSize) }
    required init?(coder: NSCoder) { fatalError() }

    private var year: Int { cal.component(.year, from: Date()) }
    private func jan1() -> Date { cal.date(from: DateComponents(year: year, month: 1, day: 1))! }
    private func dec31() -> Date { cal.date(from: DateComponents(year: year, month: 12, day: 31))! }
    private func startDate() -> Date {
        let wd = cal.component(.weekday, from: jan1())
        let offset = WeekStart.mondayFirst ? ((wd + 5) % 7) : (wd - 1)
        return cal.date(byAdding: .day, value: -offset, to: jan1())!
    }
    private var cols: Int {
        let days = cal.dateComponents([.day], from: startDate(), to: dec31()).day ?? 364
        return Int((Double(days) / 7.0).rounded(.up)) + 1
    }
    override var intrinsicContentSize: NSSize {
        NSSize(width: CGFloat(cols) * (cell + gap) - gap, height: CGFloat(rows) * (cell + gap) - gap)
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    private func date(col: Int, row: Int) -> Date? {
        guard let d = cal.date(byAdding: .day, value: col * 7 + row, to: startDate()) else { return nil }
        return (d >= jan1() && d <= dec31()) ? d : nil
    }
    private func date(at p: NSPoint) -> Date? {
        let step = cell + gap; let col = Int(p.x / step), row = Int(p.y / step)
        guard col >= 0, col < cols, row >= 0, row < rows else { return nil }
        return date(col: col, row: row)
    }

    override func draw(_ dirtyRect: NSRect) {
        let today = startOfToday(); let todayKey = key(today)
        let set = habit.done; let step = cell + gap
        for col in 0..<cols {
            for row in 0..<rows {
                let rect = NSRect(x: CGFloat(col) * step, y: CGFloat(row) * step, width: cell, height: cell)
                let path = NSBezierPath(roundedRect: rect, xRadius: 2.5, yRadius: 2.5)
                guard let d = date(col: col, row: row) else {
                    NSColor.labelColor.withAlphaComponent(0.04).setFill(); path.fill(); continue
                }
                let k = key(d), due = habit.dueOn(d)
                if set.contains(k) {
                    (due ? tint : tint.withAlphaComponent(0.55)).setFill()        // done
                } else if d > today {
                    NSColor.labelColor.withAlphaComponent(0.05).setFill()          // future
                } else if !due {
                    NSColor.labelColor.withAlphaComponent(0.06).setFill()          // not scheduled → faint
                } else {
                    NSColor.labelColor.withAlphaComponent(0.13).setFill()          // missed/eligible
                }
                path.fill()
                if k == todayKey { tint.withAlphaComponent(0.95).setStroke(); path.lineWidth = 1.6; path.stroke() }
            }
        }
    }
    override func mouseDown(with event: NSEvent) {
        guard let d = date(at: convert(event.locationInWindow, from: nil)), d <= Date() else { return }
        onToggle(key(d))
    }
    override func mouseMoved(with event: NSEvent) {
        guard let d = date(at: convert(event.locationInWindow, from: nil)) else { onHover(nil); return }
        let k = key(d)
        // Match the mouseDown gate (d <= Date()): mark future cells as non-actionable so the
        // tooltip doesn't read like a normal day that then does nothing on click.
        let suffix: String
        if d > Date() { suffix = "  ·  upcoming" }
        else if habit.done.contains(k) { suffix = "  ·  done ✓" }
        else { suffix = habit.dueOn(d) ? "" : "  ·  rest day" }
        onHover(habitPretty.string(from: d) + suffix)
    }
    override func mouseExited(with event: NSEvent) { onHover(nil) }
}

// MARK: - Habits app

final class HabitsApp: NSView {
    private let storeKey: String
    private var habits: [Habit] = []
    private let input = NSTextField()
    private let hoverLabel = NSTextField(labelWithString: " ")
    private let todayLabel = NSTextField(labelWithString: "")
    private let todayRing = TodayRing()
    private let listStack = NSStackView()
    private let emptyLabel = NSTextField(labelWithString: "")

    init(storeKey: String) {
        self.storeKey = storeKey
        super.init(frame: .zero)
        load(); build(); rebuild()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        let title = NSTextField(labelWithString: "Habits")
        title.font = .systemFont(ofSize: 17, weight: .bold)
        title.translatesAutoresizingMaskIntoConstraints = false
        addSubview(title)

        todayLabel.font = .systemFont(ofSize: 12, weight: .medium)
        todayLabel.textColor = .secondaryLabelColor
        todayLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(todayLabel)

        todayRing.translatesAutoresizingMaskIntoConstraints = false
        addSubview(todayRing)

        hoverLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        hoverLabel.textColor = .tertiaryLabelColor
        hoverLabel.alignment = .right
        hoverLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hoverLabel)

        input.placeholderString = "New habit — type and press Return…"
        input.font = .systemFont(ofSize: 13)
        input.target = self; input.action = #selector(addHabit)
        input.translatesAutoresizingMaskIntoConstraints = false
        addSubview(input)

        emptyLabel.stringValue = "Build a streak.\nAdd your first habit above — check it off each day and don't break the chain."
        emptyLabel.font = .systemFont(ofSize: 12); emptyLabel.textColor = .tertiaryLabelColor
        emptyLabel.alignment = .center; emptyLabel.maximumNumberOfLines = 3
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.isHidden = true
        addSubview(emptyLabel)

        listStack.orientation = .vertical; listStack.alignment = .leading; listStack.spacing = 14
        listStack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = NSScrollView()
        scroll.drawsBackground = false; scroll.hasVerticalScroller = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        let doc = FlippedView(); doc.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = doc; doc.addSubview(listStack)

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 18),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            todayRing.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            todayRing.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            todayRing.widthAnchor.constraint(equalToConstant: 26), todayRing.heightAnchor.constraint(equalToConstant: 26),
            todayLabel.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            todayLabel.trailingAnchor.constraint(equalTo: todayRing.leadingAnchor, constant: -8),

            input.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 12),
            input.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            input.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            hoverLabel.topAnchor.constraint(equalTo: input.bottomAnchor, constant: 6),
            hoverLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            hoverLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),

            scroll.topAnchor.constraint(equalTo: hoverLabel.bottomAnchor, constant: 6),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),

            emptyLabel.topAnchor.constraint(equalTo: scroll.topAnchor, constant: 40),
            emptyLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 36),
            emptyLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -36),

            doc.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            doc.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            doc.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            doc.widthAnchor.constraint(equalTo: scroll.widthAnchor),
            listStack.topAnchor.constraint(equalTo: doc.topAnchor, constant: 4),
            listStack.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            listStack.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            listStack.bottomAnchor.constraint(equalTo: doc.bottomAnchor, constant: -6),
        ])
    }

    // MARK: build cards

    private func rebuild() {
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        emptyLabel.isHidden = !habits.isEmpty

        // Header today summary.
        let dueToday = habits.filter { HabitStats.dueToday($0) }
        let doneToday = dueToday.filter { HabitStats.doneToday($0) }.count
        todayRing.done = doneToday; todayRing.total = dueToday.count
        if dueToday.isEmpty {
            todayLabel.stringValue = habits.isEmpty ? "" : "Rest day"
        } else if doneToday == dueToday.count {
            todayLabel.stringValue = "All done today 🎉"
        } else {
            todayLabel.stringValue = "\(doneToday)/\(dueToday.count) today"
        }

        for (i, habit) in habits.enumerated() {
            listStack.addArrangedSubview(makeCard(i, habit))
            listStack.arrangedSubviews.last!.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        }
    }

    private func makeCard(_ i: Int, _ habit: Habit) -> NSView {
        let tint = HabitPalette.color(habit.color)

        // Identity (emoji or colored dot) + name + schedule subtitle.
        let idBtn = NSButton(title: "", target: self, action: #selector(editEmoji(_:)))
        idBtn.tag = i; idBtn.isBordered = false; idBtn.imagePosition = .imageOnly
        if let e = habit.emoji, !e.isEmpty {
            idBtn.title = e; idBtn.attributedTitle = NSAttributedString(string: e, attributes: [.font: NSFont.systemFont(ofSize: 20)])
        } else { idBtn.image = dotImage(tint, 16) }
        idBtn.translatesAutoresizingMaskIntoConstraints = false
        idBtn.widthAnchor.constraint(equalToConstant: 26).isActive = true

        let name = NSTextField(labelWithString: habit.name)
        name.font = .systemFont(ofSize: 14, weight: .semibold)

        let sub = NSTextField(labelWithString: subtitle(habit))
        sub.font = .systemFont(ofSize: 11); sub.textColor = .secondaryLabelColor

        let nameStack = NSStackView(views: [name, sub])
        nameStack.orientation = .vertical; nameStack.alignment = .leading; nameStack.spacing = 2

        // Today hero toggle.
        let check = CheckCircle()
        check.tint = tint
        check.on = HabitStats.doneToday(habit)
        check.dimmed = !HabitStats.dueToday(habit)
        check.tag = i; check.target = self; check.action = #selector(toggleToday(_:))
        check.toolTip = HabitStats.dueToday(habit) ? "Mark today done" : "Not scheduled today (you can still log it)"

        let menu = iconButton("ellipsis", #selector(showMenu(_:)), i)

        let header = NSStackView(views: [idBtn, nameStack, NSView(), check, menu])
        header.orientation = .horizontal; header.alignment = .centerY; header.spacing = 10
        header.translatesAutoresizingMaskIntoConstraints = false

        // Heatmap.
        let grid = YearGridView()
        grid.habit = habit; grid.tint = tint
        grid.onToggle = { [weak self] day in self?.toggle(habit: i, day: day) }
        grid.onHover = { [weak self] t in self?.hoverLabel.stringValue = t ?? " " }
        grid.frame = NSRect(origin: .zero, size: grid.intrinsicContentSize)
        let gridScroll = NSScrollView()
        gridScroll.documentView = grid; gridScroll.drawsBackground = false
        gridScroll.hasHorizontalScroller = true; gridScroll.hasVerticalScroller = false
        gridScroll.translatesAutoresizingMaskIntoConstraints = false
        gridScroll.heightAnchor.constraint(equalToConstant: grid.intrinsicContentSize.height + 14).isActive = true

        let card = NSView()
        card.wantsLayer = true
        card.layer?.cornerRadius = 14; card.layer?.cornerCurve = .continuous
        card.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.05).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        let inner = NSStackView(views: [header, gridScroll])
        inner.orientation = .vertical; inner.spacing = 12; inner.alignment = .leading
        inner.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: card.topAnchor, constant: 13),
            inner.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -13),
            inner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 15),
            inner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -15),
            header.widthAnchor.constraint(equalTo: inner.widthAnchor),
            gridScroll.widthAnchor.constraint(equalTo: inner.widthAnchor),
        ])
        return card
    }

    /// "Daily · 🔥 12 · 🏆 30 · 86% · this wk 5/7"
    private func subtitle(_ h: Habit) -> String {
        let cur = HabitStats.currentStreak(h), best = HabitStats.bestStreak(h)
        let rate = HabitStats.rate30(h), wk = HabitStats.week(h)
        var parts = [h.sched.label]
        parts.append(cur > 0 ? "🔥 \(cur)" : "🔥 0")
        if best > 0 { parts.append("🏆 \(best)") }
        parts.append("\(rate)%")
        parts.append("wk \(wk.0)/\(wk.1)")
        return parts.joined(separator: "  ·  ")
    }

    // MARK: actions

    @objc private func addHabit() {
        let n = input.stringValue.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        habits.append(Habit(name: n, color: habits.count % HabitPalette.colors.count))
        input.stringValue = ""; save(); rebuild()
    }

    @objc private func toggleToday(_ sender: CheckCircle) {
        let i = sender.tag
        guard habits.indices.contains(i) else { return }
        let k = key(startOfToday())
        if let idx = habits[i].dates.firstIndex(of: k) { habits[i].dates.remove(at: idx) }
        else { habits[i].dates.append(k); sender.pulse() }
        save(); rebuild()
    }

    private func toggle(habit i: Int, day: String) {
        guard habits.indices.contains(i) else { return }
        if let idx = habits[i].dates.firstIndex(of: day) { habits[i].dates.remove(at: idx) }
        else { habits[i].dates.append(day) }
        save(); rebuild()
    }

    @objc private func showMenu(_ sender: NSButton) {
        let i = sender.tag
        guard habits.indices.contains(i) else { return }
        let h = habits[i]
        let menu = NSMenu()
        menu.addItem(withTitle: "Rename…", action: #selector(renameHabit(_:)), keyEquivalent: "").representedTag(i, self)
        menu.addItem(withTitle: "Set emoji…", action: #selector(editEmojiTag(_:)), keyEquivalent: "").representedTag(i, self)

        let colorItem = NSMenuItem(title: "Color", action: nil, keyEquivalent: "")
        let colorMenu = NSMenu()
        for (idx, c) in HabitPalette.colors.enumerated() {
            let it = NSMenuItem(title: "", action: #selector(setColor(_:)), keyEquivalent: "")
            it.target = self; it.image = dotImage(c, 14); it.representedObject = [i, idx]
            it.state = (h.color ?? 0) == idx ? .on : .off
            colorMenu.addItem(it)
        }
        colorItem.submenu = colorMenu; menu.addItem(colorItem)

        // Schedule submenu.
        let schedItem = NSMenuItem(title: "Schedule", action: nil, keyEquivalent: "")
        let sm = NSMenu()
        let daily = NSMenuItem(title: "Every day", action: #selector(setDaily(_:)), keyEquivalent: "")
        daily.target = self; daily.tag = i; daily.state = h.sched.kind != 1 && h.sched.kind != 2 ? .on : .off
        sm.addItem(daily)
        sm.addItem(.separator())
        let names = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let order = WeekStart.mondayFirst ? [2, 3, 4, 5, 6, 7, 1] : [1, 2, 3, 4, 5, 6, 7]
        for wd in order {
            let it = NSMenuItem(title: names[wd], action: #selector(toggleWeekday(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = [i, wd]
            it.state = (h.sched.kind == 1 && h.sched.days.contains(wd)) ? .on : .off
            sm.addItem(it)
        }
        sm.addItem(.separator())
        for n in [2, 3, 4, 5, 6] {
            let it = NSMenuItem(title: "\(n)× per week", action: #selector(setWeekly(_:)), keyEquivalent: "")
            it.target = self; it.representedObject = [i, n]
            it.state = (h.sched.kind == 2 && h.sched.target == n) ? .on : .off
            sm.addItem(it)
        }
        schedItem.submenu = sm; menu.addItem(schedItem)

        menu.addItem(.separator())
        if i > 0 { menu.addItem(withTitle: "Move up", action: #selector(moveHabitUp(_:)), keyEquivalent: "").representedTag(i, self) }
        if i < habits.count - 1 { menu.addItem(withTitle: "Move down", action: #selector(moveHabitDown(_:)), keyEquivalent: "").representedTag(i, self) }
        menu.addItem(.separator())
        let del = menu.addItem(withTitle: "Delete habit", action: #selector(deleteHabit(_:)), keyEquivalent: "")
        del.representedTag(i, self)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
    }

    @objc private func renameHabit(_ sender: NSMenuItem) {
        guard let i = sender.representedObject as? Int, habits.indices.contains(i) else { return }
        promptText(title: "Rename habit", initial: habits[i].name) { [weak self] s in
            guard let self, let s = s, !s.isEmpty else { return }
            self.habits[i].name = s; self.save(); self.rebuild()
        }
    }
    @objc private func editEmoji(_ sender: NSButton) { editEmoji(index: sender.tag) }
    @objc private func editEmojiTag(_ sender: NSMenuItem) { if let i = sender.representedObject as? Int { editEmoji(index: i) } }
    private func editEmoji(index i: Int) {
        guard habits.indices.contains(i) else { return }
        promptText(title: "Habit emoji (leave blank to remove)", initial: habits[i].emoji ?? "") { [weak self] s in
            guard let self else { return }
            self.habits[i].emoji = (s ?? "").trimmingCharacters(in: .whitespaces).isEmpty ? nil : String((s ?? "").prefix(2))
            self.save(); self.rebuild()
        }
    }
    @objc private func setColor(_ sender: NSMenuItem) {
        guard let p = sender.representedObject as? [Int], p.count == 2, habits.indices.contains(p[0]) else { return }
        habits[p[0]].color = p[1]; save(); rebuild()
    }
    @objc private func setDaily(_ sender: NSMenuItem) {
        let i = sender.tag; guard habits.indices.contains(i) else { return }
        habits[i].schedule = .daily; save(); rebuild()
    }
    @objc private func toggleWeekday(_ sender: NSMenuItem) {
        guard let p = sender.representedObject as? [Int], p.count == 2, habits.indices.contains(p[0]) else { return }
        var sc = habits[p[0]].sched
        if sc.kind != 1 { sc = HabitSchedule(kind: 1, days: [], target: 0) }
        if let idx = sc.days.firstIndex(of: p[1]) { sc.days.remove(at: idx) } else { sc.days.append(p[1]) }
        if sc.days.isEmpty { sc = .daily }
        habits[p[0]].schedule = sc; save(); rebuild()
    }
    @objc private func setWeekly(_ sender: NSMenuItem) {
        guard let p = sender.representedObject as? [Int], p.count == 2, habits.indices.contains(p[0]) else { return }
        habits[p[0]].schedule = HabitSchedule(kind: 2, days: [], target: p[1]); save(); rebuild()
    }
    @objc private func moveHabitUp(_ sender: NSMenuItem) {
        guard let i = sender.representedObject as? Int, i > 0, habits.indices.contains(i) else { return }
        habits.swapAt(i, i - 1); save(); rebuild()
    }
    @objc private func moveHabitDown(_ sender: NSMenuItem) {
        guard let i = sender.representedObject as? Int, i < habits.count - 1 else { return }
        habits.swapAt(i, i + 1); save(); rebuild()
    }
    @objc private func deleteHabit(_ sender: NSMenuItem) {
        guard let i = sender.representedObject as? Int, habits.indices.contains(i) else { return }
        habits.remove(at: i); save(); rebuild()
    }

    // MARK: helpers

    private func iconButton(_ symbol: String, _ action: Selector, _ tag: Int) -> NSButton {
        let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage(),
                         target: self, action: action)
        b.isBordered = false; b.tag = tag; b.contentTintColor = .tertiaryLabelColor
        return b
    }
    private func dotImage(_ color: NSColor, _ size: CGFloat) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size))
        img.lockFocus(); color.setFill()
        NSBezierPath(ovalIn: NSRect(x: 1, y: 1, width: size - 2, height: size - 2)).fill(); img.unlockFocus()
        return img
    }
    private func promptText(title: String, initial: String, _ done: @escaping (String?) -> Void) {
        let alert = NSAlert(); alert.messageText = title
        let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24)); tf.stringValue = initial
        alert.accessoryView = tf
        alert.addButton(withTitle: "Save"); alert.addButton(withTitle: "Cancel")
        if let w = window { alert.beginSheetModal(for: w) { r in done(r == .alertFirstButtonReturn ? tf.stringValue : nil) } }
        else { done(alert.runModal() == .alertFirstButtonReturn ? tf.stringValue : nil) }
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: storeKey),
           let saved = try? JSONDecoder().decode([Habit].self, from: data) { habits = saved }
    }
    private func save() {
        if let data = try? JSONEncoder().encode(habits) { UserDefaults.standard.set(data, forKey: storeKey) }
    }
}

private extension NSMenuItem {
    /// Set target + carry an Int in representedObject (for the delete/rename/move actions).
    @discardableResult func representedTag(_ i: Int, _ target: AnyObject) -> NSMenuItem {
        self.target = target; self.representedObject = i; return self
    }
}

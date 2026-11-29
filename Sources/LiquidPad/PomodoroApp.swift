import AppKit

/// A focus timer (Pomodoro). Durations are configurable in Settings. The whole
/// panel turns calm green on a break and warm red during focus, with a clear
/// message telling you what to do.
final class PomodoroApp: NSView {
    private enum Mode { case focus, rest }

    private var mode: Mode = .focus
    private var remaining = 0
    private var running = false
    private var timer: Timer?
    private var endDate: Date?          // wall-clock deadline: keeps the countdown correct
    private var sessions = 0

    private let banner = NSView()
    private let timeLabel = NSTextField(labelWithString: "25:00")
    private let modeLabel = NSTextField(labelWithString: "Focus")
    private let messageLabel = NSTextField(labelWithString: "")
    private let sessionLabel = NSTextField(labelWithString: "0 sessions")
    private let startButton = NSButton()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        remaining = duration(for: .focus)
        build()
        render()
    }

    required init?(coder: NSCoder) { fatalError() }
    deinit { timer?.invalidate() }

    private func duration(for mode: Mode) -> Int {
        let key = mode == .focus ? "liquidpad.focus.work" : "liquidpad.focus.break"
        let v = UserDefaults.standard.integer(forKey: key)
        let minutes = v > 0 ? v : (mode == .focus ? 25 : 5)
        return minutes * 60
    }

    private func build() {
        banner.wantsLayer = true
        banner.layer?.cornerRadius = 16
        banner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(banner)

        modeLabel.font = .systemFont(ofSize: 15, weight: .bold)
        modeLabel.alignment = .center
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 82, weight: .light)
        timeLabel.alignment = .center
        messageLabel.font = .systemFont(ofSize: 13)
        messageLabel.textColor = .secondaryLabelColor
        messageLabel.alignment = .center
        sessionLabel.font = .systemFont(ofSize: 12)
        sessionLabel.textColor = .tertiaryLabelColor
        sessionLabel.alignment = .center

        startButton.title = "Start"
        startButton.bezelStyle = .rounded
        startButton.controlSize = .large
        startButton.target = self
        startButton.action = #selector(toggle)
        startButton.keyEquivalent = " "
        let reset = NSButton(title: "Reset", target: self, action: #selector(resetTimer))
        reset.bezelStyle = .rounded; reset.controlSize = .large
        let skip = NSButton(title: "Skip", target: self, action: #selector(skip))
        skip.bezelStyle = .rounded; skip.controlSize = .large
        let buttons = NSStackView(views: [reset, startButton, skip])
        buttons.spacing = 10

        let stack = NSStackView(views: [modeLabel, timeLabel, messageLabel, sessionLabel, buttons])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            banner.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            banner.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            banner.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            banner.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @objc private func toggle() {
        running.toggle()
        if running {
            endDate = Date().addingTimeInterval(TimeInterval(remaining))
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
            t.tolerance = 0.2          // let macOS coalesce the 1Hz wakeups (battery/fan)
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else {
            if let end = endDate { remaining = max(0, Int(end.timeIntervalSinceNow.rounded())) }
            endDate = nil
            timer?.invalidate(); timer = nil
        }
        render()
    }

    @objc private func resetTimer() {
        timer?.invalidate(); timer = nil
        running = false
        endDate = nil
        remaining = duration(for: mode)
        render()
    }

    @objc private func skip() { switchMode() }

    private func tick() {
        // Derive from the wall-clock deadline so the countdown (and the chime) stay correct
        // even if a tick is coalesced/delayed while the panel is hidden.
        guard let end = endDate else { return }
        remaining = max(0, Int(end.timeIntervalSinceNow.rounded()))
        if remaining <= 0 {
            if mode == .focus { sessions += 1 }
            NSSound(named: "Glass")?.play()
            switchMode()
            return
        }
        // Skip ONLY the UI refresh while off-screen — the deadline already keeps time, so a
        // hidden Pomodoro view stops repainting labels/colours every second for nothing.
        if window?.occlusionState.contains(.visible) ?? false { render() }
    }

    private func switchMode() {
        mode = (mode == .focus) ? .rest : .focus
        remaining = duration(for: mode)
        endDate = running ? Date().addingTimeInterval(TimeInterval(remaining)) : nil
        render()
    }

    private func render() {
        timeLabel.stringValue = String(format: "%02d:%02d", remaining / 60, remaining % 60)
        startButton.title = running ? "Pause" : "Start"
        sessionLabel.stringValue = "\(sessions) focus session\(sessions == 1 ? "" : "s") done"

        if mode == .focus {
            modeLabel.stringValue = "FOCUS TIME"
            modeLabel.textColor = NSColor(calibratedRed: 0.80, green: 0.26, blue: 0.22, alpha: 1)
            messageLabel.stringValue = running ? "Stay on task. You've got this." : "Press start when you're ready to focus."
            banner.layer?.backgroundColor = NSColor(calibratedRed: 0.86, green: 0.30, blue: 0.26, alpha: 0.12).cgColor
        } else {
            modeLabel.stringValue = "BREAK TIME"
            modeLabel.textColor = NSColor(calibratedRed: 0.18, green: 0.55, blue: 0.36, alpha: 1)
            messageLabel.stringValue = "Step away, stretch, breathe. The work can wait."
            banner.layer?.backgroundColor = NSColor(calibratedRed: 0.20, green: 0.62, blue: 0.40, alpha: 0.14).cgColor
        }
    }
}

import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// Window mode (opt-in, Settings) makes LiquidPad a regular Dock app instead of a
// menu-bar slide-over agent. Read at launch; applies after a relaunch.
let windowMode = UserDefaults.standard.bool(forKey: "liquidpad.windowmode")
app.setActivationPolicy(windowMode ? .regular : .accessory)
app.run()

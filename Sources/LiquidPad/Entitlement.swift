import AppKit

/// LiquidPad is free and open source: every feature is unlocked, with no account and no limits.
/// The type stays so the rest of the app can keep asking "is this allowed?" in one place.
enum Entitlement {
    // Kept for call sites that still read them; they no longer limit anything.
    static let freeAppLimit = Int.max
    static let freeWorkspaceLimit = Int.max
    static let freeBoardLimit = Int.max
    static let freeBoardMemberLimit = Int.max

    static var isPro: Bool { true }
    static var planLabel: String { "Open source" }

    /// Where people report bugs and suggest features.
    static let issuesURL = "https://github.com/agentik-os/liquidpad/issues"

    /// No paywall in the open-source build.
    static func promptUpgrade(_ reason: String) {}
}

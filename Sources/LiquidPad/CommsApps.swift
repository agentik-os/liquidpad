import Foundation

/// Communication apps that ring/notify on incoming calls or messages. These are
/// auto-marked "keep active" when added, so a call (WhatsApp / Telegram / Discord
/// …) still rings even when the LiquidPad panel is closed — otherwise the web
/// view would be evicted to free RAM and never receive the call.
enum CommsApps {
    /// Registrable host suffixes for the chat/voice services we know about.
    static let hosts: [String] = [
        "whatsapp.com",
        "web.telegram.org", "telegram.org",
        "discord.com", "discordapp.com",
        "messenger.com",
        "slack.com",
        "teams.microsoft.com", "teams.live.com",
        "chat.google.com",
        "element.io",
        "skype.com",
        "signal.org",
        "mattermost.com",
        "zoom.us",
        "meet.google.com",
        "webex.com",
        "instagram.com",      // DMs / calls
        "messages.google.com", // Messages for web
    ]

    /// True if the URL belongs to a known calling/messaging service.
    static func isComms(_ urlString: String?) -> Bool {
        guard let s = urlString, let host = URL(string: s)?.host?.lowercased() else { return false }
        return hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}

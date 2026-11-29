import Foundation

enum UserAgent {
    /// A current, realistic desktop-Safari user agent.
    ///
    /// Google/Microsoft OAuth reject WKWebView's bare UA (it lacks the
    /// "Version/x Safari/y" suffix that marks a real Safari) AND increasingly
    /// reject a *stale* version string. We previously hard-coded "Version/18.3",
    /// which on a macOS 26 machine looks fake and gets sign-in blocked. So mirror
    /// the running OS to a plausible Safari marketing version instead.
    static let safari: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        // Safari's marketing number tracked macOS+3 (14→17, 15→18) until the 26
        // renumbering aligned them (26→26).
        let safariMajor = v.majorVersion >= 26 ? v.majorVersion : v.majorVersion + 3
        return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) "
            + "Version/\(safariMajor).\(v.minorVersion) Safari/605.1.15"
    }()
}

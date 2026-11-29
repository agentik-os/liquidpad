import Foundation
import CryptoKit

/// Local per-account stash of the whole interface (a `WorkspaceSnapshot` JSON per
/// account, keyed by a hash of the email). This is what makes "each account has its
/// own interface" work on one Mac, for every plan: signing out stashes the account's
/// setup and resets the panel; signing back in restores it instantly. Cloud sync
/// (Pro, per Clerk user in Convex) still wins afterwards when the cloud copy is newer.
enum AccountProfiles {
    private static var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LiquidPad/Profiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    /// Hash the email so the filename never leaks the address (and is path-safe).
    private static func file(for email: String) -> URL {
        let norm = email.lowercased().trimmingCharacters(in: .whitespaces)
        let hash = SHA256.hash(data: Data(norm.utf8)).map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent("\(hash).\(WorkspaceIO.fileExtension)")
    }

    static func stash(_ snap: WorkspaceSnapshot, for email: String) {
        guard !email.isEmpty, let data = try? WorkspaceIO.encode(snap) else { return }
        try? data.write(to: file(for: email), options: .atomic)
    }

    static func restore(for email: String) -> WorkspaceSnapshot? {
        guard !email.isEmpty, let data = try? Data(contentsOf: file(for: email)) else { return nil }
        return try? WorkspaceIO.decode(data)
    }

    /// Deterministic store id for an account's SHARED web session (the cookie jar
    /// behind every non-isolated app while this account owns the interface). Same
    /// email → same UUID forever, so signing back in re-attaches the same logins.
    static func sessionStoreID(for email: String) -> UUID {
        let norm = email.lowercased().trimmingCharacters(in: .whitespaces)
        let h = Array(SHA256.hash(data: Data(norm.utf8)).prefix(16))
        return UUID(uuid: (h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7],
                           h[8], h[9], h[10], h[11], h[12], h[13], h[14], h[15]))
    }
}

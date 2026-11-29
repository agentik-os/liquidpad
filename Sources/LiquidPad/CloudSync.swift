import Foundation

/// Cloud sync needed a LiquidPad account and server, which the open-source build does not have.
/// Your setup stays on this Mac; use Settings › Export / Import setup to move it between Macs.
/// This stand-in keeps the same surface so callers compile unchanged.
final class CloudSync: NSObject {
    static let shared = CloudSync()
    var applySnapshot: ((WorkspaceSnapshot) -> Void)?
    var isApplyingRemote = false
    func accountChanged() {}
    func localChanged() {}
    func flush() {}
    func resetRev() {}
}

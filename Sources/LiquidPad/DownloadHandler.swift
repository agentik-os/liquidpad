import WebKit
import AppKit

/// Saves WKWebView downloads to ~/Downloads, like a normal browser: picks a
/// non-clashing filename, and on completion bounces the Dock's Downloads stack
/// and shows a toast. One shared instance handles every concurrent download.
final class DownloadHandler: NSObject, WKDownloadDelegate {
    /// Shown a toast when a download finishes. Set by the controller.
    var onFinished: ((URL) -> Void)?
    var onFailed: ((String) -> Void)?

    private var destinations: [WKDownload: URL] = [:]

    private var downloadsDir: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
    }

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let dir = downloadsDir
        // Sanitise the server-supplied name so a download can't escape ~/Downloads.
        var name = (suggestedFilename as NSString).lastPathComponent
            .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        if name.isEmpty || name == "." || name == ".." { name = "download" }
        var url = dir.appendingPathComponent(name)
        // Avoid clobbering an existing file: "file.zip" → "file 2.zip", …
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            let fname = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            url = dir.appendingPathComponent(fname)
            n += 1
        }
        destinations[download] = url
        completionHandler(url)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let url = destinations.removeValue(forKey: download) else { return }
        // Make the Dock's Downloads stack bounce, exactly like Safari/Chrome.
        DistributedNotificationCenter.default().post(
            name: NSNotification.Name("com.apple.DownloadFileFinished"), object: url.path)
        DispatchQueue.main.async { [weak self] in self?.onFinished?(url) }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        destinations.removeValue(forKey: download)
        DispatchQueue.main.async { [weak self] in self?.onFailed?(error.localizedDescription) }
    }
}

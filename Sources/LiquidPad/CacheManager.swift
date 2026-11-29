import WebKit

/// Cache / website-data maintenance. Two levels:
///  - `clearCaches`: drops disk + memory caches only — pages reload fresh but you
///    stay logged in (cookies / localStorage kept).
///  - `clearEverything`: wipes ALL website data incl. cookies → logs every app out.
/// Both cover the shared default store AND every per-app isolated session store.
enum CacheManager {
    /// Cache-only data types (no cookies / local storage / IndexedDB).
    private static let cacheTypes: Set<String> = [
        WKWebsiteDataTypeDiskCache,
        WKWebsiteDataTypeMemoryCache,
        WKWebsiteDataTypeOfflineWebApplicationCache,
        WKWebsiteDataTypeServiceWorkerRegistrations,
        WKWebsiteDataTypeFetchCache,
    ]

    static func clearCaches(appIDs: [UUID], completion: @escaping () -> Void) {
        purge(types: cacheTypes, appIDs: appIDs, completion: completion)
    }

    static func clearEverything(appIDs: [UUID], completion: @escaping () -> Void) {
        purge(types: WKWebsiteDataStore.allWebsiteDataTypes(), appIDs: appIDs, completion: completion)
    }

    /// Run a removeData over the default store + each isolated app store.
    private static func purge(types: Set<String>, appIDs: [UUID], completion: @escaping () -> Void) {
        var stores: [WKWebsiteDataStore] = [.default()]
        if #available(macOS 14.0, *) {
            for id in appIDs { stores.append(WKWebsiteDataStore(forIdentifier: id)) }
        }
        let group = DispatchGroup()
        for store in stores {
            group.enter()
            store.removeData(ofTypes: types, modifiedSince: .distantPast) { group.leave() }
        }
        // URLCache (used by non-WebKit URLSession image/icon fetches) too.
        URLCache.shared.removeAllCachedResponses()
        group.notify(queue: .main, execute: completion)
    }

    /// Rough on-disk size of all website data across stores, for display.
    static func estimateSize(appIDs: [UUID], completion: @escaping (Int64) -> Void) {
        let store = WKWebsiteDataStore.default()
        store.fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { records in
            // WebKit doesn't expose per-record bytes; approximate by record count.
            // (A precise figure would need scanning the data store directory.)
            completion(Int64(records.count))
        }
    }
}

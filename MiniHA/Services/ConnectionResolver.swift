import Foundation

/// Picks the base URL to use — local when reachable, remote as fallback.
enum ConnectionResolver {
    static func resolveBaseURL(_ connection: HAConnection) async -> URL? {
        switch connection.urlPreference {
        case .local:
            return connection.localURL ?? connection.remoteURL
        case .remote:
            return connection.remoteURL ?? connection.localURL
        case .auto:
            if let local = connection.localURL {
                if await isReachable(local) { return local }
                return connection.remoteURL ?? local
            }
            return connection.remoteURL
        }
    }

    static func isReachable(_ base: URL) async -> Bool {
        var request = URLRequest(url: base.appendingPathComponent("manifest.json"))
        request.timeoutInterval = 3
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return false }
            return http.statusCode < 500
        } catch {
            return false
        }
    }
}

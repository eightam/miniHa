import Foundation

/// The full configuration of a Home Assistant connection, as delivered by a
/// setup QR code or a `miniha://` link.
struct HAConnection: Codable, Equatable {
    enum URLPreference: String, Codable {
        case auto, local, remote
    }

    var name: String
    var localURL: URL?
    var remoteURL: URL?

    /// Long-lived access token ("API key"). Preferred authentication method.
    var token: String?

    /// Username/password credentials, used to run the Home Assistant login
    /// flow when no long-lived token is provided.
    var username: String?
    var password: String?

    /// Path of the dashboard to show, e.g. "/lovelace/home". Empty means the
    /// server-side default dashboard.
    var dashboardPath: String
    var hideHeader: Bool
    var hideSidebar: Bool
    var minimalTheme: Bool
    var urlPreference: URLPreference

    /// Tokens obtained through the username/password login flow.
    var accessToken: String?
    var refreshToken: String?
    var accessTokenExpiry: Date?

    var hasURL: Bool { localURL != nil || remoteURL != nil }
    var hasCredentials: Bool { token != nil || (username != nil && password != nil) }
}

enum SetupError: LocalizedError {
    case invalidPayload
    case missingURL
    case missingCredentials

    var errorDescription: String? {
        switch self {
        case .invalidPayload:
            return "This is not a valid miniHA setup code or link."
        case .missingURL:
            return "The setup code does not contain a Home Assistant URL."
        case .missingCredentials:
            return "The setup code does not contain credentials (token or username/password)."
        }
    }
}

extension HAConnection {
    /// Parses a setup payload. Accepts either a `miniha://setup?c=<base64url>`
    /// link or the raw JSON object itself (both work as QR content).
    static func parse(_ raw: String) throws -> HAConnection {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        let jsonString: String
        if trimmed.lowercased().hasPrefix("miniha://") {
            guard let components = URLComponents(string: trimmed),
                  let encoded = components.queryItems?.first(where: { $0.name == "c" })?.value,
                  let data = Data(base64URLEncoded: encoded),
                  let decoded = String(data: data, encoding: .utf8) else {
                throw SetupError.invalidPayload
            }
            jsonString = decoded
        } else if trimmed.hasPrefix("{") {
            jsonString = trimmed
        } else {
            throw SetupError.invalidPayload
        }

        guard let data = jsonString.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw SetupError.invalidPayload
        }

        func string(_ keys: String...) -> String? {
            for key in keys {
                if let value = object[key] as? String {
                    let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !cleaned.isEmpty { return cleaned }
                }
            }
            return nil
        }
        func bool(_ key: String, default defaultValue: Bool) -> Bool {
            (object[key] as? Bool) ?? defaultValue
        }

        let localURL = string("local", "local_url").flatMap(normalizeURL)
        let remoteURL = string("remote", "remote_url").flatMap(normalizeURL)
        guard localURL != nil || remoteURL != nil else { throw SetupError.missingURL }

        let token = string("token", "api_key")
        let username = string("user", "username")
        let password = string("pass", "password")
        guard token != nil || (username != nil && password != nil) else {
            throw SetupError.missingCredentials
        }

        let preference = string("prefer").flatMap(URLPreference.init(rawValue:)) ?? .auto

        return HAConnection(
            name: string("name") ?? "Home",
            localURL: localURL,
            remoteURL: remoteURL,
            token: token,
            username: username,
            password: password,
            dashboardPath: normalizeDashboardPath(string("dashboard") ?? ""),
            hideHeader: bool("hide_header", default: false),
            hideSidebar: bool("hide_sidebar", default: true),
            minimalTheme: bool("minimal_theme", default: true),
            urlPreference: preference
        )
    }

    static func normalizeURL(_ value: String) -> URL? {
        var cleaned = value
        if !cleaned.contains("://") {
            cleaned = "http://" + cleaned
        }
        while cleaned.hasSuffix("/") { cleaned.removeLast() }
        guard let url = URL(string: cleaned),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return nil
        }
        return url
    }

    static func normalizeDashboardPath(_ value: String) -> String {
        var path = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if path.isEmpty { return "" }
        if !path.hasPrefix("/") { path = "/" + path }
        return path
    }

    /// The URL the dashboard is loaded from, for a given base URL.
    func dashboardURL(base: URL) -> URL {
        var absolute = base.absoluteString
        while absolute.hasSuffix("/") { absolute.removeLast() }
        guard !dashboardPath.isEmpty, let url = URL(string: absolute + dashboardPath) else {
            return base
        }
        return url
    }
}

extension Data {
    init?(base64URLEncoded value: String) {
        var base64 = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64.append("=") }
        self.init(base64Encoded: base64)
    }
}

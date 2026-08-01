import Foundation

enum AuthError: LocalizedError {
    case invalidResponse
    case loginFailed(String)
    case mfaRequired

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Home Assistant returned an unexpected response."
        case .loginFailed(let reason):
            return "Login failed: \(reason)"
        case .mfaRequired:
            return "This account requires multi-factor authentication. Use a long-lived access token instead."
        }
    }
}

/// Implements the Home Assistant username/password login flow
/// (POST /auth/login_flow → /auth/token) and refresh-token handling.
enum AuthService {
    /// Home Assistant requires the OAuth client_id to be a URL; by convention
    /// the instance's own base URL is used.
    static func clientID(for base: URL) -> String {
        var absolute = base.absoluteString
        while absolute.hasSuffix("/") { absolute.removeLast() }
        return absolute + "/"
    }

    static func obtainTokens(
        base: URL, username: String, password: String
    ) async throws -> (access: String, refresh: String, expiry: Date) {
        let clientId = clientID(for: base)

        let flow = try await postJSON(
            base.appendingPathComponent("auth/login_flow"),
            body: [
                "client_id": clientId,
                "handler": ["homeassistant", NSNull()],
                "redirect_uri": clientId,
            ]
        )
        guard let flowId = flow["flow_id"] as? String else {
            throw AuthError.invalidResponse
        }

        let step = try await postJSON(
            base.appendingPathComponent("auth/login_flow/\(flowId)"),
            body: [
                "client_id": clientId,
                "username": username,
                "password": password,
            ]
        )

        if let type = step["type"] as? String, type == "create_entry",
           let code = step["result"] as? String {
            let tokens = try await requestToken(base: base, parameters: [
                "grant_type": "authorization_code",
                "code": code,
                "client_id": clientId,
            ])
            guard let refresh = tokens.refresh else { throw AuthError.invalidResponse }
            return (tokens.access, refresh, tokens.expiry)
        }
        if let stepId = step["step_id"] as? String, stepId.lowercased().contains("mfa") {
            throw AuthError.mfaRequired
        }
        if let errors = step["errors"] as? [String: Any],
           let reason = errors["base"] as? String {
            throw AuthError.loginFailed(reason.replacingOccurrences(of: "_", with: " "))
        }
        throw AuthError.invalidResponse
    }

    static func refreshAccessToken(
        base: URL, refreshToken: String
    ) async throws -> (access: String, expiry: Date) {
        let tokens = try await requestToken(base: base, parameters: [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": clientID(for: base),
        ])
        return (tokens.access, tokens.expiry)
    }

    // MARK: - Helpers

    private static func requestToken(
        base: URL, parameters: [String: String]
    ) async throws -> (access: String, refresh: String?, expiry: Date) {
        var request = URLRequest(url: base.appendingPathComponent("auth/token"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncode(parameters)

        let (data, response) = try await URLSession.shared.data(for: request)
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]

        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            let reason = (object["error_description"] as? String)
                ?? (object["error"] as? String)
                ?? "HTTP \(http.statusCode)"
            throw AuthError.loginFailed(reason)
        }
        guard let access = object["access_token"] as? String else {
            throw AuthError.invalidResponse
        }
        let expiresIn = (object["expires_in"] as? Double) ?? 1800
        return (access, object["refresh_token"] as? String, Date().addingTimeInterval(expiresIn))
    }

    private static func postJSON(_ url: URL, body: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw AuthError.invalidResponse
        }
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            let reason = (object["message"] as? String) ?? "HTTP \(http.statusCode)"
            throw AuthError.loginFailed(reason)
        }
        return object
    }

    private static func formEncode(_ parameters: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return parameters
            .map { key, value in
                let encoded = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return "\(key)=\(encoded)"
            }
            .joined(separator: "&")
            .data(using: .utf8) ?? Data()
    }
}

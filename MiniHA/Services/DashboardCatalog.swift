import Foundation

/// One selectable entry in the dashboard picker.
struct DashboardOption: Identifiable, Equatable, Hashable, Sendable {
    /// Path as stored in the configuration, e.g. "/lovelace/home". Empty means
    /// the server-side default dashboard.
    let path: String
    let label: String

    var id: String { path }
}

enum DashboardCatalogError: LocalizedError {
    case unsupportedURL
    case authenticationFailed
    case timedOut
    case unexpectedResponse

    var errorDescription: String? {
        switch self {
        case .unsupportedURL:
            return "This Home Assistant URL cannot be used for a WebSocket connection."
        case .authenticationFailed:
            return "Home Assistant rejected the access token."
        case .timedOut:
            return "Home Assistant did not respond in time."
        case .unexpectedResponse:
            return "Home Assistant returned an unexpected response."
        }
    }
}

/// Lists an instance's dashboards, and the views inside them, so the settings
/// screen can offer them as a picker instead of asking for a hand-typed path.
///
/// Home Assistant exposes this only over its WebSocket API — there is no REST
/// equivalent for `lovelace/dashboards/list` — so this speaks just enough of
/// that protocol to authenticate and issue a couple of commands. The resulting
/// options mirror the ones the HACS panel builds in `miniha-qr-panel.js`, so a
/// path picked here and a path picked there mean the same thing.
enum DashboardCatalog {
    /// Sentinel selection standing for "let me type a path myself".
    static let customPath = "__custom__"

    static func load(
        base: URL, accessToken: String, timeout: TimeInterval = 12
    ) async throws -> [DashboardOption] {
        try await withThrowingTaskGroup(of: [DashboardOption].self) { group in
            group.addTask { try await fetch(base: base, accessToken: accessToken) }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw DashboardCatalogError.timedOut
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else {
                throw DashboardCatalogError.timedOut
            }
            return result
        }
    }

    /// The options to show before (or instead of) a successful lookup: the
    /// default dashboard, plus whatever is already configured so the current
    /// choice is never silently dropped.
    static func fallbackOptions(currentPath: String) -> [DashboardOption] {
        var options = [DashboardOption(path: "", label: "Default dashboard")]
        if !currentPath.isEmpty {
            options.append(DashboardOption(path: currentPath, label: currentPath))
        }
        return options
    }

    private static func fetch(base: URL, accessToken: String) async throws -> [DashboardOption] {
        let socket = try HAWebSocket(base: base)
        defer { socket.close() }

        try await socket.authenticate(accessToken: accessToken)

        var options = [DashboardOption(path: "", label: "Default dashboard")]
        let dashboards = try await socket.command(["type": "lovelace/dashboards/list"])
        for dashboard in (dashboards as? [[String: Any]]) ?? [] {
            guard let urlPath = nonEmpty(dashboard["url_path"] as? String) else { continue }
            let title = nonEmpty(dashboard["title"] as? String) ?? urlPath
            options.append(DashboardOption(path: "/" + urlPath, label: title))

            for (index, view) in (try await views(socket: socket, urlPath: urlPath)).enumerated() {
                // Views without a path of their own are addressed by index.
                let viewPath = nonEmpty(view["path"] as? String) ?? String(index)
                let viewTitle = nonEmpty(view["title"] as? String) ?? "View \(index + 1)"
                // A collapsed picker shows only the chosen row, so each view
                // carries its dashboard's name rather than relying on nesting.
                options.append(
                    DashboardOption(path: "/\(urlPath)/\(viewPath)", label: "\(title) → \(viewTitle)")
                )
            }
        }
        return options
    }

    private static func views(socket: HAWebSocket, urlPath: String) async throws -> [[String: Any]] {
        do {
            let config = try await socket.command(["type": "lovelace/config", "url_path": urlPath])
            return ((config as? [String: Any])?["views"] as? [[String: Any]]) ?? []
        } catch is DashboardCatalogError {
            // Dashboards in YAML mode, or without a stored config, answer with
            // an error. They are still selectable — just without their views.
            return []
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }
}

/// Minimal client for the Home Assistant WebSocket API: enough to authenticate
/// and run request/response commands, with no subscription support.
private final class HAWebSocket {
    private let task: URLSessionWebSocketTask
    private var nextID = 1

    init(base: URL) throws {
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased() else {
            throw DashboardCatalogError.unsupportedURL
        }
        components.scheme = scheme == "https" ? "wss" : "ws"
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        components.path = path + "/api/websocket"
        guard let url = components.url else { throw DashboardCatalogError.unsupportedURL }

        task = URLSession.shared.webSocketTask(with: url)
        task.resume()
    }

    func close() {
        task.cancel(with: .goingAway, reason: nil)
    }

    func authenticate(accessToken: String) async throws {
        let greeting = try await receive()
        guard greeting["type"] as? String == "auth_required" else {
            throw DashboardCatalogError.unexpectedResponse
        }

        try await send(["type": "auth", "access_token": accessToken])

        let verdict = try await receive()
        guard verdict["type"] as? String == "auth_ok" else {
            throw DashboardCatalogError.authenticationFailed
        }
    }

    /// Sends a command and waits for the `result` message carrying its id.
    @discardableResult
    func command(_ payload: [String: Any]) async throws -> Any? {
        let id = nextID
        nextID += 1

        var message = payload
        message["id"] = id
        try await send(message)

        while true {
            let response = try await receive()
            // Anything else on the wire (events, replies to other commands) is
            // not ours to interpret.
            guard response["id"] as? Int == id, response["type"] as? String == "result" else {
                continue
            }
            guard response["success"] as? Bool == true else {
                throw DashboardCatalogError.unexpectedResponse
            }
            return response["result"]
        }
    }

    private func send(_ payload: [String: Any]) async throws {
        let data = try JSONSerialization.data(withJSONObject: payload)
        guard let text = String(data: data, encoding: .utf8) else {
            throw DashboardCatalogError.unexpectedResponse
        }
        try await task.send(.string(text))
    }

    private func receive() async throws -> [String: Any] {
        let json: Data
        switch try await task.receive() {
        case .string(let text):
            json = Data(text.utf8)
        case .data(let data):
            json = data
        @unknown default:
            throw DashboardCatalogError.unexpectedResponse
        }
        guard let object = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] else {
            throw DashboardCatalogError.unexpectedResponse
        }
        return object
    }
}

import Foundation

/// Builds the JavaScript injected into the Home Assistant frontend:
/// authentication tokens, the minimal flat theme, and header/sidebar hiding.
enum WebViewScripts {
    // MARK: - Token injection

    /// Seeds the frontend's `hassTokens` localStorage entry so the dashboard
    /// loads without showing a login screen. Must run at document start.
    static func tokenInjection(base: URL, connection: HAConnection) -> String? {
        guard let origin = origin(of: base) else { return nil }

        var hassUrl = base.absoluteString
        while hassUrl.hasSuffix("/") { hassUrl.removeLast() }

        var tokens: [String: Any] = [
            "token_type": "Bearer",
            "hassUrl": hassUrl
        ]
        if let token = connection.token {
            // Long-lived access tokens are valid for 10 years; a far-future
            // "expires" keeps the frontend from ever attempting a refresh.
            tokens["access_token"] = token
            tokens["expires_in"] = 1800
            tokens["expires"] = 4102444800000.0
            tokens["clientId"] = NSNull()
            tokens["refresh_token"] = NSNull()
        } else if let access = connection.accessToken {
            tokens["access_token"] = access
            tokens["refresh_token"] = connection.refreshToken ?? NSNull()
            tokens["clientId"] = AuthService.clientID(for: base)
            tokens["expires_in"] = 1800
            let expiry = connection.accessTokenExpiry ?? Date().addingTimeInterval(1800)
            tokens["expires"] = expiry.timeIntervalSince1970 * 1000
        } else {
            return nil
        }

        guard let data = try? JSONSerialization.data(withJSONObject: tokens),
              let json = String(data: data, encoding: .utf8) else {
            return nil
        }

        return tokenTemplate
            .replacingOccurrences(of: "__TOKENS__", with: json)
            .replacingOccurrences(of: "__ORIGIN__", with: jsString(origin))
    }

    private static let tokenTemplate = #"""
    (function () {
      try {
        var tokens = __TOKENS__;
        if (window.location.origin !== __ORIGIN__) { return; }
        var stored = null;
        try { stored = JSON.parse(window.localStorage.getItem("hassTokens")); } catch (e) {}
        if (!stored || stored.access_token !== tokens.access_token) {
          window.localStorage.setItem("hassTokens", JSON.stringify(tokens));
        }
      } catch (e) {}
    })();
    """#

    // MARK: - Styling / chrome hiding

    static func styling(connection: HAConnection) -> String {
        stylingTemplate
            .replacingOccurrences(of: "__CSS__", with: connection.minimalTheme ? jsString(minimalCSS) : "\"\"")
            .replacingOccurrences(of: "__HIDE_HEADER__", with: connection.hideHeader ? "true" : "false")
            .replacingOccurrences(of: "__HIDE_SIDEBAR__", with: connection.hideSidebar ? "true" : "false")
    }

    /// A flat, minimal look for both light and dark mode. Custom properties
    /// inherit through shadow roots, and `!important` outranks the inline
    /// styles Home Assistant themes apply.
    private static let minimalCSS = """
    :root {
      --ha-card-border-radius: 16px !important;
      --ha-card-box-shadow: none !important;
      --ha-card-border-width: 0px !important;
    }
    @media (prefers-color-scheme: light) {
      :root {
        --primary-background-color: #f2f2f7 !important;
        --secondary-background-color: #f2f2f7 !important;
        --card-background-color: #ffffff !important;
        --primary-text-color: #1c1c1e !important;
        --secondary-text-color: #6e6e73 !important;
        --divider-color: rgba(0, 0, 0, 0.07) !important;
      }
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --primary-background-color: #000000 !important;
        --secondary-background-color: #000000 !important;
        --card-background-color: #1c1c1e !important;
        --primary-text-color: #f2f2f7 !important;
        --secondary-text-color: #98989e !important;
        --divider-color: rgba(255, 255, 255, 0.08) !important;
      }
    }
    """

    /// Hiding the header/sidebar has to pierce the frontend's shadow DOM, so
    /// it is done with best-effort element lookups, retried until they exist.
    private static let stylingTemplate = #"""
    (function () {
      var css = __CSS__;
      if (css) {
        var style = document.createElement("style");
        style.textContent = css;
        (document.head || document.documentElement).appendChild(style);
      }
      var hideHeader = __HIDE_HEADER__;
      var hideSidebar = __HIDE_SIDEBAR__;
      if (!hideHeader && !hideSidebar) { return; }
      function apply() {
        var done = true;
        try {
          var ha = document.querySelector("home-assistant");
          var main = ha && ha.shadowRoot && ha.shadowRoot.querySelector("home-assistant-main");
          if (!main || !main.shadowRoot) { return false; }
          var root = main.shadowRoot;
          if (hideSidebar) {
            var drawer = root.querySelector("ha-drawer");
            if (drawer) {
              drawer.style.setProperty("--mdc-drawer-width", "0px");
              var sidebar = drawer.querySelector("ha-sidebar");
              if (sidebar) { sidebar.style.display = "none"; } else { done = false; }
            } else { done = false; }
          }
          if (hideHeader) {
            var resolver = root.querySelector("partial-panel-resolver");
            var panel = resolver && resolver.querySelector("ha-panel-lovelace");
            var huiRoot = panel && panel.shadowRoot && panel.shadowRoot.querySelector("hui-root");
            if (huiRoot && huiRoot.shadowRoot) {
              var header = huiRoot.shadowRoot.querySelector(".header");
              if (header) { header.style.display = "none"; }
              var view = huiRoot.shadowRoot.querySelector("#view");
              if (view) {
                view.style.minHeight = "100vh";
                view.style.paddingTop = "env(safe-area-inset-top)";
              }
              if (!header && !view) { done = false; }
            } else { done = false; }
          }
        } catch (e) { return false; }
        return done;
      }
      var attempts = 0;
      var timer = setInterval(function () {
        attempts += 1;
        if (apply() || attempts > 40) { clearInterval(timer); }
      }, 500);
    })();
    """#

    // MARK: - Helpers

    private static func origin(of url: URL) -> String? {
        // Must match `window.location.origin` exactly, which is lowercased.
        guard let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased() else { return nil }
        if let port = url.port {
            let isDefault = (scheme == "http" && port == 80) || (scheme == "https" && port == 443)
            if !isDefault { return "\(scheme)://\(host):\(port)" }
        }
        return "\(scheme)://\(host)"
    }

    private static func jsString(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        return "\"\(escaped)\""
    }
}

import SwiftUI

struct DashboardContainerView: View {
    let connection: HAConnection

    @EnvironmentObject private var store: ConfigStore
    @State private var phase: Phase = .connecting
    @State private var showSettings = false

    private enum Phase: Equatable {
        case connecting
        case ready(WebViewRequest)
        case failed(String)
    }

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            switch phase {
            case .connecting:
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Connecting…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            case .failed(let message):
                VStack(spacing: 16) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(.secondary)
                    Text(message)
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 32)
                    Button("Try Again") {
                        Task { await connect() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            case .ready(let request):
                DashboardWebView(request: request) { message in
                    phase = .failed(message)
                }
                .ignoresSafeArea()
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .opacity(0.55)
            .padding(.trailing, 16)
            .padding(.bottom, 8)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(connection: connection)
        }
        .task(id: connection) {
            await connect()
        }
    }

    private func connect() async {
        phase = .connecting
        guard connection.hasURL, connection.hasCredentials else {
            phase = .failed("The stored configuration is incomplete. Scan a new setup code.")
            return
        }
        guard let base = await ConnectionResolver.resolveBaseURL(connection) else {
            phase = .failed("No Home Assistant URL is configured.")
            return
        }
        do {
            let prepared = try await ensureAuth(base: base)
            guard let tokenScript = WebViewScripts.tokenInjection(base: base, connection: prepared) else {
                phase = .failed("Could not prepare authentication for the dashboard.")
                return
            }
            let request = WebViewRequest(
                url: prepared.dashboardURL(base: base),
                startScripts: [tokenScript],
                endScripts: [WebViewScripts.styling(connection: prepared)]
            )
            phase = .ready(request)
        } catch {
            // A config change cancels this task and starts a fresh connect;
            // don't surface that as an error.
            if error is CancellationError || (error as? URLError)?.code == .cancelled { return }
            phase = .failed(error.localizedDescription)
        }
    }

    /// Makes sure a usable access token exists. Long-lived tokens pass
    /// through; username/password credentials go through the login flow once
    /// and are refreshed when close to expiry.
    private func ensureAuth(base: URL) async throws -> HAConnection {
        var updated = connection
        if updated.token != nil { return updated }

        if let expiry = updated.accessTokenExpiry, updated.accessToken != nil,
           expiry > Date().addingTimeInterval(300) {
            return updated
        }

        if let refresh = updated.refreshToken {
            do {
                let result = try await AuthService.refreshAccessToken(base: base, refreshToken: refresh)
                updated.accessToken = result.access
                updated.accessTokenExpiry = result.expiry
                store.save(updated)
                return updated
            } catch {
                // Refresh token revoked or invalid — fall back to a full login.
            }
        }

        guard let username = updated.username, let password = updated.password else {
            throw SetupError.missingCredentials
        }
        let result = try await AuthService.obtainTokens(base: base, username: username, password: password)
        updated.accessToken = result.access
        updated.refreshToken = result.refresh
        updated.accessTokenExpiry = result.expiry
        store.save(updated)
        return updated
    }
}

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: ConfigStore
    @Environment(\.dismiss) private var dismiss

    /// Picker selection: an option's path, or `DashboardCatalog.customPath`
    /// when the path is being typed by hand.
    @State private var selection: String
    @State private var customPath: String
    @State private var options: [DashboardOption]
    @State private var catalogState: CatalogState = .loading

    @State private var urlPreference: HAConnection.URLPreference
    @State private var hideHeader: Bool
    @State private var hideSidebar: Bool
    @State private var minimalTheme: Bool
    @State private var showScanner = false
    @State private var confirmRemove = false

    private let connection: HAConnection

    private enum CatalogState: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    init(connection: HAConnection) {
        self.connection = connection
        _selection = State(initialValue: connection.dashboardPath)
        _customPath = State(initialValue: connection.dashboardPath)
        _options = State(
            initialValue: DashboardCatalog.fallbackOptions(currentPath: connection.dashboardPath)
        )
        _urlPreference = State(initialValue: connection.urlPreference)
        _hideHeader = State(initialValue: connection.hideHeader)
        _hideSidebar = State(initialValue: connection.hideSidebar)
        _minimalTheme = State(initialValue: connection.minimalTheme)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Connection") {
                    LabeledContent("Name", value: connection.name)
                    if let local = connection.localURL {
                        LabeledContent("Local", value: local.absoluteString)
                    }
                    if let remote = connection.remoteURL {
                        LabeledContent("Remote", value: remote.absoluteString)
                    }
                    LabeledContent(
                        "Authentication",
                        value: connection.token != nil ? "Access token" : "Username / password"
                    )
                    Picker("Use", selection: $urlPreference) {
                        Text("Automatic").tag(HAConnection.URLPreference.auto)
                        Text("Local").tag(HAConnection.URLPreference.local)
                        Text("Remote").tag(HAConnection.URLPreference.remote)
                    }
                }

                Section {
                    if catalogState == .loading {
                        LabeledContent("Show") {
                            ProgressView()
                        }
                    } else {
                        Picker("Show", selection: $selection) {
                            ForEach(options) { option in
                                Text(option.label).tag(option.path)
                            }
                            Text("Other — enter a path…").tag(DashboardCatalog.customPath)
                        }
                    }

                    if selection == DashboardCatalog.customPath {
                        TextField("/lovelace/home", text: $customPath)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                    }

                    if case .failed = catalogState {
                        Button("Reload Dashboards") {
                            Task { await loadCatalog() }
                        }
                    }

                    Toggle("Hide Header", isOn: $hideHeader)
                    Toggle("Hide Sidebar", isOn: $hideSidebar)
                    Toggle("Minimal Theme", isOn: $minimalTheme)
                } header: {
                    Text("Dashboard")
                } footer: {
                    Text(dashboardFooter)
                }

                Section {
                    Button {
                        showScanner = true
                    } label: {
                        Label("Scan New Setup Code", systemImage: "qrcode.viewfinder")
                    }
                    Button(role: .destructive) {
                        confirmRemove = true
                    } label: {
                        Label("Remove Configuration", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        apply()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .task {
                await loadCatalog()
            }
            .sheet(isPresented: $showScanner) {
                ScannerSheet { code in
                    showScanner = false
                    store.handlePayload(code)
                    dismiss()
                }
            }
            .confirmationDialog(
                "Remove this configuration? You will need to scan a setup code again.",
                isPresented: $confirmRemove,
                titleVisibility: .visible
            ) {
                Button("Remove", role: .destructive) {
                    store.clear()
                    dismiss()
                }
            }
        }
    }

    private var dashboardFooter: String {
        switch catalogState {
        case .loading:
            return "Loading the dashboards from Home Assistant…"
        case .loaded:
            return """
                Pick a dashboard or one of its views. Choose “Other” to enter a \
                path such as /lovelace/home by hand.
                """
        case .failed(let message):
            return """
                Could not load the dashboards: \(message)

                Enter the path by hand, e.g. /lovelace/home, or leave it empty \
                for the default dashboard.
                """
        }
    }

    /// Asks Home Assistant which dashboards exist. On failure the picker falls
    /// back to hand-entered paths, so settings stay usable offline.
    private func loadCatalog() async {
        catalogState = .loading
        guard let base = await ConnectionResolver.resolveBaseURL(connection) else {
            catalogState = .failed("No Home Assistant URL is configured.")
            selectCustomIfNeeded()
            return
        }
        do {
            let prepared = try await store.ensureAccessToken(for: connection, base: base)
            guard let token = prepared.bearerToken else {
                throw SetupError.missingCredentials
            }
            let loaded = try await DashboardCatalog.load(base: base, accessToken: token)
            options = loaded
            // A path that is no longer offered — a deleted dashboard, or one
            // pointing somewhere the list does not cover — stays editable
            // rather than being silently reset.
            if loaded.contains(where: { $0.path == connection.dashboardPath }) {
                selection = connection.dashboardPath
            } else {
                selectCustomIfNeeded()
            }
            catalogState = .loaded
        } catch {
            if error is CancellationError { return }
            selectCustomIfNeeded()
            catalogState = .failed(error.localizedDescription)
        }
    }

    private func selectCustomIfNeeded() {
        guard !connection.dashboardPath.isEmpty else { return }
        selection = DashboardCatalog.customPath
        customPath = connection.dashboardPath
    }

    private func apply() {
        let chosen = selection == DashboardCatalog.customPath ? customPath : selection
        store.update { config in
            config.dashboardPath = HAConnection.normalizeDashboardPath(chosen)
            config.urlPreference = urlPreference
            config.hideHeader = hideHeader
            config.hideSidebar = hideSidebar
            config.minimalTheme = minimalTheme
        }
    }
}

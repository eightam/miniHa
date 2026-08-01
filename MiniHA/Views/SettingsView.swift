import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: ConfigStore
    @Environment(\.dismiss) private var dismiss

    @State private var dashboardPath: String
    @State private var urlPreference: HAConnection.URLPreference
    @State private var hideHeader: Bool
    @State private var hideSidebar: Bool
    @State private var minimalTheme: Bool
    @State private var showScanner = false
    @State private var confirmRemove = false

    private let connection: HAConnection

    init(connection: HAConnection) {
        self.connection = connection
        _dashboardPath = State(initialValue: connection.dashboardPath)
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
                    TextField("/lovelace/home", text: $dashboardPath)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Toggle("Hide Header", isOn: $hideHeader)
                    Toggle("Hide Sidebar", isOn: $hideSidebar)
                    Toggle("Minimal Theme", isOn: $minimalTheme)
                } header: {
                    Text("Dashboard")
                } footer: {
                    Text("The dashboard path, e.g. /lovelace/home. Leave empty for the default dashboard.")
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

    private func apply() {
        store.update { config in
            config.dashboardPath = HAConnection.normalizeDashboardPath(dashboardPath)
            config.urlPreference = urlPreference
            config.hideHeader = hideHeader
            config.hideSidebar = hideSidebar
            config.minimalTheme = minimalTheme
        }
    }
}

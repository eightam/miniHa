import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: ConfigStore

    var body: some View {
        ZStack {
            if let connection = store.connection {
                DashboardContainerView(connection: connection)
            } else {
                SetupView()
            }

            if let payload = store.pendingEncrypted {
                PassphraseView(payload: payload)
                    .transition(.opacity)
            }
        }
        .animation(.default, value: store.connection == nil)
        .animation(.default, value: store.pendingEncrypted)
        .alert("Setup Failed", isPresented: errorBinding) {
            Button("OK") { store.setupError = nil }
        } message: {
            Text(store.setupError ?? "")
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { store.setupError != nil },
            set: { if !$0 { store.setupError = nil } }
        )
    }
}

/// Modal overlay asking for the passphrase of an encrypted setup code.
/// Deliberately not a sheet: it can appear while other sheets are dismissing
/// (e.g. right after scanning from the settings screen).
private struct PassphraseView: View {
    let payload: EncryptedSetupPayload

    @EnvironmentObject private var store: ConfigStore
    @State private var passphrase = ""
    @State private var errorMessage: String?
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(Color.accentColor)
                Text("Encrypted Setup Code")
                    .font(.headline)
                Text("Enter the passphrase you received together with this code.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                SecureField("Passphrase", text: $passphrase)
                    .textFieldStyle(.roundedBorder)
                    .focused($focused)
                    .submitLabel(.go)
                    .onSubmit(unlock)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }

                HStack(spacing: 12) {
                    Button("Cancel", role: .cancel) {
                        store.cancelPendingDecryption()
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)

                    Button("Unlock", action: unlock)
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        .disabled(passphrase.isEmpty)
                }
            }
            .padding(24)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 20))
            .padding(32)
        }
        .onAppear { focused = true }
    }

    private func unlock() {
        guard !passphrase.isEmpty else { return }
        do {
            try store.applyEncrypted(payload, passphrase: passphrase)
        } catch {
            errorMessage = error.localizedDescription
            passphrase = ""
        }
    }
}

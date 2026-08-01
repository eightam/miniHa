import SwiftUI

struct SetupView: View {
    @EnvironmentObject private var store: ConfigStore
    @State private var showScanner = false

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "house.fill")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(Color.accentColor)
            Text("miniHA")
                .font(.largeTitle.weight(.semibold))
            Text("Scan the setup QR code generated for your Home Assistant to get started.")
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
            Spacer()
            Button {
                showScanner = true
            } label: {
                Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button("Paste Setup Link") {
                pasteLink()
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(24)
        .sheet(isPresented: $showScanner) {
            ScannerSheet { code in
                showScanner = false
                store.handlePayload(code)
            }
        }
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

    private func pasteLink() {
        guard let text = UIPasteboard.general.string,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            store.setupError = "The clipboard does not contain a setup link."
            return
        }
        store.handlePayload(text)
    }
}

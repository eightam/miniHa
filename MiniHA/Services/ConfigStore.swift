import Foundation

@MainActor
final class ConfigStore: ObservableObject {
    @Published private(set) var connection: HAConnection?
    @Published var setupError: String?

    /// An encrypted setup payload waiting for its passphrase.
    @Published private(set) var pendingEncrypted: EncryptedSetupPayload?

    private let account = "connection"

    private var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    init() {
        if let data = Keychain.load(account: account),
           let stored = try? decoder.decode(HAConnection.self, from: data) {
            connection = stored
        }
    }

    func save(_ connection: HAConnection) {
        self.connection = connection
        if let data = try? encoder.encode(connection) {
            Keychain.save(data, account: account)
        }
    }

    func update(_ mutate: (inout HAConnection) -> Void) {
        guard var connection else { return }
        mutate(&connection)
        save(connection)
    }

    func clear() {
        connection = nil
        Keychain.delete(account: account)
    }

    /// Applies a setup payload from a scanned QR code or a miniha:// link.
    /// Encrypted payloads are parked in `pendingEncrypted` until the user
    /// supplies the passphrase via `applyEncrypted`.
    func handlePayload(_ raw: String) {
        do {
            switch try HAConnection.parsePayload(raw) {
            case .connection(let parsed):
                save(parsed)
                setupError = nil
            case .encrypted(let payload):
                pendingEncrypted = payload
            }
        } catch {
            setupError = error.localizedDescription
        }
    }

    /// Decrypts and applies the pending payload. Throws (leaving the payload
    /// pending) when the passphrase is wrong, so the user can retry.
    func applyEncrypted(_ payload: EncryptedSetupPayload, passphrase: String) throws {
        let parsed = try SetupCrypto.decrypt(payload, passphrase: passphrase)
        pendingEncrypted = nil
        save(parsed)
        setupError = nil
    }

    func cancelPendingDecryption() {
        pendingEncrypted = nil
    }
}

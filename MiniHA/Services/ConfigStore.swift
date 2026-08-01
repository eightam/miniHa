import Foundation

@MainActor
final class ConfigStore: ObservableObject {
    @Published private(set) var connection: HAConnection?
    @Published var setupError: String?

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
    func handlePayload(_ raw: String) {
        do {
            let parsed = try HAConnection.parse(raw)
            save(parsed)
            setupError = nil
        } catch {
            setupError = error.localizedDescription
        }
    }
}

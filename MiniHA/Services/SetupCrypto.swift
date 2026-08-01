import CommonCrypto
import CryptoKit
import Foundation

/// Decrypts encrypted setup payloads produced by the QR generator:
/// AES-256-GCM, key derived from a passphrase with PBKDF2-SHA256.
enum SetupCrypto {
    static func decrypt(_ payload: EncryptedSetupPayload, passphrase: String) throws -> HAConnection {
        let key = try deriveKey(
            passphrase: passphrase,
            salt: payload.salt,
            iterations: payload.iterations
        )
        guard let sealed = try? AES.GCM.SealedBox(combined: payload.iv + payload.data),
              let plaintext = try? AES.GCM.open(sealed, using: key),
              let json = String(data: plaintext, encoding: .utf8) else {
            throw SetupError.wrongPassphrase
        }
        guard case .connection(let connection) = try HAConnection.parsePayload(json) else {
            throw SetupError.invalidPayload
        }
        return connection
    }

    private static func deriveKey(passphrase: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        var derived = [UInt8](repeating: 0, count: 32)
        let status = salt.withUnsafeBytes { saltBytes in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                passphrase,
                passphrase.utf8.count,
                saltBytes.bindMemory(to: UInt8.self).baseAddress,
                salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                UInt32(iterations),
                &derived,
                derived.count
            )
        }
        guard status == Int32(kCCSuccess) else {
            throw SetupError.unsupportedEncryption
        }
        return SymmetricKey(data: Data(derived))
    }
}

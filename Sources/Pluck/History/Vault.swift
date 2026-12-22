import CryptoKit
import Foundation
import Security

/// Locks history with a key only this Mac has. There is nothing to set up: the key is made the first time it is needed and
/// kept in the login keychain, which opens when the person logs in.
enum Vault {
    private static let mark = Data("PLK1".utf8)

    static func seal(_ data: Data, _ key: SymmetricKey) throws -> Data {
        mark + (try AES.GCM.seal(data, using: key, authenticating: mark)).combined!
    }

    static func open(_ data: Data, _ key: SymmetricKey) throws -> Data {
        guard data.starts(with: mark) else { throw CryptoKitError.incorrectParameterSize }
        return try AES.GCM.open(AES.GCM.SealedBox(combined: data.dropFirst(mark.count)), using: key, authenticating: mark)
    }

    /// Nil while the keychain is locked or says no. Takes about a tenth of a second, so it is asked once, off the main thread.
    static func key() -> SymmetricKey? {
        switch keeper("key") {
        case .done(let data) where data.count == 32: return SymmetricKey(data: data)
        case .refused: return nil
        default: return ownKey()
        }
    }

    /// Throws the key away. Whatever it locked can never be read again.
    static func forget() {
        if case .done = keeper("forget") { return }
        SecItemDelete(item as CFDictionary)
    }

    // MARK: The keeper

    private enum Answer { case done(Data), refused, absent }

    /// See Sources/Keeper: a service that stays the same from version to version, so an update keeps its access to the key.
    private static func keeper(_ request: String) -> Answer {
        let name = "\(Bundle.main.bundleIdentifier ?? "").keeper"
        guard FileManager.default.fileExists(atPath: Bundle.main.bundleURL.appendingPathComponent("Contents/XPCServices/\(name).xpc").path) else { return .absent }
        for _ in 1...2 {
            let connection = xpc_connection_create(name, nil)
            xpc_connection_set_event_handler(connection) { _ in }
            xpc_connection_resume(connection)
            defer { xpc_connection_cancel(connection) }
            let message = xpc_dictionary_create(nil, nil, 0)
            xpc_dictionary_set_string(message, "ask", request)
            let reply = xpc_connection_send_message_with_reply_sync(connection, message)
            // It may only have been interrupted, so ask once more.
            guard xpc_get_type(reply) == XPC_TYPE_DICTIONARY else { continue }
            var length = 0
            if let bytes = xpc_dictionary_get_data(reply, "key", &length) { return .done(Data(bytes: bytes, count: length)) }
            return xpc_dictionary_get_bool(reply, "done") ? .done(Data()) : .refused
        }
        // The service is there and won't talk. Saving pauses: making a second key here would orphan the first one's history.
        return .refused
    }

    // MARK: Without the keeper

    /// Copies built and signed by someone else are strangers to the keeper, and keep a key of their own.
    private static let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "\(Bundle.main.bundleIdentifier ?? "app.pluck").history.own", kSecAttrAccount: "key"]

    private static func ownKey() -> SymmetricKey? {
        quietly {
            var query = item, found: CFTypeRef?
            query[kSecReturnData] = true
            switch SecItemCopyMatching(query as CFDictionary, &found) {
            case errSecSuccess: return (found as? Data).map { SymmetricKey(data: $0) }
            case errSecItemNotFound:
                let key = SymmetricKey(size: .bits256)
                var new = item
                new[kSecValueData] = key.withUnsafeBytes { Data($0) }
                new[kSecAttrLabel] = "Pluck history"
                new[kSecAttrSynchronizable] = false
                return SecItemAdd(new as CFDictionary, nil) == errSecSuccess ? key : nil
            default: return nil
            }
        }
    }

    /// The keychain may refuse, but never puts a question on the screen in the middle of someone's work.
    private static func quietly<T>(_ body: () -> T) -> T {
        typealias Allow = @convention(c) (DarwinBoolean) -> OSStatus
        if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "SecKeychainSetUserInteractionAllowed") { _ = unsafeBitCast(symbol, to: Allow.self)(false) }
        return body()
    }
}

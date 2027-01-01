import Foundation
import LocalAuthentication
import Security

/// The key that opens the PIN stored on a PC. It is only on this phone, and iOS gives it out only after Face ID or the passcode.
enum Vault {
    private static func place(_ pc: String) -> [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "app.nubi.unlock", kSecAttrAccount: pc] }

    static func has(_ pc: String) -> Bool {
        let context = LAContext()
        context.interactionNotAllowed = true
        let result = SecItemCopyMatching(place(pc).merging([kSecUseAuthenticationContext: context]) { $1 } as CFDictionary, nil)
        return result == errSecSuccess || result == errSecInteractionNotAllowed
    }

    static func make(_ pc: String) throws -> Data {
        var key = Data(count: 32)
        guard key.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }) == errSecSuccess,
              let rule = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil) else { throw Refused(why: "The phone could not make a key") }
        drop(pc)
        guard SecItemAdd(place(pc).merging([kSecValueData: key, kSecAttrAccessControl: rule]) { $1 } as CFDictionary, nil) == errSecSuccess else { throw Refused(why: "The phone could not store the key. It needs a passcode.") }
        return key
    }

    /// Asks for Face ID. Not on the main thread: it waits for the person.
    static func open(_ pc: String, why: String) async -> Data? {
        await Task.detached {
            let context = LAContext()
            context.localizedReason = why
            var found: CFTypeRef?
            let query = place(pc).merging([kSecReturnData: true, kSecUseAuthenticationContext: context]) { $1 }
            return SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess ? found as? Data : nil
        }.value
    }

    static func drop(_ pc: String) { SecItemDelete(place(pc) as CFDictionary) }
}

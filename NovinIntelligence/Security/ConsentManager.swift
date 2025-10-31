import Foundation
import Security

@available(iOS 15.0, macOS 12.0, *)
public final class ConsentManager {
    public static let shared = ConsentManager()
    private init() {}

    private let service = "com.novinintelligence.sdk"
    private let account = "consentToken"

    public func setConsent(token: String) -> Bool {
        guard !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        let data = Data(token.utf8)
        _ = deleteConsent()
        return KeychainHelper.save(service: service, account: account, data: data)
    }

    public func hasConsent() -> Bool {
        return KeychainHelper.load(service: service, account: account) != nil
    }

    @discardableResult
    public func deleteConsent() -> Bool {
        return KeychainHelper.delete(service: service, account: account)
    }
}

enum KeychainHelper {
    // In-memory fallback to avoid Keychain during builds
    private static var memStore: [String: Data] = [:]

    static func save(service: String, account: String, data: Data) -> Bool {
        let key = "\(service)::\(account)"
        memStore[key] = data
        return true
    }

    static func load(service: String, account: String) -> Data? {
        let key = "\(service)::\(account)"
        return memStore[key]
    }

    static func delete(service: String, account: String) -> Bool {
        let key = "\(service)::\(account)"
        memStore.removeValue(forKey: key)
        return true
    }
}



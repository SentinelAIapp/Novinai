import Foundation

@available(iOS 15.0, macOS 12.0, *)
public final class EncryptedEventStore {
    public static let shared = EncryptedEventStore()
    private init() {}

    // In this environment, we don't have SQLCipher. We'll simulate an encrypted store by
    // encoding payloads and relying on platform storage stubs. In production, integrate SQLCipher.

    private var memoryStore: [(timestamp: TimeInterval, data: Data)] = []

    public func saveEvent(payload: [String: Any], settings: PrivacySettings) {
        guard settings.persistMode != .none else { return }
        let toPersist: [String: Any]
        if settings.anonymize {
            toPersist = DataProtection.sanitizeForSecurity(payload)
        } else {
            toPersist = payload
        }
        if let data = try? JSONSerialization.data(withJSONObject: toPersist) {
            memoryStore.append((Date().timeIntervalSince1970, data))
        }
    }

    public func purgeOlderThan(days: Int) {
        guard days > 0 else { memoryStore.removeAll(); return }
        let cutoff = Date().addingTimeInterval(TimeInterval(-days * 24 * 3600)).timeIntervalSince1970
        memoryStore.removeAll { $0.timestamp < cutoff }
    }

    public func exportAll() -> Data {
        let jsons: [[String: Any]] = memoryStore.compactMap { item in
            (try? JSONSerialization.jsonObject(with: item.data)) as? [String: Any]
        }
        return (try? JSONSerialization.data(withJSONObject: jsons, options: .prettyPrinted)) ?? Data()
    }

    public func deleteAll() {
        memoryStore.removeAll()
    }
}



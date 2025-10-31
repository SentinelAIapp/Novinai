import Foundation

@available(iOS 15.0, macOS 12.0, *)
public struct PrivacySettings: Sendable {
    public enum PersistMode: String, Sendable { case none, minimal, full }
    public var requireConsent: Bool
    public var persistMode: PersistMode
    public var retentionDays: Int
    public var anonymize: Bool

    public init(requireConsent: Bool = true, persistMode: PersistMode = .none, retentionDays: Int = 7, anonymize: Bool = true) {
        self.requireConsent = requireConsent
        self.persistMode = persistMode
        self.retentionDays = max(0, retentionDays)
        self.anonymize = anonymize
    }
}



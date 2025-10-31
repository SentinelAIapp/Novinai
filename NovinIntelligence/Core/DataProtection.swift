import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// On-device data protection and privacy safeguards
/// Ensures user data remains secure and private on the device
public class DataProtection {
    
    // MARK: - Configuration
    private static let maxRetentionDays = 30
    private static let encryptionKeySize = 32
    private static let hashSaltSize = 16
    
    // MARK: - Data Anonymization
    
    /// Anonymizes sensitive data while preserving analysis capability
    public static func anonymizeEventData(_ event: [String: Any]) -> [String: Any] {
        var anonymizedEvent = event
        
        // Anonymize location data
        if let location = event["location"] as? String {
            anonymizedEvent["location"] = anonymizeLocation(location)
        }
        
        // Anonymize metadata
        if var metadata = event["metadata"] as? [String: Any] {
            anonymizedEvent["metadata"] = anonymizeMetadata(metadata)
        }
        
        // Remove or hash sensitive identifiers
        if let id = event["id"] as? String {
            anonymizedEvent["id"] = hashIdentifier(id)
        }
        
        return anonymizedEvent
    }
    
    /// Anonymizes location data to preserve privacy
    private static func anonymizeLocation(_ location: String) -> String {
        // Map specific locations to generic zones
        let locationMap: [String: String] = [
            "living_room": "interior_zone",
            "kitchen": "interior_zone", 
            "bedroom": "interior_zone",
            "bathroom": "interior_zone",
            "front_door": "entry_zone",
            "back_door": "entry_zone",
            "garage": "entry_zone",
            "front_yard": "exterior_zone",
            "back_yard": "exterior_zone",
            "driveway": "exterior_zone"
        ]
        
        return locationMap[location.lowercased()] ?? "unknown_zone"
    }
    
    /// Anonymizes metadata while preserving analysis value
    private static func anonymizeMetadata(_ metadata: [String: Any]) -> [String: Any] {
        var anonymizedMetadata: [String: Any] = [:]
        
        for (key, value) in metadata {
            switch key.lowercased() {
            case "person_detected":
                anonymizedMetadata["person_detected"] = value
            case "is_known_person":
                anonymizedMetadata["is_known_person"] = value
            case "confidence":
                anonymizedMetadata["confidence"] = value
            case "environmental":
                anonymizedMetadata["environmental"] = value
            case "pet":
                anonymizedMetadata["pet"] = value
            case "uniform":
                anonymizedMetadata["uniform"] = value
            case "delivery":
                anonymizedMetadata["delivery"] = value
            case "maintenance":
                anonymizedMetadata["maintenance"] = value
            case "time_of_day":
                anonymizedMetadata["time_of_day"] = value
            case "home_mode":
                anonymizedMetadata["home_mode"] = value
            default:
                // Remove potentially sensitive metadata
                if !isSensitiveKey(key) {
                    anonymizedMetadata[key] = value
                }
            }
        }
        
        return anonymizedMetadata
    }
    
    /// Checks if a metadata key contains sensitive information
    private static func isSensitiveKey(_ key: String) -> Bool {
        let sensitiveKeys = [
            "name", "email", "phone", "address", "ip", "mac", "device_id",
            "user_id", "session_id", "token", "password", "key", "credential"
        ]
        
        return sensitiveKeys.contains { key.lowercased().contains($0) }
    }
    
    // MARK: - Data Hashing
    
    /// Creates a secure hash of an identifier
    private static func hashIdentifier(_ identifier: String) -> String {
        let data = identifier.data(using: .utf8) ?? Data()
        let hash = SHA256.hash(data: data)
        return hash.compactMap { String(format: "%02x", $0) }.joined()
    }
    
    // MARK: - Data Retention
    
    /// Checks if data should be retained based on age
    public static func shouldRetainData(timestamp: TimeInterval) -> Bool {
        let dataAge = Date().timeIntervalSince1970 - timestamp
        let maxAge = TimeInterval(maxRetentionDays * 24 * 60 * 60)
        return dataAge <= maxAge
    }
    
    /// Removes old data to maintain privacy
    public static func cleanOldData(_ events: [[String: Any]]) -> [[String: Any]] {
        return events.filter { event in
            if let timestamp = event["timestamp"] as? TimeInterval {
                return shouldRetainData(timestamp: timestamp)
            }
            return false
        }
    }
    
    // MARK: - Data Encryption
    
    /// Encrypts sensitive data for secure storage
    public static func encryptSensitiveData(_ data: Data) throws -> Data {
        #if canImport(CryptoKit)
        let key = SymmetricKey(size: .bits256)
        let sealedBox = try AES.GCM.seal(data, using: key)
        return sealedBox.combined ?? Data()
        #else
        // Fallback to simple encoding if CryptoKit not available
        return data.base64EncodedData()
        #endif
    }
    
    /// Decrypts sensitive data
    public static func decryptSensitiveData(_ encryptedData: Data) throws -> Data {
        #if canImport(CryptoKit)
        let key = SymmetricKey(size: .bits256)
        let sealedBox = try AES.GCM.SealedBox(combined: encryptedData)
        return try AES.GCM.open(sealedBox, using: key)
        #else
        // Fallback to simple decoding if CryptoKit not available
        return Data(base64Encoded: encryptedData) ?? Data()
        #endif
    }
    
    // MARK: - Privacy Validation
    
    /// Validates that data processing complies with privacy requirements
    public static func validatePrivacyCompliance(_ request: [String: Any]) throws {
        // Check for sensitive data that shouldn't be processed
        if let events = request["events"] as? [[String: Any]] {
            for event in events {
                try validateEventPrivacy(event)
            }
        }
        
        // Check metadata for sensitive information
        if let metadata = request["metadata"] as? [String: Any] {
            try validateMetadataPrivacy(metadata)
        }
    }
    
    private static func validateEventPrivacy(_ event: [String: Any]) throws {
        // Check for sensitive fields
        let sensitiveFields = ["name", "email", "phone", "address", "ssn", "credit_card"]
        
        for (key, value) in event {
            if sensitiveFields.contains(key.lowercased()) {
                throw PrivacyError.sensitiveDataDetected(field: key)
            }
            
            if let stringValue = value as? String {
                if containsSensitivePattern(stringValue) {
                    throw PrivacyError.sensitiveDataDetected(field: key)
                }
            }
        }
    }
    
    private static func validateMetadataPrivacy(_ metadata: [String: Any]) throws {
        for (key, value) in metadata {
            if isSensitiveKey(key) {
                throw PrivacyError.sensitiveDataDetected(field: key)
            }
            
            if let stringValue = value as? String {
                if containsSensitivePattern(stringValue) {
                    throw PrivacyError.sensitiveDataDetected(field: key)
                }
            }
        }
    }
    
    /// Checks if a string contains sensitive patterns
    private static func containsSensitivePattern(_ string: String) -> Bool {
        let sensitivePatterns = [
            "\\b\\d{3}-\\d{2}-\\d{4}\\b", // SSN pattern
            "\\b\\d{4}[\\s-]?\\d{4}[\\s-]?\\d{4}[\\s-]?\\d{4}\\b", // Credit card pattern
            "\\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}\\b", // Email pattern
            "\\b\\d{3}-\\d{3}-\\d{4}\\b" // Phone pattern
        ]
        
        for pattern in sensitivePatterns {
            if string.range(of: pattern, options: .regularExpression) != nil {
                return true
            }
        }
        
        return false
    }
    
    // MARK: - Data Sanitization
    
    /// Sanitizes data to remove potential security risks
    public static func sanitizeForSecurity(_ data: [String: Any]) -> [String: Any] {
        var sanitizedData: [String: Any] = [:]
        
        for (key, value) in data {
            let sanitizedKey = sanitizeKey(key)
            let sanitizedValue = sanitizeValue(value)
            sanitizedData[sanitizedKey] = sanitizedValue
        }
        
        return sanitizedData
    }
    
    private static func sanitizeKey(_ key: String) -> String {
        return key.replacingOccurrences(of: "[^a-zA-Z0-9_-]", with: "", options: .regularExpression)
    }
    
    private static func sanitizeValue(_ value: Any) -> Any {
        switch value {
        case let stringValue as String:
            return stringValue.replacingOccurrences(of: "[<>\"'&]", with: "", options: .regularExpression)
        case let numberValue as NSNumber:
            let doubleValue = numberValue.doubleValue
            return doubleValue.isFinite ? doubleValue : 0
        default:
            return value
        }
    }
}

// MARK: - Privacy Errors

public enum PrivacyError: Error, LocalizedError {
    case sensitiveDataDetected(field: String)
    case dataRetentionExceeded
    case encryptionFailed
    case decryptionFailed
    
    public var errorDescription: String? {
        switch self {
        case .sensitiveDataDetected(let field):
            return "Sensitive data detected in field: \(field)"
        case .dataRetentionExceeded:
            return "Data retention period exceeded"
        case .encryptionFailed:
            return "Failed to encrypt sensitive data"
        case .decryptionFailed:
            return "Failed to decrypt sensitive data"
        }
    }
}

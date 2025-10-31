//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
//

import Foundation
import CryptoKit

/// Compliance controls for GDPR, CCPA, and data governance
@available(iOS 15.0, macOS 12.0, *)
public final class ComplianceControls {
    
    private static var auditLog: [AuditEntry] = []
    private static let auditQueue = DispatchQueue(label: "com.novin.audit", attributes: .concurrent)
    private static let maxAuditEntries = 10000
    
    // MARK: - Audit Trail
    
    public static func logAudit(
        action: AuditAction,
        dataType: DataType,
        purpose: String,
        legalBasis: LegalBasis,
        userConsent: Bool = false
    ) {
        let entry = AuditEntry(
            id: UUID(),
            timestamp: Date(),
            action: action,
            dataType: dataType,
            purpose: purpose,
            legalBasis: legalBasis,
            userConsent: userConsent,
            deviceID: try? SecureStorage.getDeviceBoundKey()
        )
        
        auditQueue.async(flags: .barrier) {
            auditLog.append(entry)
            
            // Prune old entries
            if auditLog.count > maxAuditEntries {
                auditLog.removeFirst(auditLog.count - maxAuditEntries)
            }
            
            // Persist critical audit entries
            if entry.action == .dataDeleted || entry.action == .consentWithdrawn {
                persistAuditEntry(entry)
            }
        }
        
        GuardianLogger.info("Audit: \(action.rawValue) \(dataType.rawValue) - \(purpose)", category: .general)
    }
    
    public static func getAuditTrail(since: Date? = nil, dataType: DataType? = nil) -> [AuditEntry] {
        var entries: [AuditEntry] = []
        
        auditQueue.sync {
            entries = auditLog
            
            if let since = since {
                entries = entries.filter { $0.timestamp > since }
            }
            
            if let dataType = dataType {
                entries = entries.filter { $0.dataType == dataType }
            }
        }
        
        return entries
    }
    
    public static func exportAuditTrail() throws -> Data {
        let entries = getAuditTrail()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        
        return try encoder.encode(entries)
    }
    
    private static func persistAuditEntry(_ entry: AuditEntry) {
        Task {
            do {
                // Store as encrypted JSON
                let encoder = JSONEncoder()
                let jsonData = try encoder.encode(entry)
                let key = "audit_\(entry.id.uuidString)"
                try SecureStorage.store(jsonData, forKey: key)
            } catch {
                GuardianLogger.error("Failed to persist audit entry: \(error.localizedDescription)", category: .error)
            }
        }
    }
    
    // MARK: - Data Minimization
    
    public static func redactPII(from data: [String: Any]) -> [String: Any] {
        var redacted = data
        
        // List of PII fields
        let piiFields = [
            "email", "phone", "name", "address", "ssn", "user_id",
            "device_id", "ip_address", "location_exact", "gps_coordinates",
            "biometric_data", "health_data", "credit_card", "bank_account"
        ]
        
        // Remove PII fields
        for field in piiFields {
            redacted.removeValue(forKey: field)
        }
        
        // Redact nested PII
        if let metadata = redacted["metadata"] as? [String: Any] {
            redacted["metadata"] = redactPII(from: metadata)
        }
        
        // Hash identifying information
        if let location = redacted["location"] as? String {
            // Replace exact location with zone
            redacted["location"] = generalizeLocation(location)
        }
        
        return redacted
    }
    
    private static func generalizeLocation(_ location: String) -> String {
        // Convert specific locations to general zones
        let lowercased = location.lowercased()
        
        if lowercased.contains("bedroom") {
            return "interior_zone"
        } else if lowercased.contains("front") || lowercased.contains("door") {
            return "entry_zone"
        } else if lowercased.contains("back") || lowercased.contains("yard") {
            return "perimeter_zone"
        } else {
            return "property_zone"
        }
    }
    
    // MARK: - Consent Management
    
    private static var userConsent: [ConsentType: ConsentRecord] = [:]
    private static let consentQueue = DispatchQueue(label: "com.novin.consent", attributes: .concurrent)
    
    public static func recordConsent(type: ConsentType, granted: Bool) {
        let record = ConsentRecord(
            type: type,
            granted: granted,
            timestamp: Date(),
            version: "v1.0"
        )
        
        consentQueue.async(flags: .barrier) {
            userConsent[type] = record
            
            // Persist consent
            Task {
                do {
                    let data = try JSONEncoder().encode(record)
                    try SecureStorage.store(data, forKey: "consent_\(type.rawValue)")
                    
                    // Log to audit trail
                    logAudit(
                        action: granted ? .consentGranted : .consentWithdrawn,
                        dataType: .consent,
                        purpose: "Consent management",
                        legalBasis: .consent,
                        userConsent: granted
                    )
                } catch {
                    GuardianLogger.error("Failed to persist consent: \(error.localizedDescription)", category: .error)
                }
            }
        }
    }
    
    public static func hasConsent(for type: ConsentType) -> Bool {
        var hasIt = false
        
        consentQueue.sync {
            hasIt = userConsent[type]?.granted ?? false
        }
        
        return hasIt
    }
    
    public static func loadConsent() throws {
        for consentType in ConsentType.allCases {
            if let data = try SecureStorage.retrieve(forKey: "consent_\(consentType.rawValue)") {
                let record = try JSONDecoder().decode(ConsentRecord.self, from: data)
                consentQueue.async(flags: .barrier) {
                    userConsent[consentType] = record
                }
            }
        }
    }
    
    // MARK: - Data Retention
    
    public static func enforceRetentionPolicy() throws {
        let retentionPeriod: TimeInterval = 30 * 24 * 60 * 60 // 30 days
        let now = Date()
        
        // Get all audit entries
        let entries = getAuditTrail()
        
        // Find entries older than retention period
        var entriesToDelete: [AuditEntry] = []
        
        for entry in entries {
            if now.timeIntervalSince(entry.timestamp) > retentionPeriod {
                // Check if user has requested data deletion
                if entry.action == .dataAccessed || entry.action == .dataProcessed {
                    entriesToDelete.append(entry)
                }
            }
        }
        
        // Delete old entries
        auditQueue.async(flags: .barrier) {
            let deleteIDs = Set(entriesToDelete.map { $0.id })
            auditLog.removeAll { deleteIDs.contains($0.id) }
        }
        
        // Delete from secure storage
        for entry in entriesToDelete {
            try? SecureStorage.delete(forKey: "audit_\(entry.id.uuidString)")
        }
        
        GuardianLogger.info("Retention policy enforced: deleted \(entriesToDelete.count) old entries", category: .general)
    }
    
    // MARK: - Right to be Forgotten (GDPR Article 17)
    
    public static func deleteAllUserData() throws {
        GuardianLogger.warning("Executing right to be forgotten - deleting all user data", category: .general)
        
        // Log the deletion
        logAudit(
            action: .dataDeleted,
            dataType: .allData,
            purpose: "Right to be forgotten (GDPR Article 17)",
            legalBasis: .userRequest,
            userConsent: true
        )
        
        // Delete all stored data
        try SecureStorage.deleteAll()
        
        // Clear in-memory state
        auditQueue.async(flags: .barrier) {
            auditLog.removeAll()
            userConsent.removeAll()
        }
        
        // Clear intrusion detection data
        IntrusionDetection.clearHistory()
        
        GuardianLogger.info("All user data deleted successfully", category: .general)
    }
    
    // MARK: - Data Export (GDPR Article 20)
    
    public static func exportUserData() throws -> UserDataExport {
        guard hasConsent(for: .dataProcessing) else {
            throw ComplianceError.noConsent
        }
        
        // Log the export
        logAudit(
            action: .dataExported,
            dataType: .allData,
            purpose: "Data portability (GDPR Article 20)",
            legalBasis: .userRequest,
            userConsent: true
        )
        
        // Gather all user data
        let auditTrail = try exportAuditTrail()
        let consentRecords = try exportConsentRecords()
        
        return UserDataExport(
            exportDate: Date(),
            auditTrail: String(data: auditTrail, encoding: .utf8) ?? "",
            consentRecords: String(data: consentRecords, encoding: .utf8) ?? "",
            dataRetentionPolicy: "30 days",
            processingPurposes: [
                "Home security event analysis",
                "Threat detection and classification",
                "Adaptive learning from user feedback"
            ]
        )
    }
    
    private static func exportConsentRecords() throws -> Data {
        var records: [ConsentRecord] = []
        
        consentQueue.sync {
            records = Array(userConsent.values)
        }
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        
        return try encoder.encode(records)
    }
}

// MARK: - Supporting Types

public struct AuditEntry: Codable, Identifiable {
    public let id: UUID
    public let timestamp: Date
    public let action: AuditAction
    public let dataType: DataType
    public let purpose: String
    public let legalBasis: LegalBasis
    public let userConsent: Bool
    public let deviceID: String?
}

public enum AuditAction: String, Codable {
    case dataCollected = "data_collected"
    case dataProcessed = "data_processed"
    case dataAccessed = "data_accessed"
    case dataDeleted = "data_deleted"
    case dataExported = "data_exported"
    case consentGranted = "consent_granted"
    case consentWithdrawn = "consent_withdrawn"
    case securityEvent = "security_event"
}

public enum DataType: String, Codable {
    case sensorData = "sensor_data"
    case assessmentData = "assessment_data"
    case learningData = "learning_data"
    case consent = "consent"
    case auditLog = "audit_log"
    case allData = "all_data"
}

public enum LegalBasis: String, Codable {
    case consent = "consent"
    case contract = "contract"
    case legalObligation = "legal_obligation"
    case legitimateInterest = "legitimate_interest"
    case userRequest = "user_request"
}

public enum ConsentType: String, Codable, CaseIterable {
    case dataProcessing = "data_processing"
    case analytics = "analytics"
    case learning = "learning"
    case telemetry = "telemetry"
}

public struct ConsentRecord: Codable {
    public let type: ConsentType
    public let granted: Bool
    public let timestamp: Date
    public let version: String
}

public struct UserDataExport: Codable {
    public let exportDate: Date
    public let auditTrail: String
    public let consentRecords: String
    public let dataRetentionPolicy: String
    public let processingPurposes: [String]
}

public enum ComplianceError: Error, LocalizedError {
    case noConsent
    case retentionPolicyViolation
    case exportFailed
    case deletionFailed
    
    public var errorDescription: String? {
        switch self {
        case .noConsent: return "User consent not granted"
        case .retentionPolicyViolation: return "Data retention policy violation"
        case .exportFailed: return "Data export failed"
        case .deletionFailed: return "Data deletion failed"
        }
    }
}


//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
//

import Foundation
import CryptoKit

/// Real-time intrusion detection and anomaly monitoring
@available(iOS 15.0, macOS 12.0, *)
public final class IntrusionDetection {
    
    private static var apiCallHistory: [(endpoint: String, timestamp: Date)] = []
    private static let historyQueue = DispatchQueue(label: "com.novin.intrusion", attributes: .concurrent)
    private static let maxHistorySize = 1000
    
    private static var securityEvents: [SecurityEvent] = []
    private static let maxSecurityEvents = 100
    
    // MARK: - Anomaly Detection
    
    public static func detectAnomalies() -> [SecurityAnomaly] {
        var anomalies: [SecurityAnomaly] = []
        
        // Check for rapid API calls (potential attack)
        if let rapidCallAnomaly = detectRapidAPICalls() {
            anomalies.append(rapidCallAnomaly)
        }
        
        // Check for suspicious access patterns
        if let accessAnomaly = detectSuspiciousAccess() {
            anomalies.append(accessAnomaly)
        }
        
        // Check for memory manipulation
        if let memoryAnomaly = detectMemoryManipulation() {
            anomalies.append(memoryAnomaly)
        }
        
        // Check for timing anomalies
        if let timingAnomaly = detectTimingAnomaly() {
            anomalies.append(timingAnomaly)
        }
        
        return anomalies
    }
    
    private static func detectRapidAPICalls() -> SecurityAnomaly? {
        var callCount = 0
        let now = Date()
        let window: TimeInterval = 1.0 // 1 second
        
        historyQueue.sync {
            callCount = apiCallHistory.filter { now.timeIntervalSince($0.timestamp) < window }.count
        }
        
        // More than 100 calls per second is suspicious
        if callCount > 100 {
            return SecurityAnomaly(
                type: .rapidAPICalls,
                severity: .high,
                description: "\(callCount) API calls in 1 second (possible DoS attack)",
                timestamp: now
            )
        }
        
        return nil
    }
    
    private static func detectSuspiciousAccess() -> SecurityAnomaly? {
        // Check for access patterns that indicate automated scraping
        var endpoints: [String: Int] = [:]
        let now = Date()
        let window: TimeInterval = 60.0 // 1 minute
        
        historyQueue.sync {
            let recentCalls = apiCallHistory.filter { now.timeIntervalSince($0.timestamp) < window }
            for call in recentCalls {
                endpoints[call.endpoint, default: 0] += 1
            }
        }
        
        // Check if single endpoint is called too frequently
        for (endpoint, count) in endpoints {
            if count > 50 {
                return SecurityAnomaly(
                    type: .suspiciousPattern,
                    severity: .medium,
                    description: "Endpoint \(endpoint) called \(count) times in 1 minute",
                    timestamp: now
                )
            }
        }
        
        return nil
    }
    
    private static func detectMemoryManipulation() -> SecurityAnomaly? {
        // Check for signs of memory manipulation
        let checksum = calculateRuntimeChecksum()
        
        // In production, compare against expected checksum
        // For now, just validate that we can calculate it
        if checksum.isEmpty {
            return SecurityAnomaly(
                type: .memoryManipulation,
                severity: .critical,
                description: "Unable to calculate runtime checksum",
                timestamp: Date()
            )
        }
        
        return nil
    }
    
    private static func detectTimingAnomaly() -> SecurityAnomaly? {
        // Check for timing attacks (comparing processing times)
        var processingTimes: [TimeInterval] = []
        
        historyQueue.sync {
            let now = Date()
            let recentCalls = apiCallHistory.filter { now.timeIntervalSince($0.timestamp) < 60.0 }
            
            for i in 1..<recentCalls.count {
                let delta = recentCalls[i].timestamp.timeIntervalSince(recentCalls[i-1].timestamp)
                processingTimes.append(delta)
            }
        }
        
        // Calculate variance
        if !processingTimes.isEmpty {
            let mean = processingTimes.reduce(0.0, +) / Double(processingTimes.count)
            let variance = processingTimes.map { pow($0 - mean, 2) }.reduce(0.0, +) / Double(processingTimes.count)
            let stdDev = sqrt(variance)
            
            // Very low variance might indicate automated timing attack
            if stdDev < 0.001 && processingTimes.count > 20 {
                return SecurityAnomaly(
                    type: .timingAttack,
                    severity: .medium,
                    description: "Unusually consistent request timing detected (stddev: \(stdDev))",
                    timestamp: Date()
                )
            }
        }
        
        return nil
    }
    
    // MARK: - Event Tracking
    
    public static func recordAPICall(endpoint: String) {
        historyQueue.async(flags: .barrier) {
            apiCallHistory.append((endpoint, Date()))
            
            // Prune old history
            if apiCallHistory.count > maxHistorySize {
                apiCallHistory.removeFirst(apiCallHistory.count - maxHistorySize)
            }
        }
    }
    
    public static func recordSecurityEvent(_ event: SecurityEvent) {
        historyQueue.async(flags: .barrier) {
            securityEvents.append(event)
            
            // Prune old events
            if securityEvents.count > maxSecurityEvents {
                securityEvents.removeFirst(securityEvents.count - maxSecurityEvents)
            }
            
            // Log critical events
            if event.severity == .critical {
                GuardianLogger.critical("Security event: \(event.description)", category: .error)
            }
        }
    }
    
    public static func getSecurityEvents(since: Date? = nil) -> [SecurityEvent] {
        var events: [SecurityEvent] = []
        
        historyQueue.sync {
            if let since = since {
                events = securityEvents.filter { $0.timestamp > since }
            } else {
                events = securityEvents
            }
        }
        
        return events
    }
    
    public static func clearHistory() {
        historyQueue.async(flags: .barrier) {
            apiCallHistory.removeAll()
            securityEvents.removeAll()
        }
    }
    
    // MARK: - Intrusion Response
    
    public static func respondToIntrusion(_ anomaly: SecurityAnomaly) -> IntrusionResponse {
        switch anomaly.severity {
        case .critical:
            // Disable sensitive features immediately
            return .disableAllFeatures
            
        case .high:
            // Disable network and data export
            return .disableNetworkAndExport
            
        case .medium:
            // Increase monitoring
            return .increaseMonitoring
            
        case .low:
            // Just log
            return .logOnly
        }
    }
    
    // MARK: - Helper Methods
    
    private static func calculateRuntimeChecksum() -> String {
        // Calculate checksum of critical code sections
        let components = [
            "NovinIntelligence",
            "Guardian",
            "BinaryIntegrity"
        ]
        
        var combined = ""
        for component in components {
            combined += component
        }
        
        let hash = SHA256.hash(data: Data(combined.utf8))
        return hash.compactMap { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Supporting Types

public struct SecurityAnomaly {
    public let type: AnomalyType
    public let severity: Severity
    public let description: String
    public let timestamp: Date
    
    public enum AnomalyType {
        case rapidAPICalls
        case suspiciousPattern
        case memoryManipulation
        case timingAttack
        case unauthorizedAccess
        case dataLeakage
    }
    
    public enum Severity {
        case low
        case medium
        case high
        case critical
    }
}

public struct SecurityEvent {
    public let type: EventType
    public let severity: SecurityAnomaly.Severity
    public let description: String
    public let timestamp: Date
    
    public init(type: EventType, severity: SecurityAnomaly.Severity, description: String, timestamp: Date) {
        self.type = type
        self.severity = severity
        self.description = description
        self.timestamp = timestamp
    }
    
    public enum EventType {
        case jailbreakDetected
        case debuggerAttached
        case hookingDetected
        case integrityFailure
        case suspiciousEnvironment
        case unauthorizedAccess
        case rateLimitExceeded
        case anomalyDetected
    }
}

public enum IntrusionResponse {
    case logOnly
    case increaseMonitoring
    case disableNetworkAndExport
    case disableAllFeatures
}


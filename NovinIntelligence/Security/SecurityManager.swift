//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
//

import Foundation

/// Central security manager orchestrating all security controls
@available(iOS 15.0, macOS 12.0, *)
public final class SecurityManager {
    
    public static let shared = SecurityManager()
    
    private var currentSecurityState: SecurityState = .initializing
    private let stateQueue = DispatchQueue(label: "com.novin.security.state", attributes: .concurrent)
    
    private var isMonitoring = false
    private let monitoringInterval: TimeInterval = 30.0 // Check every 30 seconds
    
    private init() {}
    
    // MARK: - Initialization
    
    public func initialize() throws {
        GuardianLogger.info("Initializing Security Manager (environment: \(SecurityConfiguration.currentEnvironment))", category: .general)
        
        // 1. Validate environment
        let envResult = RuntimeHardening.validateEnvironment()
        
        // Check based on environment policy
        if SecurityConfiguration.shouldEnforceIntegrityChecks() {
            guard envResult.isSecure || envResult.securityLevel == .degraded else {
                GuardianLogger.critical("Environment validation failed: \(envResult.criticalIssues.joined(separator: ", "))", category: .error)
                updateState(.critical)
                throw SecurityManagerError.environmentInsecure(envResult.criticalIssues)
            }
        } else {
            if !envResult.isSecure {
                GuardianLogger.warning("Environment issues detected (ignored in dev): \(envResult.criticalIssues.joined(separator: ", "))", category: .general)
            }
        }
        
        // 2. Perform binary integrity checks
        let integrityResult = BinaryIntegrity.performRuntimeChecks()
        
        if SecurityConfiguration.shouldEnforceIntegrityChecks() {
            guard integrityResult.isSecure || integrityResult.riskLevel != .critical else {
                GuardianLogger.critical("Binary integrity check failed: \(integrityResult.issues.joined(separator: ", "))", category: .error)
                updateState(.critical)
                throw SecurityManagerError.integrityCheckFailed(integrityResult.issues)
            }
        } else {
            if !integrityResult.isSecure {
                GuardianLogger.warning("Integrity issues detected (ignored in dev): \(integrityResult.issues.joined(separator: ", "))", category: .general)
            }
        }
        
        // 3. Enforce secure sandbox
        guard RuntimeHardening.enforceSecureSandbox() else {
            GuardianLogger.error("Secure sandbox enforcement failed", category: .error)
            updateState(.degraded)
            throw SecurityManagerError.sandboxViolation
        }
        
        // 4. Load revoked keys
        try KeyManagement.loadRevokedKeys()
        
        // 5. Load consent records
        try ComplianceControls.loadConsent()
        
        // 6. Check key rotation
        try KeyManagement.checkKeyRotation()
        
        // 7. Start continuous monitoring
        startMonitoring()
        
        // Update state
        if envResult.securityLevel == .degraded || integrityResult.riskLevel == .elevated {
            updateState(.degraded)
        } else {
            updateState(.secure)
        }
        
        GuardianLogger.info("Security Manager initialized successfully. State: \(currentSecurityState)", category: .general)
    }
    
    // MARK: - Continuous Monitoring
    
    private func startMonitoring() {
        guard !isMonitoring else { return }
        
        isMonitoring = true
        
        Task {
            while isMonitoring {
                // Perform periodic security checks
                await performSecurityChecks()
                
                // Wait before next check
                try? await Task.sleep(nanoseconds: UInt64(monitoringInterval * 1_000_000_000))
            }
        }
    }
    
    public func stopMonitoring() {
        isMonitoring = false
        GuardianLogger.info("Security monitoring stopped", category: .general)
    }
    
    private func performSecurityChecks() async {
        // Check for anomalies
        let anomalies = IntrusionDetection.detectAnomalies()
        
        for anomaly in anomalies {
            // Record security event
            let event = SecurityEvent(
                type: .anomalyDetected,
                severity: anomaly.severity,
                description: anomaly.description,
                timestamp: anomaly.timestamp
            )
            IntrusionDetection.recordSecurityEvent(event)
            
            // Respond to intrusion
            let response = IntrusionDetection.respondToIntrusion(anomaly)
            await handleIntrusionResponse(response)
        }
        
        // Enforce retention policy
        try? ComplianceControls.enforceRetentionPolicy()
        
        // Check for key rotation needs
        try? KeyManagement.checkKeyRotation()
    }
    
    private func handleIntrusionResponse(_ response: IntrusionResponse) async {
        switch response {
        case .logOnly:
            // Already logged
            break
            
        case .increaseMonitoring:
            // Reduce monitoring interval
            GuardianLogger.warning("Increasing monitoring frequency", category: .general)
            
        case .disableNetworkAndExport:
            GuardianLogger.error("Disabling network and export features due to security concern", category: .error)
            updateState(.degraded)
            
        case .disableAllFeatures:
            GuardianLogger.critical("Disabling all features due to critical security issue", category: .error)
            updateState(.critical)
        }
    }
    
    // MARK: - State Management
    
    private func updateState(_ newState: SecurityState) {
        stateQueue.async(flags: .barrier) {
            self.currentSecurityState = newState
        }
    }
    
    public func getSecurityState() -> SecurityState {
        var state: SecurityState = .initializing
        stateQueue.sync {
            state = currentSecurityState
        }
        return state
    }
    
    // MARK: - Feature Authorization
    
    public func authorizeOperation(_ operation: SecureOperation) throws {
        let state = getSecurityState()
        
        // Check state
        guard state != .critical else {
            throw SecurityManagerError.operationNotAllowed("System in critical security state")
        }
        
        // Check specific operation requirements
        switch operation {
        case .processEvent:
            // Always allowed unless critical
            break
            
        case .networkRequest:
            guard state == .secure else {
                throw SecurityManagerError.operationNotAllowed("Network requests disabled in degraded state")
            }
            
            // Check consent
            guard ComplianceControls.hasConsent(for: .telemetry) else {
                throw SecurityManagerError.noConsent
            }
            
        case .exportData:
            guard state == .secure else {
                throw SecurityManagerError.operationNotAllowed("Data export disabled in degraded state")
            }
            
            guard ComplianceControls.hasConsent(for: .dataProcessing) else {
                throw SecurityManagerError.noConsent
            }
            
        case .adaptiveLearning:
            guard ComplianceControls.hasConsent(for: .learning) else {
                throw SecurityManagerError.noConsent
            }
        }
        
        // Record API call
        IntrusionDetection.recordAPICall(endpoint: operation.rawValue)
    }
    
    // MARK: - Security Report
    
    public func generateSecurityReport() -> SecurityReport {
        let state = getSecurityState()
        let envResult = RuntimeHardening.validateEnvironment()
        let integrityResult = BinaryIntegrity.performRuntimeChecks()
        let anomalies = IntrusionDetection.detectAnomalies()
        let recentEvents = IntrusionDetection.getSecurityEvents(since: Date().addingTimeInterval(-3600))
        
        return SecurityReport(
            timestamp: Date(),
            securityState: state,
            environmentValidation: envResult,
            integrityChecks: integrityResult,
            activeAnomalies: anomalies,
            recentSecurityEvents: recentEvents,
            recommendations: generateRecommendations(state: state, anomalies: anomalies)
        )
    }
    
    private func generateRecommendations(state: SecurityState, anomalies: [SecurityAnomaly]) -> [String] {
        var recommendations: [String] = []
        
        if state == .critical {
            recommendations.append("CRITICAL: Disable SDK immediately and investigate security issues")
        } else if state == .degraded {
            recommendations.append("Review security warnings and consider restricting features")
        }
        
        for anomaly in anomalies {
            if anomaly.severity == .critical || anomaly.severity == .high {
                recommendations.append("Address \(anomaly.type): \(anomaly.description)")
            }
        }
        
        if anomalies.isEmpty && state == .secure {
            recommendations.append("No security issues detected. Continue normal operation.")
        }
        
        return recommendations
    }
}

// MARK: - Supporting Types

public enum SecurityState: String {
    case initializing
    case secure
    case degraded
    case critical
}

public enum SecureOperation: String {
    case processEvent = "process_event"
    case networkRequest = "network_request"
    case exportData = "export_data"
    case adaptiveLearning = "adaptive_learning"
}

public struct SecurityReport {
    public let timestamp: Date
    public let securityState: SecurityState
    public let environmentValidation: EnvironmentValidationResult
    public let integrityChecks: SecurityCheckResult
    public let activeAnomalies: [SecurityAnomaly]
    public let recentSecurityEvents: [SecurityEvent]
    public let recommendations: [String]
}

public enum SecurityManagerError: Error, LocalizedError {
    case environmentInsecure([String])
    case integrityCheckFailed([String])
    case sandboxViolation
    case operationNotAllowed(String)
    case noConsent
    
    public var errorDescription: String? {
        switch self {
        case .environmentInsecure(let issues):
            return "Environment is insecure: \(issues.joined(separator: ", "))"
        case .integrityCheckFailed(let issues):
            return "Integrity check failed: \(issues.joined(separator: ", "))"
        case .sandboxViolation:
            return "Sandbox violation detected"
        case .operationNotAllowed(let reason):
            return "Operation not allowed: \(reason)"
        case .noConsent:
            return "User consent not granted for this operation"
        }
    }
}


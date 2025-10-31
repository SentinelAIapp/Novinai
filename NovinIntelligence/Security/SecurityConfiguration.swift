//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
//

import Foundation

/// Security configuration for different deployment environments
@available(iOS 15.0, macOS 12.0, *)
public final class SecurityConfiguration {
    
    public enum Environment {
        case development
        case testing
        case production
    }
    
    public static var currentEnvironment: Environment = {
        #if DEBUG
        return .development
        #else
        return .production
        #endif
    }()
    
    // MARK: - Security Policies by Environment
    
    public static func shouldEnforceIntegrityChecks() -> Bool {
        switch currentEnvironment {
        case .development:
            return false // Relaxed for dev
        case .testing:
            return true // Enforce in testing
        case .production:
            return true // Strictly enforce in prod
        }
    }
    
    public static func shouldBlockJailbrokenDevices() -> Bool {
        switch currentEnvironment {
        case .development:
            return false // Allow jailbroken devices in dev
        case .testing:
            return false // Allow in testing
        case .production:
            return true // Block in production
        }
    }
    
    public static func shouldEnforceCertificatePinning() -> Bool {
        switch currentEnvironment {
        case .development:
            return false
        case .testing:
            return true
        case .production:
            return true
        }
    }
    
    public static func shouldAllowDebugger() -> Bool {
        switch currentEnvironment {
        case .development:
            return true // Allow debugger in dev
        case .testing:
            return false // Warn but don't block
        case .production:
            return false // Block in production
        }
    }
    
    public static func getMaximumRiskLevel() -> SecurityCheckResult.RiskLevel {
        switch currentEnvironment {
        case .development:
            return .critical // Allow any risk level in dev
        case .testing:
            return .elevated // Allow elevated risk in testing
        case .production:
            return .low // Only low risk allowed in prod
        }
    }
    
    public static func shouldLogSecurityEvents() -> Bool {
        return true // Always log for forensics
    }
    
    public static func shouldReportTelemetry() -> Bool {
        switch currentEnvironment {
        case .development:
            return false // No telemetry in dev
        case .testing:
            return false // No telemetry in testing
        case .production:
            return true // Send telemetry in prod
        }
    }
}




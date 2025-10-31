//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
//

import Foundation

/// Result of security checks
@available(iOS 15.0, macOS 12.0, *)
public struct SecurityCheckResult {
    /// Risk level for security checks
    public enum RiskLevel {
        case none
        case low
        case standard
        case elevated
        case critical
    }
    
    public let isSecure: Bool
    public let riskLevel: RiskLevel
    public let issues: [String]
    
    public init(isSecure: Bool, riskLevel: RiskLevel, issues: [String] = []) {
        self.isSecure = isSecure
        self.riskLevel = riskLevel
        self.issues = issues
    }
}

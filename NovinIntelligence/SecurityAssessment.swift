//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Threat level classification
public enum ThreatLevel: String, Codable {
    case low
    case standard
    case elevated
    case critical
}

/// Security assessment result from AI engine
@available(iOS 15.0, macOS 12.0, *)
public struct SecurityAssessment {
    public enum ThreatLevel: String {
        case low
        case standard
        case elevated
        case critical
    }
    
    public let threatLevel: ThreatLevel
    public let confidence: Double
    public let finalScore: Double
    public let processingTimeMs: Double
    public let reasoning: String
    public let requestId: String
    public let timestamp: Date
    public let summary: String?
    public let detailedReasoning: String?
    public let context: [String: Any]?
    public let recommendation: String?
    public let suppressed: Bool
    public let suppressionReason: String?
    public let occurrenceCount: Int
    public let delayedReasoningApplied: Bool
    public let uncertaintyFactors: [String]?
    public let delayDurationMs: Double?
    public let userNotification: String?
    public let appliedDampening: String?
    
    public init(
        threatLevel: ThreatLevel,
        confidence: Double = 0.8,
        finalScore: Double = 0.0,
        processingTimeMs: Double = 0.0,
        reasoning: String = "",
        requestId: String = UUID().uuidString,
        timestamp: Date = Date(),
        summary: String? = nil,
        detailedReasoning: String? = nil,
        context: [String: Any]? = nil,
        recommendation: String? = nil,
        suppressed: Bool = false,
        suppressionReason: String? = nil,
        occurrenceCount: Int = 1,
        delayedReasoningApplied: Bool = false,
        uncertaintyFactors: [String]? = nil,
        delayDurationMs: Double? = nil,
        userNotification: String? = nil,
        appliedDampening: String? = nil
    ) {
        self.threatLevel = threatLevel
        self.confidence = confidence
        self.finalScore = finalScore
        self.processingTimeMs = processingTimeMs
        self.reasoning = reasoning
        self.requestId = requestId
        self.timestamp = timestamp
        self.summary = summary
        self.detailedReasoning = detailedReasoning
        self.context = context
        self.recommendation = recommendation
        self.suppressed = suppressed
        self.suppressionReason = suppressionReason
        self.occurrenceCount = occurrenceCount
        self.delayedReasoningApplied = delayedReasoningApplied
        self.uncertaintyFactors = uncertaintyFactors
        self.delayDurationMs = delayDurationMs
        self.userNotification = userNotification
        self.appliedDampening = appliedDampening
    }
}

public extension SecurityAssessment.ThreatLevel {
    var priority: Int {
        switch self {
        case .low: return 1
        case .standard: return 2
        case .elevated: return 3
        case .critical: return 4
        }
    }
}

//
// UncertaintyLearningTypes.swift
// Data structures for tracking uncertainty scenarios and learning outcomes
//

import Foundation

/// Represents a single uncertainty scenario and its outcome
public struct UncertaintyScenario: Codable {
    public let eventType: String
    public let timestamp: Date
    public let uncertaintyFactors: [String]
    public let uncertaintyScore: Double
    public let delayDurationMs: Double
    public let initialAssessment: String
    public let finalAssessment: String
    public let userFeedback: Bool?  // nil = no feedback, true = correct, false = incorrect
    public let location: String?
    public let sensorId: String?
    
    public init(
        eventType: String,
        timestamp: Date,
        uncertaintyFactors: [String],
        uncertaintyScore: Double,
        delayDurationMs: Double,
        initialAssessment: String,
        finalAssessment: String,
        userFeedback: Bool?,
        location: String? = nil,
        sensorId: String? = nil
    ) {
        self.eventType = eventType
        self.timestamp = timestamp
        self.uncertaintyFactors = uncertaintyFactors
        self.uncertaintyScore = uncertaintyScore
        self.delayDurationMs = delayDurationMs
        self.initialAssessment = initialAssessment
        self.finalAssessment = finalAssessment
        self.userFeedback = userFeedback
        self.location = location
        self.sensorId = sensorId
    }
}

/// Insights about what the AI has learned from uncertainty scenarios
public struct UncertaintyLearningInsights: Codable {
    public let totalUncertaintyScenarios: Int
    public let improvementRate: Double  // 0-1, percentage of scenarios where delayed reasoning improved assessment
    public let topUncertaintyFactors: [String]  // Most common factors causing uncertainty
    public let averageDelayDuration: Double  // Average delay time in milliseconds
    public let prowlerSpecificImprovementRate: Double  // Improvement rate specifically for prowler scenarios
    public let learningTrends: [String]  // Human-readable trends and insights
    
    // Computed properties for compatibility
    public var totalScenarios: Int { totalUncertaintyScenarios }
    public var averageDelayReduction: Double { averageDelayDuration }
    public var prowlerScenarioCount: Int { Int(Double(totalUncertaintyScenarios) * prowlerSpecificImprovementRate) }
    public var prowlerImprovementRate: Double { prowlerSpecificImprovementRate }
    
    public init(
        totalUncertaintyScenarios: Int,
        improvementRate: Double,
        topUncertaintyFactors: [String],
        averageDelayDuration: Double,
        prowlerSpecificImprovementRate: Double,
        learningTrends: [String]
    ) {
        self.totalUncertaintyScenarios = totalUncertaintyScenarios
        self.improvementRate = improvementRate
        self.topUncertaintyFactors = topUncertaintyFactors
        self.averageDelayDuration = averageDelayDuration
        self.prowlerSpecificImprovementRate = prowlerSpecificImprovementRate
        self.learningTrends = learningTrends
    }
}

/// Specialized feedback for uncertainty-triggered scenarios
public struct UncertaintyFeedback: Codable {
    public let scenarioId: String
    public let wasDelayHelpful: Bool
    public let correctFinalAssessment: Bool
    public let suggestedImprovements: [String]
    public let userSatisfaction: Double  // 0-1 scale
    public let timestamp: Date
    
    public init(
        scenarioId: String,
        wasDelayHelpful: Bool,
        correctFinalAssessment: Bool,
        suggestedImprovements: [String],
        userSatisfaction: Double,
        timestamp: Date = Date()
    ) {
        self.scenarioId = scenarioId
        self.wasDelayHelpful = wasDelayHelpful
        self.correctFinalAssessment = correctFinalAssessment
        self.suggestedImprovements = suggestedImprovements
        self.userSatisfaction = userSatisfaction
        self.timestamp = timestamp
    }
}

/// Learning patterns identified from uncertainty scenarios
public enum UncertaintyLearningPattern: String, Codable, CaseIterable {
    case nighttimeMotionImprovement = "nighttime_motion_improvement"
    case environmentalFactorReduction = "environmental_factor_reduction"
    case sensorCorrelationEnhancement = "sensor_correlation_enhancement"
    case contextualRefinement = "contextual_refinement"
    case falsePositiveReduction = "false_positive_reduction"
    case threatEscalationAccuracy = "threat_escalation_accuracy"
    case prowlerScenarioMastery = "prowler_scenario_mastery"
    case timeBasedAdaptation = "time_based_adaptation"
    case userFeedbackIntegration = "user_feedback_integration"
    case uncertaintyReduction = "uncertainty_reduction"
    case falsePositiveLearning = "false_positive_learning"
    
    public var description: String {
        switch self {
        case .nighttimeMotionImprovement:
            return "Improved accuracy in nighttime motion detection through delayed reasoning"
        case .environmentalFactorReduction:
            return "Better filtering of environmental false positives"
        case .sensorCorrelationEnhancement:
            return "Enhanced multi-sensor correlation during uncertainty"
        case .contextualRefinement:
            return "Improved contextual understanding through extended analysis"
        case .falsePositiveReduction:
            return "Reduced false positive rate through uncertainty-triggered delays"
        case .threatEscalationAccuracy:
            return "More accurate threat level escalation after deeper analysis"
        case .prowlerScenarioMastery:
            return "Mastered handling of prowler-type scenarios"
        case .timeBasedAdaptation:
            return "Improved adaptation based on time-of-day patterns"
        case .userFeedbackIntegration:
            return "Successfully integrated and learned from user feedback"
        case .uncertaintyReduction:
            return "Reduced uncertainty through improved analysis"
        case .falsePositiveLearning:
            return "Enhanced learning from false positive scenarios"
        }
    }
}

/// Analytics about uncertainty feedback
public struct UncertaintyFeedbackAnalytics: Codable {
    public let totalFeedbackCount: Int
    public let delayHelpfulnessRate: Double
    public let assessmentAccuracyRate: Double
    public let averageUserSatisfaction: Double
    public let topSuggestedImprovements: [String]
    public let feedbackTrends: [String]
    
    // Computed properties for compatibility
    public var helpfulnessScore: Double { delayHelpfulnessRate }
    public var accuracyScore: Double { assessmentAccuracyRate }
    
    public init(
        totalFeedbackCount: Int,
        delayHelpfulnessRate: Double,
        assessmentAccuracyRate: Double,
        averageUserSatisfaction: Double,
        topSuggestedImprovements: [String],
        feedbackTrends: [String]
    ) {
        self.totalFeedbackCount = totalFeedbackCount
        self.delayHelpfulnessRate = delayHelpfulnessRate
        self.assessmentAccuracyRate = assessmentAccuracyRate
        self.averageUserSatisfaction = averageUserSatisfaction
        self.topSuggestedImprovements = topSuggestedImprovements
        self.feedbackTrends = feedbackTrends
    }
}
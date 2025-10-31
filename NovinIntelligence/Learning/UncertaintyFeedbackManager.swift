//
// UncertaintyFeedbackManager.swift
// Specialized feedback mechanism for uncertainty-triggered delayed reasoning scenarios
//

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public class UncertaintyFeedbackManager {
    
    // MARK: - Singleton
    public static let shared = UncertaintyFeedbackManager()
    
    // MARK: - Properties
    private var feedbackHistory: [UncertaintyFeedback] = []
    private let maxFeedbackHistory = 500
    private let queue = DispatchQueue(label: "com.novinintelligence.uncertainty.feedback", qos: .utility)
    
    private init() {}
    
    // MARK: - Public Methods
    
    /// Record feedback for an uncertainty-triggered scenario
    public func recordUncertaintyFeedback(
        scenarioId: String,
        wasDelayHelpful: Bool,
        correctFinalAssessment: Bool,
        suggestedImprovements: [String] = [],
        userSatisfaction: Double = 0.5
    ) {
        let feedback = UncertaintyFeedback(
            scenarioId: scenarioId,
            wasDelayHelpful: wasDelayHelpful,
            correctFinalAssessment: correctFinalAssessment,
            suggestedImprovements: suggestedImprovements,
            userSatisfaction: max(0.0, min(1.0, userSatisfaction))
        )
        
        queue.async { [weak self] in
            guard let self = self else { return }
            
            self.feedbackHistory.append(feedback)
            
            // Trim history if needed
            if self.feedbackHistory.count > self.maxFeedbackHistory {
                self.feedbackHistory.removeFirst(self.feedbackHistory.count - self.maxFeedbackHistory)
            }
            
            // Apply learning from this feedback
            self.applyFeedbackLearning(feedback)
        }
    }
    
    /// Get feedback analytics for uncertainty scenarios
    public func getAnalytics() -> UncertaintyFeedbackAnalytics {
        return getUncertaintyFeedbackAnalytics()
    }

    /// Get feedback analytics for uncertainty scenarios
    public func getUncertaintyFeedbackAnalytics() -> UncertaintyFeedbackAnalytics {
        return queue.sync {
            let recentFeedback = feedbackHistory.filter { feedback in
                abs(feedback.timestamp.timeIntervalSinceNow) < 30 * 24 * 3600  // Last 30 days
            }
            
            guard !recentFeedback.isEmpty else {
                return UncertaintyFeedbackAnalytics(
                    totalFeedbackCount: 0,
                    delayHelpfulnessRate: 0.0,
                    assessmentAccuracyRate: 0.0,
                    averageUserSatisfaction: 0.0,
                    topSuggestedImprovements: [],
                    feedbackTrends: ["No feedback data available"]
                )
            }
            
            let delayHelpfulCount = recentFeedback.filter { $0.wasDelayHelpful }.count
            let correctAssessmentCount = recentFeedback.filter { $0.correctFinalAssessment }.count
            let avgSatisfaction = recentFeedback.map { $0.userSatisfaction }.reduce(0, +) / Double(recentFeedback.count)
            
            // Aggregate suggested improvements
            let allSuggestions = recentFeedback.flatMap { $0.suggestedImprovements }
            let suggestionCounts = allSuggestions.reduce(into: [String: Int]()) { counts, suggestion in
                counts[suggestion, default: 0] += 1
            }
            let topSuggestions = suggestionCounts.sorted { $0.value > $1.value }
                .prefix(5)
                .map { $0.key }
            
            let trends = analyzeFeedbackTrends(recentFeedback)
            
            return UncertaintyFeedbackAnalytics(
                totalFeedbackCount: recentFeedback.count,
                delayHelpfulnessRate: Double(delayHelpfulCount) / Double(recentFeedback.count),
                assessmentAccuracyRate: Double(correctAssessmentCount) / Double(recentFeedback.count),
                averageUserSatisfaction: avgSatisfaction,
                topSuggestedImprovements: Array(topSuggestions),
                feedbackTrends: trends
            )
        }
    }
    
    /// Check if uncertainty delay should be adjusted based on feedback
    public func shouldAdjustUncertaintyDelay() -> UncertaintyDelayAdjustment? {
        return queue.sync {
            let recentFeedback = feedbackHistory.filter { feedback in
                abs(feedback.timestamp.timeIntervalSinceNow) < 7 * 24 * 3600  // Last 7 days
            }
            
            guard recentFeedback.count >= 5 else { return nil }  // Need minimum feedback
            
            let helpfulRate = Double(recentFeedback.filter { $0.wasDelayHelpful }.count) / Double(recentFeedback.count)
            let accuracyRate = Double(recentFeedback.filter { $0.correctFinalAssessment }.count) / Double(recentFeedback.count)
            let avgSatisfaction = recentFeedback.map { $0.userSatisfaction }.reduce(0, +) / Double(recentFeedback.count)
            
            // Determine if adjustments are needed
            if helpfulRate < 0.3 && avgSatisfaction < 0.4 {
                return UncertaintyDelayAdjustment(
                    shouldReduce: true,
                    recommendedReduction: 0.3,
                    reason: "Users find delays unhelpful and are dissatisfied"
                )
            } else if helpfulRate > 0.8 && accuracyRate > 0.85 && avgSatisfaction > 0.7 {
                return UncertaintyDelayAdjustment(
                    shouldReduce: false,
                    recommendedReduction: -0.2,  // Negative means increase
                    reason: "Delays are highly effective and users are satisfied"
                )
            }
            
            return nil  // No adjustment needed
        }
    }
    
    // MARK: - Private Methods
    
    private func applyFeedbackLearning(_ feedback: UncertaintyFeedback) {
        // Update UserPatterns with uncertainty learning
        // TODO: Restore when getUserPatterns/setUserPatterns are available
        /*
        var patterns = NovinIntelligence.shared.getUserPatterns()
        
        // Create a mock uncertainty scenario for learning
        // In a real implementation, you'd store the actual scenario data
        patterns.learnFromUncertaintyScenario(
            eventType: "uncertainty_feedback",
            timestamp: feedback.timestamp,
            uncertaintyFactors: feedback.suggestedImprovements,
            uncertaintyScore: feedback.wasDelayHelpful ? 0.7 : 0.3,
            delayDurationMs: 5000,  // Standard 5-second delay
            initialAssessment: "uncertain",
            finalAssessment: feedback.correctFinalAssessment ? "improved" : "unchanged",
            userFeedback: feedback.correctFinalAssessment
        )
        
        // Save the updated patterns
        try? patterns.save()
        NovinIntelligence.shared.setUserPatterns(patterns)
        */
    }
    
    private func analyzeFeedbackTrends(_ feedback: [UncertaintyFeedback]) -> [String] {
        var trends: [String] = []
        
        // Analyze satisfaction trends
        let avgSatisfaction = feedback.map { $0.userSatisfaction }.reduce(0, +) / Double(feedback.count)
        if avgSatisfaction > 0.7 {
            trends.append("Users are generally satisfied with uncertainty handling")
        } else if avgSatisfaction < 0.4 {
            trends.append("User satisfaction with uncertainty delays is low")
        } else {
            trends.append("User satisfaction with uncertainty delays is moderate")
        }
        
        // Analyze helpfulness trends
        let helpfulRate = Double(feedback.filter { $0.wasDelayHelpful }.count) / Double(feedback.count)
        if helpfulRate > 0.7 {
            trends.append("Uncertainty delays are consistently helpful")
        } else if helpfulRate < 0.3 {
            trends.append("Uncertainty delays are often not helpful - consider optimization")
        }
        
        // Analyze accuracy trends
        let accuracyRate = Double(feedback.filter { $0.correctFinalAssessment }.count) / Double(feedback.count)
        if accuracyRate > 0.8 {
            trends.append("Delayed reasoning produces highly accurate assessments")
        } else if accuracyRate < 0.5 {
            trends.append("Delayed reasoning accuracy needs improvement")
        }
        
        // Analyze common suggestions
        let allSuggestions = feedback.flatMap { $0.suggestedImprovements }
        if !allSuggestions.isEmpty {
            let suggestionCounts = allSuggestions.reduce(into: [String: Int]()) { counts, suggestion in
                counts[suggestion, default: 0] += 1
            }
            if let topSuggestion = suggestionCounts.max(by: { $0.value < $1.value }) {
                trends.append("Most common improvement suggestion: \(topSuggestion.key)")
            }
        }
        
        return trends
    }
}

// MARK: - Supporting Types

public struct UncertaintyDelayAdjustment: Codable {
    public let shouldReduce: Bool
    public let recommendedReduction: Double  // Percentage change (negative means increase)
    public let reason: String
    
    public init(shouldReduce: Bool, recommendedReduction: Double, reason: String) {
        self.shouldReduce = shouldReduce
        self.recommendedReduction = recommendedReduction
        self.reason = reason
    }
}
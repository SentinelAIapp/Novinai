import Foundation

/// Analyzes learning patterns from uncertainty scenarios to understand AI improvement
public class UncertaintyLearningAnalyzer {
    
    // MARK: - Properties
    
    private let userPatterns: UserPatterns
    private let feedbackManager: UncertaintyFeedbackManager
    
    // MARK: - Initialization
    
    public init(userPatterns: UserPatterns, feedbackManager: UncertaintyFeedbackManager) {
        self.userPatterns = userPatterns
        self.feedbackManager = feedbackManager
    }
    
    // MARK: - Learning Pattern Analysis
    
    /// Analyzes overall learning patterns from uncertainty scenarios
    public func analyzeLearningPatterns() -> UncertaintyLearningReport {
        let insights = userPatterns.getUncertaintyLearningInsights()
        let feedbackAnalytics = feedbackManager.getAnalytics()
        
        let patterns = identifyLearningPatterns(insights: insights, analytics: feedbackAnalytics)
        let improvements = calculateImprovementMetrics(insights: insights)
        let recommendations = generateRecommendations(patterns: patterns, improvements: improvements)
        
        return UncertaintyLearningReport(
            totalScenarios: insights.totalScenarios,
            improvementRate: insights.improvementRate,
            averageDelayReduction: insights.averageDelayReduction,
            identifiedPatterns: patterns,
            improvementMetrics: improvements,
            recommendations: recommendations,
            generatedAt: Date()
        )
    }
    
    /// Identifies specific learning patterns from the data
    private func identifyLearningPatterns(insights: UncertaintyLearningInsights, analytics: UncertaintyFeedbackAnalytics) -> [UncertaintyLearningPattern] {
        var patterns: [UncertaintyLearningPattern] = []
        
        // Pattern 1: Prowler scenario improvement
        if insights.prowlerScenarioCount > 5 && insights.prowlerImprovementRate > 0.6 {
            patterns.append(.prowlerScenarioMastery)
        }
        
        // Pattern 2: Time-based learning
        if hasTimeBasedImprovement(insights: insights) {
            patterns.append(.timeBasedAdaptation)
        }
        
        // Pattern 3: Context-aware refinement
        if hasContextualImprovement(insights: insights) {
            patterns.append(.contextualRefinement)
        }
        
        // Pattern 4: User feedback integration
        if analytics.helpfulnessScore > 0.8 && analytics.accuracyScore > 0.75 {
            patterns.append(.userFeedbackIntegration)
        }
        
        // Pattern 5: Uncertainty reduction
        if insights.averageDelayReduction > 2000 { // 2+ seconds reduction
            patterns.append(.uncertaintyReduction)
        }
        
        // Pattern 6: False positive learning
        if hasFalsePositiveLearning(insights: insights) {
            patterns.append(.falsePositiveLearning)
        }
        
        return patterns
    }
    
    /// Calculates improvement metrics
    private func calculateImprovementMetrics(insights: UncertaintyLearningInsights) -> ImprovementMetrics {
        let confidenceGrowth = calculateConfidenceGrowth()
        let accuracyImprovement = calculateAccuracyImprovement()
        let efficiencyGains = calculateEfficiencyGains(insights: insights)
        
        return ImprovementMetrics(
            confidenceGrowth: confidenceGrowth,
            accuracyImprovement: accuracyImprovement,
            efficiencyGains: efficiencyGains,
            learningVelocity: insights.improvementRate
        )
    }
    
    /// Generates actionable recommendations based on patterns
    private func generateRecommendations(patterns: [UncertaintyLearningPattern], improvements: ImprovementMetrics) -> [LearningRecommendation] {
        var recommendations: [LearningRecommendation] = []
        
        // Recommendation based on learning velocity
        if improvements.learningVelocity < 0.3 {
            recommendations.append(LearningRecommendation(
                type: .increaseLearningRate,
                priority: .high,
                description: "Learning velocity is below optimal. Consider increasing learning rate or gathering more diverse scenarios.",
                expectedImpact: "20-30% improvement in adaptation speed"
            ))
        }
        
        // Recommendation for prowler scenarios
        if !patterns.contains(.prowlerScenarioMastery) {
            recommendations.append(LearningRecommendation(
                type: .focusOnProwlerScenarios,
                priority: .medium,
                description: "Prowler scenario detection could be improved. Focus on nighttime uncertainty patterns.",
                expectedImpact: "15-25% better prowler detection accuracy"
            ))
        }
        
        // Recommendation for user feedback
        if !patterns.contains(.userFeedbackIntegration) {
            recommendations.append(LearningRecommendation(
                type: .improveUserFeedback,
                priority: .medium,
                description: "User feedback integration needs enhancement. Implement more granular feedback mechanisms.",
                expectedImpact: "10-20% better user satisfaction"
            ))
        }
        
        // Recommendation for efficiency
        if improvements.efficiencyGains < 0.2 {
            recommendations.append(LearningRecommendation(
                type: .optimizeDelayTiming,
                priority: .low,
                description: "Delay timing could be more efficient. Analyze optimal delay durations for different scenarios.",
                expectedImpact: "5-15% faster decision making"
            ))
        }
        
        return recommendations
    }
    
    // MARK: - Helper Methods
    
    private func hasTimeBasedImprovement(insights: UncertaintyLearningInsights) -> Bool {
        // Check if there's improvement in time-sensitive scenarios
        return insights.totalScenarios > 10 && insights.improvementRate > 0.4
    }
    
    private func hasContextualImprovement(insights: UncertaintyLearningInsights) -> Bool {
        // Check if contextual factors are being learned effectively
        return insights.averageDelayReduction > 1000 && insights.improvementRate > 0.5
    }
    
    private func hasFalsePositiveLearning(insights: UncertaintyLearningInsights) -> Bool {
        // Check if false positive patterns are being learned
        let falsePositiveRate = userPatterns.getFalsePositiveRate()
        return falsePositiveRate < 0.1 && insights.totalScenarios > 5
    }
    
    private func calculateConfidenceGrowth() -> Double {
        // Analyze confidence improvement over time
        // This would typically look at historical confidence scores
        return 0.15 // Placeholder - 15% confidence growth
    }
    
    private func calculateAccuracyImprovement() -> Double {
        // Calculate accuracy improvement based on feedback
        let analytics = feedbackManager.getAnalytics()
        return analytics.accuracyScore - 0.5 // Improvement from baseline
    }
    
    private func calculateEfficiencyGains(insights: UncertaintyLearningInsights) -> Double {
        // Calculate efficiency gains from delay reduction
        if insights.averageDelayReduction > 0 {
            return min(insights.averageDelayReduction / 10000.0, 0.5) // Cap at 50%
        }
        return 0.0
    }
}

// MARK: - Supporting Types

/// Comprehensive report on uncertainty learning patterns
public struct UncertaintyLearningReport {
    public let totalScenarios: Int
    public let improvementRate: Double
    public let averageDelayReduction: TimeInterval
    public let identifiedPatterns: [UncertaintyLearningPattern]
    public let improvementMetrics: ImprovementMetrics
    public let recommendations: [LearningRecommendation]
    public let generatedAt: Date
    
    /// Summary of key findings
    public var summary: String {
        let patternCount = identifiedPatterns.count
        let improvementPercent = Int(improvementRate * 100)
        let delayReductionSeconds = averageDelayReduction / 1000.0
        
        return """
        Learning Analysis Summary:
        • \(totalScenarios) uncertainty scenarios analyzed
        • \(improvementPercent)% improvement rate achieved
        • \(String(format: "%.1f", delayReductionSeconds))s average delay reduction
        • \(patternCount) learning patterns identified
        • \(recommendations.count) recommendations generated
        """
    }
}

/// Metrics tracking various improvement aspects
public struct ImprovementMetrics {
    public let confidenceGrowth: Double
    public let accuracyImprovement: Double
    public let efficiencyGains: Double
    public let learningVelocity: Double
    
    /// Overall improvement score (0.0 to 1.0)
    public var overallScore: Double {
        return (confidenceGrowth + accuracyImprovement + efficiencyGains + learningVelocity) / 4.0
    }
}

/// Actionable recommendation for improving learning
public struct LearningRecommendation {
    public let type: RecommendationType
    public let priority: RecommendationPriority
    public let description: String
    public let expectedImpact: String
}

/// Types of learning recommendations
public enum RecommendationType {
    case increaseLearningRate
    case focusOnProwlerScenarios
    case improveUserFeedback
    case optimizeDelayTiming
    case enhanceContextualLearning
    case reduceUncertaintyThreshold
}

/// Priority levels for recommendations
public enum RecommendationPriority {
    case high
    case medium
    case low
    
    public var description: String {
        switch self {
        case .high: return "High Priority"
        case .medium: return "Medium Priority"
        case .low: return "Low Priority"
        }
    }
}
import Foundation

// MARK: - User Feedback System for AI Learning
public class UserFeedbackSystem {
    
    // MARK: - Feedback Types
    public enum FeedbackType: String, CaseIterable {
        case falsePositive = "false_positive"
        case falseNegative = "false_negative" 
        case correctAssessment = "correct"
        case threatLevelAdjustment = "threat_adjustment"
        case contextCorrection = "context_correction"
    }
    
    public enum ThreatLevelCorrection: String, CaseIterable {
        case shouldBeLow = "should_be_low"
        case shouldBeStandard = "should_be_standard"
        case shouldBeElevated = "should_be_elevated"
        case shouldBeCritical = "should_be_critical"
    }
    
    // MARK: - Feedback Models
    public struct UserFeedback {
        let id: String
        let eventId: String
        let originalThreatLevel: String
        let originalScore: Double
        let feedbackType: FeedbackType
        let correctedThreatLevel: ThreatLevelCorrection?
        let userComment: String?
        let contextTags: [String]
        let timestamp: Date
        let confidence: Double // User's confidence in their feedback
        
        public init(eventId: String, originalThreatLevel: String, originalScore: Double, 
                   feedbackType: FeedbackType, correctedThreatLevel: ThreatLevelCorrection? = nil,
                   userComment: String? = nil, contextTags: [String] = [], confidence: Double = 1.0) {
            self.id = UUID().uuidString
            self.eventId = eventId
            self.originalThreatLevel = originalThreatLevel
            self.originalScore = originalScore
            self.feedbackType = feedbackType
            self.correctedThreatLevel = correctedThreatLevel
            self.userComment = userComment
            self.contextTags = contextTags
            self.timestamp = Date()
            self.confidence = confidence
        }
    }
    
    public struct FeedbackAnalytics {
        let totalFeedbacks: Int
        let falsePositiveRate: Double
        let falseNegativeRate: Double
        let userSatisfactionScore: Double
        let mostCommonCorrections: [String: Int]
        let improvementTrends: [String: Double]
    }
    
    // MARK: - Learning Weights
    public struct LearningWeights {
        var timeOfDayAdjustment: Double = 0.0
        var locationContextAdjustment: Double = 0.0
        var eventTypeAdjustment: Double = 0.0
        var sequencePatternAdjustment: Double = 0.0
        var environmentalFactorAdjustment: Double = 0.0
        
        mutating func applyFeedback(_ feedback: UserFeedback, eventContext: [String: Any]) {
            let learningRate = 0.1 * feedback.confidence
            
            switch feedback.feedbackType {
            case .falsePositive:
                // Reduce sensitivity for similar contexts
                if let hour = eventContext["hour"] as? Int {
                    timeOfDayAdjustment -= learningRate * 0.1
                }
                if let location = eventContext["location"] as? String {
                    locationContextAdjustment -= learningRate * 0.15
                }
                
            case .falseNegative:
                // Increase sensitivity for similar contexts
                if let hour = eventContext["hour"] as? Int {
                    timeOfDayAdjustment += learningRate * 0.1
                }
                if let location = eventContext["location"] as? String {
                    locationContextAdjustment += learningRate * 0.15
                }
                
            case .threatLevelAdjustment:
                // Fine-tune threat level calculations
                eventTypeAdjustment += learningRate * 0.05
                
            default:
                break
            }
        }
    }
    
    // MARK: - Properties
    private var feedbackHistory: [UserFeedback] = []
    private var learningWeights = LearningWeights()
    private let maxFeedbackHistory = 1000
    
    // MARK: - Public Interface
    public func submitFeedback(_ feedback: UserFeedback, eventContext: [String: Any]) {
        // Store feedback
        feedbackHistory.append(feedback)
        
        // Maintain history limit
        if feedbackHistory.count > maxFeedbackHistory {
            feedbackHistory.removeFirst(feedbackHistory.count - maxFeedbackHistory)
        }
        
        // Apply learning
        learningWeights.applyFeedback(feedback, eventContext: eventContext)
        
        // Log for analytics
        logFeedbackForAnalytics(feedback)
        
        print("📝 User Feedback Received:")
        print("   Type: \(feedback.feedbackType.rawValue)")
        print("   Event: \(feedback.eventId)")
        print("   Original: \(feedback.originalThreatLevel) (\(String(format: "%.1f", feedback.originalScore * 100))%)")
        if let correction = feedback.correctedThreatLevel {
            print("   Correction: \(correction.rawValue)")
        }
        if let comment = feedback.userComment {
            print("   Comment: \(comment)")
        }
        print("   Learning weights updated ✅")
    }
    
    public func getAdjustedScore(baseScore: Double, context: [String: Any]) -> Double {
        var adjustedScore = baseScore
        
        // Apply learned adjustments
        if let hour = context["hour"] as? Int {
            adjustedScore += learningWeights.timeOfDayAdjustment
        }
        
        if let location = context["location"] as? String {
            adjustedScore += learningWeights.locationContextAdjustment
        }
        
        adjustedScore += learningWeights.eventTypeAdjustment
        
        // Ensure score stays within bounds
        return max(0.0, min(1.0, adjustedScore))
    }
    
    public func getFeedbackAnalytics() -> FeedbackAnalytics {
        let total = feedbackHistory.count
        guard total > 0 else {
            return FeedbackAnalytics(totalFeedbacks: 0, falsePositiveRate: 0, falseNegativeRate: 0,
                                   userSatisfactionScore: 0, mostCommonCorrections: [:], improvementTrends: [:])
        }
        
        let falsePositives = feedbackHistory.filter { $0.feedbackType == .falsePositive }.count
        let falseNegatives = feedbackHistory.filter { $0.feedbackType == .falseNegative }.count
        let correct = feedbackHistory.filter { $0.feedbackType == .correctAssessment }.count
        
        let falsePositiveRate = Double(falsePositives) / Double(total)
        let falseNegativeRate = Double(falseNegatives) / Double(total)
        let userSatisfactionScore = Double(correct) / Double(total)
        
        // Most common corrections
        var corrections: [String: Int] = [:]
        for feedback in feedbackHistory {
            if let correction = feedback.correctedThreatLevel {
                corrections[correction.rawValue, default: 0] += 1
            }
        }
        
        return FeedbackAnalytics(
            totalFeedbacks: total,
            falsePositiveRate: falsePositiveRate,
            falseNegativeRate: falseNegativeRate,
            userSatisfactionScore: userSatisfactionScore,
            mostCommonCorrections: corrections,
            improvementTrends: calculateImprovementTrends()
        )
    }
    
    // MARK: - Frontend Integration Helpers
    public func createFeedbackPrompt(for event: [String: Any]) -> FeedbackPrompt {
        return FeedbackPrompt(
            eventId: event["id"] as? String ?? UUID().uuidString,
            threatLevel: event["threat_level"] as? String ?? "UNKNOWN",
            score: event["threat_score"] as? Double ?? 0.0,
            description: event["description"] as? String ?? "Security event detected",
            timestamp: Date(),
            suggestedActions: generateSuggestedActions(for: event)
        )
    }
    
    // MARK: - Private Methods
    private func logFeedbackForAnalytics(_ feedback: UserFeedback) {
        // This would integrate with your analytics system
        print("📊 Analytics: Feedback logged for event \(feedback.eventId)")
    }
    
    private func calculateImprovementTrends() -> [String: Double] {
        // Calculate improvement trends over time
        let recentFeedback = feedbackHistory.suffix(100)
        let olderFeedback = feedbackHistory.prefix(max(0, feedbackHistory.count - 100))
        
        let recentAccuracy = Double(recentFeedback.filter { $0.feedbackType == .correctAssessment }.count) / Double(max(1, recentFeedback.count))
        let olderAccuracy = Double(olderFeedback.filter { $0.feedbackType == .correctAssessment }.count) / Double(max(1, olderFeedback.count))
        
        return [
            "accuracy_trend": recentAccuracy - olderAccuracy,
            "false_positive_trend": calculateFalsePositiveTrend(),
            "user_engagement": Double(feedbackHistory.count)
        ]
    }
    
    private func calculateFalsePositiveTrend() -> Double {
        // Calculate if false positives are decreasing over time
        let recent = feedbackHistory.suffix(50)
        let older = feedbackHistory.dropLast(50).suffix(50)
        
        let recentFP = Double(recent.filter { $0.feedbackType == .falsePositive }.count) / Double(max(1, recent.count))
        let olderFP = Double(older.filter { $0.feedbackType == .falsePositive }.count) / Double(max(1, older.count))
        
        return olderFP - recentFP // Positive means improvement (fewer false positives)
    }
    
    private func generateSuggestedActions(for event: [String: Any]) -> [String] {
        guard let threatLevel = event["threat_level"] as? String else { return [] }
        
        switch threatLevel {
        case "CRITICAL":
            return ["Call authorities", "Activate security system", "Check all entry points"]
        case "ELEVATED":
            return ["Review camera footage", "Increase monitoring", "Notify household"]
        case "STANDARD":
            return ["Monitor situation", "Log for review"]
        default:
            return ["Continue normal monitoring"]
        }
    }
}

// MARK: - Frontend Integration Models
public struct FeedbackPrompt {
    let eventId: String
    let threatLevel: String
    let score: Double
    let description: String
    let timestamp: Date
    let suggestedActions: [String]
    
    public var displayText: String {
        return """
        🚨 Security Alert: \(threatLevel)
        📊 Confidence: \(String(format: "%.1f", score * 100))%
        📝 \(description)
        ⏰ \(DateFormatter.localizedString(from: timestamp, dateStyle: .none, timeStyle: .short))
        
        Was this assessment accurate?
        """
    }
}

// MARK: - Quick Feedback Actions
public extension UserFeedbackSystem {
    
    func markAsFalseAlarm(eventId: String, originalThreatLevel: String, originalScore: Double, reason: String? = nil) {
        let feedback = UserFeedback(
            eventId: eventId,
            originalThreatLevel: originalThreatLevel,
            originalScore: originalScore,
            feedbackType: .falsePositive,
            correctedThreatLevel: .shouldBeLow,
            userComment: reason,
            contextTags: ["false_alarm"],
            confidence: 0.9
        )
        
        submitFeedback(feedback, eventContext: [:])
    }
    
    func markAsCorrect(eventId: String, originalThreatLevel: String, originalScore: Double) {
        let feedback = UserFeedback(
            eventId: eventId,
            originalThreatLevel: originalThreatLevel,
            originalScore: originalScore,
            feedbackType: .correctAssessment,
            userComment: "Assessment was accurate",
            confidence: 1.0
        )
        
        submitFeedback(feedback, eventContext: [:])
    }
    
    func adjustThreatLevel(eventId: String, originalThreatLevel: String, originalScore: Double, 
                          correctedLevel: ThreatLevelCorrection, reason: String? = nil) {
        let feedback = UserFeedback(
            eventId: eventId,
            originalThreatLevel: originalThreatLevel,
            originalScore: originalScore,
            feedbackType: .threatLevelAdjustment,
            correctedThreatLevel: correctedLevel,
            userComment: reason,
            confidence: 0.8
        )
        
        submitFeedback(feedback, eventContext: [:])
    }
}
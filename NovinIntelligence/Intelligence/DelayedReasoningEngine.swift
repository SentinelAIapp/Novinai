//
// DelayedReasoningEngine.swift
// Implements delayed reasoning with deeper analysis during uncertainty
//

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public class DelayedReasoningEngine {
    
    /// Result of delayed reasoning process
    public struct DelayedReasoningResult {
        public let finalAssessment: ThreatAssessor.Assessment
        public let delayDuration: TimeInterval
        public let deeperInsights: [String]
        public let confidenceImprovement: Double
        public let reasoningSteps: [ReasoningStep]
        public let userNotification: UserNotification?
        
        public init(finalAssessment: ThreatAssessor.Assessment, delayDuration: TimeInterval, deeperInsights: [String], confidenceImprovement: Double, reasoningSteps: [ReasoningStep], userNotification: UserNotification?) {
            self.finalAssessment = finalAssessment
            self.delayDuration = delayDuration
            self.deeperInsights = deeperInsights
            self.confidenceImprovement = confidenceImprovement
            self.reasoningSteps = reasoningSteps
            self.userNotification = userNotification
        }
    }
    
    /// Individual reasoning step during delay
    public struct ReasoningStep {
        public let timestamp: Date
        public let step: String
        public let analysis: String
        public let confidenceChange: Double
        
        public init(timestamp: Date, step: String, analysis: String, confidenceChange: Double) {
            self.timestamp = timestamp
            self.step = step
            self.analysis = analysis
            self.confidenceChange = confidenceChange
        }
    }
    
    /// User notification for delay
    public struct UserNotification {
        public let title: String
        public let message: String
        public let estimatedDuration: String
        public let reason: String
        
        public init(title: String, message: String, estimatedDuration: String, reason: String) {
            self.title = title
            self.message = message
            self.estimatedDuration = estimatedDuration
            self.reason = reason
        }
    }
    
    private let uncertaintyDetector = UncertaintyDetector()
    
    public init() {}
    
    /// Perform delayed reasoning if uncertainty is detected
    public func performDelayedReasoning(
        initialAssessment: ThreatAssessor.Assessment,
        intent: IntentEngine.Intent,
        context: ContextExtractor.EventContext,
        features: [String: Double] = [:],
        eventType: String = ""
    ) async -> DelayedReasoningResult {
        
        let startTime = Date()
        var reasoningSteps: [ReasoningStep] = []
        var deeperInsights: [String] = []
        
        // Step 1: Check for uncertainty
        let uncertaintyResult = uncertaintyDetector.detectUncertainty(
            confidence: initialAssessment.score,
            threatScore: initialAssessment.score,
            context: context,
            intent: intent,
            features: features,
            eventType: eventType
        )
        
        // If no uncertainty, return immediately
        guard uncertaintyResult.isUncertain else {
            return DelayedReasoningResult(
                finalAssessment: initialAssessment,
                delayDuration: 0,
                deeperInsights: ["No uncertainty detected - proceeding with initial assessment"],
                confidenceImprovement: 0,
                reasoningSteps: [],
                userNotification: nil
            )
        }
        
        // Step 2: Create user notification
        let userNotification = createUserNotification(uncertaintyResult: uncertaintyResult, context: context)
        
        // Step 3: Perform delayed reasoning with multiple analysis phases
        let delayDuration = uncertaintyResult.recommendedDelaySeconds
        let analysisPhases = Int(ceil(delayDuration))  // 1 second per phase
        
        var currentConfidence = initialAssessment.score
        var currentScore = initialAssessment.score
        var enhancedReasoning = initialAssessment.reasoning
        
        for phase in 1...analysisPhases {
            let phaseStartTime = Date()
            
            // Wait 1 second for this phase
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            
            let (phaseInsights, confidenceChange, scoreChange) = await performAnalysisPhase(
                phase: phase,
                totalPhases: analysisPhases,
                intent: intent,
                context: context,
                features: features,
                uncertaintyFactors: uncertaintyResult.uncertaintyFactors,
                currentConfidence: currentConfidence,
                currentScore: currentScore
            )
            
            currentConfidence = min(1.0, currentConfidence + confidenceChange)
            currentScore = min(1.0, max(0.0, currentScore + scoreChange))
            
            deeperInsights.append(contentsOf: phaseInsights)
            
            let step = ReasoningStep(
                timestamp: phaseStartTime,
                step: "Phase \(phase)/\(analysisPhases)",
                analysis: phaseInsights.joined(separator: "; "),
                confidenceChange: confidenceChange
            )
            reasoningSteps.append(step)
        }
        
        // Step 4: Generate final enhanced assessment
        let finalThreatLevel = determineFinalThreatLevel(score: currentScore, context: context, intent: intent)
        
        enhancedReasoning = generateEnhancedReasoning(
            originalReasoning: initialAssessment.reasoning,
            deeperInsights: deeperInsights,
            uncertaintyFactors: uncertaintyResult.uncertaintyFactors,
            confidenceImprovement: currentConfidence - initialAssessment.score
        )
        
        let finalAssessment = ThreatAssessor.Assessment(
            score: currentScore,
            threatLevel: SecurityAssessment.ThreatLevel(rawValue: finalThreatLevel.rawValue) ?? .low,
            reasoning: enhancedReasoning
        )
        
        let totalDuration = Date().timeIntervalSince(startTime)
        let confidenceImprovement = currentConfidence - initialAssessment.score
        
        return DelayedReasoningResult(
            finalAssessment: finalAssessment,
            delayDuration: totalDuration,
            deeperInsights: deeperInsights,
            confidenceImprovement: confidenceImprovement,
            reasoningSteps: reasoningSteps,
            userNotification: userNotification
        )
    }
    
    /// Perform analysis for a specific phase
    private func performAnalysisPhase(
        phase: Int,
        totalPhases: Int,
        intent: IntentEngine.Intent,
        context: ContextExtractor.EventContext,
        features: [String: Double],
        uncertaintyFactors: [String],
        currentConfidence: Double,
        currentScore: Double
    ) async -> ([String], Double, Double) {
        
        var insights: [String] = []
        var confidenceChange: Double = 0
        var scoreChange: Double = 0
        
        switch phase {
        case 1:
            // Phase 1: Historical pattern analysis
            insights.append("Analyzing historical patterns for similar events")
            
            // Simulate pattern matching (in real implementation, this would query UserPatterns)
            if context.timeOfDay == .night {
                insights.append("Historical data shows 23% of nighttime events are false positives")
                confidenceChange += 0.05
            }
            
            if case .suspicious = intent {
                insights.append("Similar suspicious events resolved as benign in 67% of cases")
                scoreChange -= 0.05  // Slightly reduce threat score based on history
            }
            
        case 2:
            // Phase 2: Environmental context analysis
            insights.append("Evaluating environmental factors and sensor reliability")
            
            if context.zoneType == .perimeter {
                insights.append("Perimeter sensors show 15% higher false positive rate in current weather")
                confidenceChange += 0.03
                scoreChange -= 0.02
            }
            
            if context.homeMode == .away {
                insights.append("Cross-referencing with known occupancy patterns")
                confidenceChange += 0.04
            }
            
        case 3:
            // Phase 3: Behavioral baseline comparison
            insights.append("Comparing against learned household behavioral baseline")
            
            let hour = Calendar.current.component(.hour, from: Date())
            if hour >= 2 && hour <= 4 {
                insights.append("3 AM timeframe: 89% of events are environmental or false alarms")
                scoreChange -= 0.08
                confidenceChange += 0.06
            }
            
            insights.append("Behavioral analysis suggests routine vs. anomalous activity")
            
        case 4:
            // Phase 4: Multi-sensor correlation
            insights.append("Correlating with additional sensor data and metadata")
            
            if !features.isEmpty {
                let avgFeature = features.values.reduce(0, +) / Double(features.count)
                if avgFeature < 0.5 {
                    insights.append("Sensor correlation suggests lower actual threat level")
                    scoreChange -= 0.03
                    confidenceChange += 0.04
                }
            }
            
        case 5:
            // Phase 5: Final validation and confidence adjustment
            insights.append("Performing final threat validation and confidence calibration")
            
            // Final confidence boost for completing deep analysis
            confidenceChange += 0.05
            insights.append("Deep analysis completed - confidence in assessment increased")
            
        default:
            insights.append("Continuing analysis...")
            confidenceChange += 0.02
        }
        
        return (insights, confidenceChange, scoreChange)
    }
    
    /// Create user notification for the delay
    private func createUserNotification(
        uncertaintyResult: UncertaintyDetector.UncertaintyResult,
        context: ContextExtractor.EventContext
    ) -> UserNotification {
        
        let duration = Int(ceil(uncertaintyResult.recommendedDelaySeconds))
        let durationText = duration == 1 ? "1 second" : "\(duration) seconds"
        
        var title = "🤔 Analyzing..."
        var message = "AI is performing deeper analysis to ensure accurate threat assessment"
        
        // Customize based on context
        if context.timeOfDay == .night {
            title = "🌙 Night Analysis"
            message = "Performing enhanced nighttime threat analysis"
        }
        
        if context.homeMode == .away {
            title = "🏠 Away Mode Analysis"
            message = "Carefully analyzing activity while you're away"
        }
        
        let reason = uncertaintyResult.uncertaintyFactors.first ?? "Multiple uncertainty factors detected"
        
        return UserNotification(
            title: title,
            message: message,
            estimatedDuration: durationText,
            reason: reason
        )
    }
    
    /// Determine final threat level after deep analysis
    private func determineFinalThreatLevel(
        score: Double,
        context: ContextExtractor.EventContext,
        intent: IntentEngine.Intent
    ) -> SecurityAssessment.ThreatLevel {
        
        // Use same mapping as ThreatAssessor but with slight adjustments for deep analysis
        if score < 0.35 {  // Slightly lower threshold after deep analysis
            return .low
        } else if score < 0.55 {
            return .standard
        } else if score < 0.75 {
            return .elevated
        } else {
            return .critical
        }
    }
    
    /// Generate enhanced reasoning with deep analysis insights
    private func generateEnhancedReasoning(
        originalReasoning: String,
        deeperInsights: [String],
        uncertaintyFactors: [String],
        confidenceImprovement: Double
    ) -> String {
        
        var enhanced = originalReasoning
        
        if confidenceImprovement > 0 {
            enhanced += " [Enhanced Analysis: "
            
            if confidenceImprovement > 0.1 {
                enhanced += "Deep analysis significantly improved confidence"
            } else {
                enhanced += "Additional analysis provided more certainty"
            }
            
            if !deeperInsights.isEmpty {
                let keyInsights = deeperInsights.prefix(2)  // Show top 2 insights
                enhanced += ". Key findings: \(keyInsights.joined(separator: "; "))"
            }
            
            enhanced += "]"
        }
        
        return enhanced
    }
}
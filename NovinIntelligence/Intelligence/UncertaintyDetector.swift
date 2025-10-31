//
// UncertaintyDetector.swift
// Detects uncertainty in AI assessments and triggers deeper reasoning
//

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public class UncertaintyDetector {
    
    /// Uncertainty detection result
    public struct UncertaintyResult {
        public let isUncertain: Bool
        public let uncertaintyScore: Double
        public let uncertaintyFactors: [String]
        public let recommendedDelaySeconds: Double
        public let reasoning: String
        
        public init(isUncertain: Bool, uncertaintyScore: Double, uncertaintyFactors: [String], recommendedDelaySeconds: Double, reasoning: String) {
            self.isUncertain = isUncertain
            self.uncertaintyScore = uncertaintyScore
            self.uncertaintyFactors = uncertaintyFactors
            self.recommendedDelaySeconds = recommendedDelaySeconds
            self.reasoning = reasoning
        }
    }
    
    /// Thresholds for uncertainty detection
    private struct UncertaintyThresholds {
        static let confidenceThreshold: Double = 0.65  // Below this confidence indicates uncertainty
        static let scoreVarianceThreshold: Double = 0.15  // High variance in scoring indicates uncertainty
        static let contextConflictThreshold: Double = 0.20  // Conflicting contextual signals
        static let patternAmbiguityThreshold: Double = 0.30  // Ambiguous pattern matching
        static let nighttimeBoost: Double = 1.2  // Increase uncertainty sensitivity at night
        static let prowlerScenarioBoost: Double = 1.3  // Extra sensitivity for prowler scenarios
    }
    
    public init() {}
    
    /// Detect uncertainty in an assessment scenario
    public func detectUncertainty(
        confidence: Double,
        threatScore: Double,
        context: ContextExtractor.EventContext,
        intent: IntentEngine.Intent,
        features: [String: Double] = [:],
        eventType: String = ""
    ) -> UncertaintyResult {
        
        var uncertaintyFactors: [String] = []
        var uncertaintyScore: Double = 0.0
        
        // Factor 1: Low confidence
        if confidence < UncertaintyThresholds.confidenceThreshold {
            let confidenceFactor = (UncertaintyThresholds.confidenceThreshold - confidence) / UncertaintyThresholds.confidenceThreshold
            uncertaintyScore += confidenceFactor * 0.4
            uncertaintyFactors.append("Low AI confidence (\(Int(confidence * 100))%)")
        }
        
        // Factor 2: Score near threshold boundaries (indicates borderline cases)
        let threatBoundaries = [0.40, 0.60, 0.80]  // Boundaries between threat levels
        for boundary in threatBoundaries {
            let distance = abs(threatScore - boundary)
            if distance < UncertaintyThresholds.scoreVarianceThreshold {
                let boundaryFactor = (UncertaintyThresholds.scoreVarianceThreshold - distance) / UncertaintyThresholds.scoreVarianceThreshold
                uncertaintyScore += boundaryFactor * 0.25
                uncertaintyFactors.append("Score near threat level boundary (\(String(format: "%.2f", threatScore)))")
                break
            }
        }
        
        // Factor 3: Contextual conflicts
        var contextConflicts = 0
        
        // Night time + suspicious activity = higher uncertainty
        var isSuspiciousIntent = false
        if case .suspicious = intent { isSuspiciousIntent = true }
        if context.timeOfDay == .night && isSuspiciousIntent {
            uncertaintyScore += 0.15
            contextConflicts += 1
            uncertaintyFactors.append("Nighttime suspicious activity requires careful analysis")
        }
        
        // Away mode but low threat score = potential false negative
        if context.homeMode == .away && threatScore < 0.5 {
            uncertaintyScore += 0.10
            contextConflicts += 1
            uncertaintyFactors.append("Activity while away but low threat score")
        }
        
        // Interior zone but not high threat = potential missed threat
        if context.zoneType == .interior && threatScore < 0.7 {
            uncertaintyScore += 0.20
            contextConflicts += 1
            uncertaintyFactors.append("Interior activity with moderate threat level")
        }
        
        // Factor 4: Pattern ambiguity (multiple zones, repeated events)
        if context.zoneCount >= 3 {
            uncertaintyScore += 0.15
            uncertaintyFactors.append("Multi-zone activity pattern")
        }
        
        // Factor 5: Prowler-specific uncertainty detection
        let isProwlerScenario = eventType.lowercased().contains("person") ||
                               eventType.lowercased().contains("motion") ||
                               isSuspiciousIntent
        
        if isProwlerScenario {
            // 3 AM prowler scenario gets extra scrutiny
            let hour = Calendar.current.component(.hour, from: Date())
            if hour >= 2 && hour <= 4 {  // 2 AM - 4 AM window
                uncertaintyScore *= UncertaintyThresholds.prowlerScenarioBoost
                uncertaintyFactors.append("3 AM prowler timeframe requires deeper analysis")
            }
            
            // Nighttime prowler scenarios
            if context.timeOfDay == .night {
                uncertaintyScore *= UncertaintyThresholds.nighttimeBoost
                uncertaintyFactors.append("Nighttime prowler scenario")
            }
        }
        
        // Factor 6: Feature inconsistencies
        if !features.isEmpty {
            let featureValues = Array(features.values)
            if featureValues.count > 1 {
                let mean = featureValues.reduce(0, +) / Double(featureValues.count)
                let variance = featureValues.map { pow($0 - mean, 2) }.reduce(0, +) / Double(featureValues.count)
                
                if variance > 0.1 {  // High variance in features
                    uncertaintyScore += min(variance, 0.2)
                    uncertaintyFactors.append("Inconsistent feature signals")
                }
            }
        }
        
        // Cap uncertainty score
        uncertaintyScore = min(uncertaintyScore, 1.0)
        
        // Determine if uncertain (threshold: 0.3)
        let isUncertain = uncertaintyScore >= 0.3
        
        // Calculate recommended delay (0-5 seconds based on uncertainty)
        let recommendedDelay = isUncertain ? min(5.0, uncertaintyScore * 5.0) : 0.0
        
        // Generate reasoning
        let reasoning = generateUncertaintyReasoning(
            isUncertain: isUncertain,
            uncertaintyScore: uncertaintyScore,
            factors: uncertaintyFactors,
            context: context,
            intent: intent
        )
        
        return UncertaintyResult(
            isUncertain: isUncertain,
            uncertaintyScore: uncertaintyScore,
            uncertaintyFactors: uncertaintyFactors,
            recommendedDelaySeconds: recommendedDelay,
            reasoning: reasoning
        )
    }
    
    /// Generate human-readable reasoning for uncertainty detection
    private func generateUncertaintyReasoning(
        isUncertain: Bool,
        uncertaintyScore: Double,
        factors: [String],
        context: ContextExtractor.EventContext,
        intent: IntentEngine.Intent
    ) -> String {
        
        if !isUncertain {
            return "AI assessment is confident - no additional analysis needed"
        }
        
        var reasoning = "🤔 AI detected uncertainty (score: \(String(format: "%.2f", uncertaintyScore))). "
        
        if factors.count == 1 {
            reasoning += "Primary concern: \(factors[0]). "
        } else if factors.count > 1 {
            reasoning += "Multiple concerns detected: \(factors.joined(separator: ", ")). "
        }
        
        reasoning += "Initiating deeper analysis to ensure accurate threat assessment."
        
        // Add context-specific guidance
        if context.timeOfDay == .night {
            reasoning += " Nighttime scenarios require extra caution."
        }
        
        if case .suspicious = intent {
            reasoning += " Suspicious activity warrants thorough evaluation."
        }
        
        return reasoning
    }
}
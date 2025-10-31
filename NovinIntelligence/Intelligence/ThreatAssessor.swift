//
// ThreatAssessor.swift
// Assess threat level based on intent and context
//

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public struct ThreatAssessor {
    
    public struct Assessment {
        public let score: Double
        public let threatLevel: SecurityAssessment.ThreatLevel
        public let reasoning: String
        
        public init(score: Double, threatLevel: SecurityAssessment.ThreatLevel, reasoning: String) {
            self.score = score
            self.threatLevel = threatLevel
            self.reasoning = reasoning
        }
    }
    
    /// Enhanced assessment with uncertainty detection and delayed reasoning
    public static func assessWithDelayedReasoning(
        intent: IntentEngine.Intent, 
        context: ContextExtractor.EventContext,
        features: [String: Double] = [:],
        eventType: String = ""
    ) async -> Assessment {
        
        // First, get the initial assessment
        let initialAssessment = assess(intent: intent, context: context)
        
        // Check if this is a prowler scenario that might benefit from delayed reasoning
        let isSuspiciousIntent: Bool = {
            if case .suspicious = intent { return true } else { return false }
        }()
        let isProwlerScenario = eventType.lowercased().contains("person") ||
                               eventType.lowercased().contains("motion") ||
                               isSuspiciousIntent
        
        // Only apply delayed reasoning for prowler scenarios or when explicitly requested
        guard isProwlerScenario else {
            return initialAssessment
        }
        
        // Apply delayed reasoning
        let delayedReasoningEngine = DelayedReasoningEngine()
        let delayedResult = await delayedReasoningEngine.performDelayedReasoning(
            initialAssessment: initialAssessment,
            intent: intent,
            context: context,
            features: features,
            eventType: eventType
        )
        
        // Return enhanced assessment with delayed reasoning results
        return Assessment(
            score: delayedResult.finalAssessment.score,
            threatLevel: delayedResult.finalAssessment.threatLevel,
            reasoning: delayedResult.finalAssessment.reasoning
        )
    }
    
    public static func assess(intent: IntentEngine.Intent, context: ContextExtractor.EventContext) -> Assessment {
        var score: Double
        var reasoning: String
        
        switch intent {
        case .resident(let conf):
            score = 0.20
            reasoning = "Resident identified (confidence: \(Int(conf * 100))%)"
            
        case .delivery(let conf):
            score = 0.35
            reasoning = "Delivery person detected (confidence: \(Int(conf * 100))%)"
            

        case .maintenance(let conf):
            score = 0.50
            reasoning = "Maintenance worker detected (confidence: \(Int(conf * 100))%)"
            
        case .social(let conf):
            score = 0.1
            reasoning = "Social visit by known person (confidence: \(Int(conf * 100))%)"

        case .passingBy(let conf):
            score = 0.1
            reasoning = "Social visit by known person (confidence: \(Int(conf * 100))%)"
            
        case .suspicious(let conf):
            // Start at elevated
            score = 0.65
            var riskFactors: [String] = []
            var proactiveActions: [String] = []
            
            // Build proactive reasoning
            reasoning = " PROACTIVE THREAT ASSESSMENT: "
            
            // Time-based risk analysis
            if context.timeOfDay == .night {
                score *= 1.20
                riskFactors.append("nighttime activity (3x higher crime risk)")
                proactiveActions.append("immediate visual verification required")
            }
            
            // Home occupancy analysis - LOWER RISK if home mode + daytime
            if context.homeMode == .away {
                score *= 1.15
                riskFactors.append("unoccupied property (prime target)")
                proactiveActions.append("activate perimeter monitoring")
            } else if context.homeMode == .home && context.timeOfDay == .daytime {
                // Home mode + daytime = expected activity, reduce suspicion
                score *= 0.50  // Reduce by half - interior motion is normal during home hours
                riskFactors.append("activity during normal home hours (lower concern)")
            }
            
            // Location-based threat escalation
            // BUT: Only if property is away or nighttime - don't penalize interior during home mode + daytime
            if context.zoneType == .interior {
                if context.homeMode == .away || context.timeOfDay == .night {
                    // Interior during away mode or night = high concern
                    score *= 1.25
                    riskFactors.append("interior access (breach confirmed)")
                    proactiveActions.append("immediate intervention protocols")
                } else {
                    // Interior during home mode + daytime = normal, just note it
                    riskFactors.append("interior motion detected (expected during home hours)")
                }
            } else if context.zoneType == .perimeter {
                riskFactors.append("perimeter breach (pre-intrusion phase)")
                proactiveActions.append("track movement patterns")
            }
            
            // Multi-zone activity analysis
            if context.zoneCount >= 3 {
                score *= 1.15
                riskFactors.append("systematic reconnaissance")
                proactiveActions.append("pattern analysis for intent")
            }
            // Fast Prowler Escalation: loitering across multiple zones
            if context.activityType == .loitering && context.zoneCount >= 2 {
                score = max(score, 0.85)
                riskFactors.append("prowler pattern across multiple zones")
                proactiveActions.append("escalate to critical if pattern persists")
            }

            // Home non-night quick-burst entry-adjacent activity: keep Standard, don't escalate
            let locLower = context.location.lowercased()
            if context.homeMode == .home &&
               context.timeOfDay != .night &&
               context.zoneType == .perimeter &&
               context.eventSpanSeconds > 0 && context.eventSpanSeconds <= 30 &&
               (locLower.contains("front_door") || locLower.contains("window") || locLower.contains("door")) {
                // Clamp into Standard band
                if score < 0.45 { score = 0.45 }
                if score > 0.59 { score = 0.59 }
                riskFactors.append("quick entry-adjacent activity near perimeter while home")
                proactiveActions.append("non-escalating verification; hold at standard")
            }
            
            // Build comprehensive reasoning
            reasoning += "Detected unknown individual with \(riskFactors.joined(separator: ", ")). "
            reasoning += "PROACTIVE RESPONSE: \(proactiveActions.joined(separator: ", ")). "
            reasoning += "Risk escalation factors: \(riskFactors.count) indicators. "
            reasoning += "Confidence: \(Int(conf * 100))%"
            
        case .breakIn(let conf):
            score = 0.90
            reasoning = "Forced entry detected"

        case .emergency(let conf):
            let c = max(0.0, min(1.0, conf))
            if c >= 0.85 {
                score = 0.95
            } else if c >= 0.60 {
                score = 0.75
            } else {
                score = 0.50
            }
            reasoning = "Emergency event detected (confidence: \(Int(c * 100))%)"
        }
        
        // Environmental override
        if context.isEnvironmental {
            score *= 0.30
            reasoning = "Environmental event: " + reasoning
        }
        
        score = min(1.0, score)
        
        // Map to threat level
        let threatLevel: SecurityAssessment.ThreatLevel
        if score < 0.40 {
            threatLevel = .low
        } else if score < 0.60 {
            threatLevel = .standard
        } else if score < 0.80 {
            threatLevel = .elevated
        } else {
            threatLevel = .critical
        }
        
        return Assessment(
            score: score,
            threatLevel: threatLevel,
            reasoning: reasoning
        )
    }
}


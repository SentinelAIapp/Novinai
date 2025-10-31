//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// BayesianModels.swift
// Bayesian probability models for intelligent threat assessment
// Replaces hardcoded thresholds with probabilistic reasoning

import Foundation

@available(iOS 15.0, macOS 12.0, *)
struct BayesianContextModel {
    /// Calculate P(threat | home_mode, event_type, time, duration, confidence, metadata)
    /// Uses Bayes' theorem: P(A|B) = P(B|A) * P(A) / P(B)
    func calculateThreatProbability(
        homeMode: HomeMode,
        eventType: EventType,
        hour: Int,
        duration: Double,
        confidence: Double,
        metadata: [String: Any]
    ) -> Double {
        // Prior: Base threat probability for this event type
        let priorThreat = getEventTypePrior(eventType: eventType)
        
        // Likelihood: P(observations | threat exists)
        let likelihoodIfThreat = calculateLikelihoodIfThreat(
            homeMode: homeMode,
            eventType: eventType,
            hour: hour,
            duration: duration,
            confidence: confidence,
            metadata: metadata
        )
        
        // Likelihood: P(observations | no threat)
        let likelihoodIfNoThreat = calculateLikelihoodIfNoThreat(
            homeMode: homeMode,
            eventType: eventType,
            hour: hour,
            duration: duration,
            confidence: confidence,
            metadata: metadata
        )
        
        // Bayesian update
        let numerator = likelihoodIfThreat * priorThreat
        let denominator = numerator + (likelihoodIfNoThreat * (1.0 - priorThreat))
        
        return denominator > 0 ? numerator / denominator : priorThreat
    }
    
    private func getEventTypePrior(eventType: EventType) -> Double {
        switch eventType {
        case .person: return 0.40  // 40% base suspicion for unknown people
        case .motion: return 0.15  // 15% base - most motion is benign
        case .doorbell, .doorbellChime: return 0.10  // 10% - usually deliveries
        case .doorOpen: return 0.35  // 35% - depends on context
        case .glassbreak: return 0.85  // 85% - rarely benign
        case .smoke, .smokeDetected, .co2, .water, .waterLeak: return 0.70  // 70% - emergencies
        case .forcedEntry: return 0.95  // 95% - almost always threat
        case .pet: return 0.05  // 5% - usually actually pets
        default: return 0.20  // 20% default for other types
        }
    }
    
    private func calculateLikelihoodIfThreat(
        homeMode: HomeMode,
        eventType: EventType,
        hour: Int,
        duration: Double,
        confidence: Double,
        metadata: [String: Any]
    ) -> Double {
        var likelihood = 0.5  // Neutral base
        
        // Home mode impact on threat likelihood
        switch homeMode {
        case .away, .vacation:
            likelihood += 0.35  // High likelihood if away
        case .sleep, .night:
            likelihood += 0.20  // Medium if sleeping
        case .home:
            likelihood += 0.05  // Low if home (but not zero)
        }
        
        // Time of day impact
        let isNight = hour >= 22 || hour < 6
        let isLateNight = hour >= 21 || hour < 6
        if isNight { likelihood += 0.20 }
        else if isLateNight { likelihood += 0.10 }
        
        // Duration impact (longer = more suspicious for people)
        if eventType == .person || eventType.isMotionBased {
            if duration > 60 { likelihood += 0.20 }  // Loitering
            else if duration > 30 { likelihood += 0.10 }
            else if duration < 5 { likelihood -= 0.05 }  // Quick = delivery
        }
        
        // Confidence impact (threats tend to have clear signatures)
        if confidence > 0.85 { likelihood += 0.15 }
        else if confidence < 0.50 { likelihood -= 0.10 }
        
        // Metadata signals
        if hasToolMarks(metadata) { likelihood += 0.25 }
        if hasWhispers(metadata) { likelihood += 0.20 }
        if hasValuableInterest(metadata) { likelihood += 0.20 }
        if hasLoiteringBehavior(metadata) { likelihood += 0.15 }
        
        return min(0.95, max(0.05, likelihood))
    }
    
    private func calculateLikelihoodIfNoThreat(
        homeMode: HomeMode,
        eventType: EventType,
        hour: Int,
        duration: Double,
        confidence: Double,
        metadata: [String: Any]
    ) -> Double {
        var likelihood = 0.5  // Neutral base
        
        // Benign events are common when home
        if homeMode == .home { likelihood += 0.30 }
        
        // Daytime = more benign activity
        if hour >= 8 && hour < 20 { likelihood += 0.20 }
        
        // Delivery patterns
        if eventType == .doorbell && hour >= 9 && hour < 19 {
            likelihood += 0.35  // High likelihood of delivery
        }
        
        // Quick events = likely deliveries
        if duration > 0 && duration < 15 && eventType.isMotionBased {
            likelihood += 0.25
        }
        
        // Low confidence = sensor noise
        if confidence < 0.40 { likelihood += 0.30 }
        
        // Pet patterns
        if eventType == .pet { likelihood += 0.40 }
        
        // Environmental flag
        if metadata["environmental"] as? Bool == true {
            likelihood += 0.40
        }
        
        return min(0.95, max(0.05, likelihood))
    }
    
    // Helper methods for metadata signals
    private func hasToolMarks(_ metadata: [String: Any]) -> Bool {
        let metaStr = (metadata.keys.joined() + metadata.values.compactMap { String(describing: $0) }.joined()).lowercased()
        return ["tool", "pry", "force", "crack"].contains(where: { metaStr.contains($0) })
    }
    
    private func hasWhispers(_ metadata: [String: Any]) -> Bool {
        let metaStr = (metadata.keys.joined() + metadata.values.compactMap { String(describing: $0) }.joined()).lowercased()
        return ["whisper", "quiet", "stealth", "creep"].contains(where: { metaStr.contains($0) })
    }
    
    private func hasValuableInterest(_ metadata: [String: Any]) -> Bool {
        let metaStr = (metadata.keys.joined() + metadata.values.compactMap { String(describing: $0) }.joined()).lowercased()
        return ["valuable", "safe", "jewelry", "drawer", "cabinet"].contains(where: { metaStr.contains($0) })
    }
    
    private func hasLoiteringBehavior(_ metadata: [String: Any]) -> Bool {
        let pattern = (metadata["pattern"] as? String ?? "").lowercased()
        return pattern.contains("loiter") || pattern.contains("linger")
    }
}

@available(iOS 15.0, macOS 12.0, *)
struct BayesianTimeModel {
    /// Calculate P(threat | hour, day_of_week, event_type)
    func calculateTimeThreatProbability(hour: Int, eventType: EventType, isWeekend: Bool) -> Double {
        // Prior: Base threat probability for time of day
        let priorThreat = getTimePrior(hour: hour, isWeekend: isWeekend)
        
        // Likelihood of seeing this event if threat
        let likelihoodIfThreat = getEventTimeLikelihoodIfThreat(eventType: eventType, hour: hour)
        
        // Likelihood of seeing this event if no threat
        let likelihoodIfNoThreat = getEventTimeLikelihoodIfNoThreat(eventType: eventType, hour: hour)
        
        // Bayesian update
        let numerator = likelihoodIfThreat * priorThreat
        let denominator = numerator + (likelihoodIfNoThreat * (1.0 - priorThreat))
        
        return denominator > 0 ? numerator / denominator : priorThreat
    }
    
    private func getTimePrior(hour: Int, isWeekend: Bool) -> Double {
        // Deep night (midnight-5am): Higher threat probability
        if hour >= 0 && hour < 5 { return 0.35 }
        
        // Late night (9pm-midnight): Medium-high
        if hour >= 21 { return 0.25 }
        
        // Evening (6pm-9pm): Medium
        if hour >= 18 && hour < 21 { return 0.15 }
        
        // Daytime (8am-6pm): Low
        if hour >= 8 && hour < 18 { return 0.08 }
        
        // Early morning (5am-8am): Low-medium
        return 0.12
    }
    
    private func getEventTimeLikelihoodIfThreat(eventType: EventType, hour: Int) -> Double {
        // Intruders prefer night
        if hour >= 22 || hour < 6 {
            return 0.80  // High likelihood for nighttime threats
        } else if hour >= 18 || hour < 8 {
            return 0.50  // Medium for dawn/dusk
        } else {
            return 0.30  // Lower during day
        }
    }
    
    private func getEventTimeLikelihoodIfNoThreat(eventType: EventType, hour: Int) -> Double {
        // Benign activity peaks during business hours
        if hour >= 9 && hour < 19 {
            // Delivery window
            if eventType == .doorbell || eventType == .person {
                return 0.85  // Very likely benign
            }
            return 0.70  // Generally benign
        } else if hour >= 6 && hour < 22 {
            return 0.50  // Moderate benign activity
        } else {
            return 0.20  // Low benign activity at night
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
struct BayesianBehaviorModel {
    /// Calculate P(threat | behavior_pattern, context)
    func calculateBehaviorThreatProbability(
        duration: Double,
        loitering: Bool,
        toolMarks: Bool,
        whispers: Bool,
        valuables: Bool,
        confidence: Double
    ) -> Double {
        // Prior: Base threat from behavior
        let priorThreat = 0.20  // 20% base suspicion
        
        // Evidence accumulation (independent factors)
        var threatEvidence: Double = 0.0
        var benignEvidence: Double = 0.0
        
        // Duration analysis
        if duration > 60 {
            threatEvidence += 0.30  // Long loitering
        } else if duration < 10 {
            benignEvidence += 0.25  // Quick = delivery
        }
        
        // Behavioral flags
        if loitering { threatEvidence += 0.35 }
        if toolMarks { threatEvidence += 0.40 }
        if whispers { threatEvidence += 0.35 }
        if valuables { threatEvidence += 0.30 }
        
        // High confidence in behavior detection
        if confidence > 0.80 {
            // Amplify whichever direction we're leaning
            if threatEvidence > benignEvidence {
                threatEvidence *= 1.2
            } else {
                benignEvidence *= 1.2
            }
        }
        
        // Calculate posterior using likelihood ratio
        let likelihoodRatio = (1.0 + threatEvidence) / (1.0 + benignEvidence)
        let posteriorOdds = (priorThreat / (1.0 - priorThreat)) * likelihoodRatio
        let posterior = posteriorOdds / (1.0 + posteriorOdds)
        
        return min(0.95, max(0.05, posterior))
    }
}

@available(iOS 15.0, macOS 12.0, *)
struct BayesianIdentityModel {
    /// Calculate P(threat | known_face, suspicious_behavior, context)
    func calculateIdentityThreatProbability(
        isKnown: Bool,
        hasSuspiciousBehavior: Bool,
        homeMode: HomeMode,
        hour: Int,
        eventType: EventType
    ) -> Double {
        if isKnown {
            // Known person: Low prior threat
            let priorThreat = 0.05  // 5% base threat for known people
            
            if hasSuspiciousBehavior {
                // Even known people can act suspiciously
                // P(suspicious behavior | known person is threat) = 0.90
                // P(suspicious behavior | known person benign) = 0.10
                let likelihoodIfThreat = 0.90
                let likelihoodIfBenign = 0.10
                
                let numerator = likelihoodIfThreat * priorThreat
                let denominator = numerator + (likelihoodIfBenign * (1.0 - priorThreat))
                
                return denominator > 0 ? numerator / denominator : priorThreat
            } else {
                // Known person, no suspicious behavior
                return 0.02  // 2% - very low threat
            }
        } else {
            // Unknown person: Higher prior threat
            var priorThreat = 0.50  // 50% base threat for unknown people
            
            // Context adjustments
            if homeMode == .away || homeMode == .vacation {
                priorThreat = 0.75  // 75% if nobody should be home
            } else if homeMode == .home {
                priorThreat = 0.25  // 25% if someone is home (could be visitor)
            }
            
            // Time adjustment
            if hour >= 22 || hour < 6 {
                priorThreat = min(0.90, priorThreat + 0.25)  // Nighttime unknown = very suspicious
            }
            
            if hasSuspiciousBehavior {
                // Unknown + suspicious = very high threat
                // P(suspicious | threat) = 0.85
                // P(suspicious | benign) = 0.15
                let likelihoodIfThreat = 0.85
                let likelihoodIfBenign = 0.15
                
                let numerator = likelihoodIfThreat * priorThreat
                let denominator = numerator + (likelihoodIfBenign * (1.0 - priorThreat))
                
                return min(0.95, denominator > 0 ? numerator / denominator : priorThreat)
            } else {
                // Unknown but no suspicious behavior (might be delivery)
                return priorThreat
            }
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
struct BayesianEnvironmentalModel {
    /// Calculate P(real_event | environmental_flag, event_type, confidence)
    func calculateRealEventProbability(
        hasEnvironmentalFlag: Bool,
        eventType: EventType,
        confidence: Double,
        metadata: [String: Any]
    ) -> Double {
        if hasEnvironmentalFlag {
            // Prior: If flagged as environmental, likely not real threat
            let priorReal = 0.15  // 15% chance it's actually real
            
            // But high confidence + certain event types override
            if eventType.isEmergency && confidence > 0.80 {
                return 0.85  // Emergency with high confidence = probably real
            }
            
            // Likelihood of high confidence if real event
            let likelihoodIfReal = confidence > 0.70 ? 0.70 : 0.30
            
            // Likelihood of high confidence if false alarm
            let likelihoodIfFalse = confidence > 0.70 ? 0.20 : 0.80
            
            let numerator = likelihoodIfReal * priorReal
            let denominator = numerator + (likelihoodIfFalse * (1.0 - priorReal))
            
            return denominator > 0 ? numerator / denominator : priorReal
        } else {
            // No environmental flag: high probability of real event
            return 0.85
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
struct BayesianPetModel {
    /// Calculate P(pet | motion_pattern, neural_confidence, time, home_mode)
    func calculatePetProbability(
        neuralSaysIntruder: Bool,
        neuralConfidence: Double,
        homeMode: HomeMode,
        hour: Int
    ) -> Double {
        // If neural network is confident about intruder, trust it
        if neuralSaysIntruder && neuralConfidence > 0.75 {
            // P(actually pet | neural says intruder with high confidence) = very low
            return 0.10  // 10% chance it's actually a pet
        }
        
        // Prior: Labeled as pet
        var priorPet = 0.80  // 80% base - usually correct
        
        // Context adjustments
        if homeMode == .away || homeMode == .vacation {
            // If nobody home, less likely to be pet (unless pet is alone)
            priorPet = 0.60
        }
        
        // Time adjustments (pets sleep at night too)
        if hour >= 22 || hour < 6 {
            priorPet *= 0.85  // Slightly less likely at night
        }
        
        // Neural confidence in "not intruder"
        if !neuralSaysIntruder {
            // Neural agrees it's not intruder
            let likelihoodIfPet = 0.90
            let likelihoodIfIntruder = 0.20
            
            let numerator = likelihoodIfPet * priorPet
            let denominator = numerator + (likelihoodIfIntruder * (1.0 - priorPet))
            
            return denominator > 0 ? numerator / denominator : priorPet
        }
        
        return priorPet
    }
}

@available(iOS 15.0, macOS 12.0, *)
struct BayesianRoutineModel {
    /// Calculate P(threat | matches_routine, confidence_of_match, time)
    func calculateThreatGivenRoutine(
        matchesRoutine: Bool,
        routineConfidence: Double,
        eventType: EventType,
        hour: Int
    ) -> Double {
        if matchesRoutine && routineConfidence > 0.75 {
            // High-confidence routine match
            // Prior: If it matches a learned routine, low threat
            let priorThreat = 0.08  // 8% threat if matches routine
            
            // But still check if it makes sense
            // Routines at unusual hours are suspicious
            if hour >= 22 || hour < 6 {
                // Routine at night? Less confident
                return priorThreat * 2.0  // Increase to 16%
            }
            
            return priorThreat
        } else {
            // Doesn't match routine: neutral (defer to other factors)
            return 0.50  // 50% neutral
        }
    }
}


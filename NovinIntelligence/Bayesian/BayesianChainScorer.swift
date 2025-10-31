//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// BayesianChainScorer.swift
// Bayesian probability-based chain pattern scoring
// Replaces fixed threatDelta with P(pattern_real | events, timing, context)

import Foundation

@available(iOS 15.0, macOS 12.0, *)
struct BayesianChainScorer {
    
    /// Calculate P(pattern_real | events, timing, context)
    /// Returns probability that detected pattern is a real threat vs. coincidence
    func calculatePatternProbability(
        pattern: String,
        eventCount: Int,
        timeSpan: Double,
        zoneCount: Int,
        homeMode: HomeMode,
        isNight: Bool,
        avgConfidence: Double
    ) -> Double {
        // Prior: Base probability that pattern is real
        let priorReal = getPatternPrior(pattern: pattern)
        
        // Likelihood: P(observations | pattern is real)
        let likelihoodIfReal = calculateLikelihoodIfRealPattern(
            pattern: pattern,
            eventCount: eventCount,
            timeSpan: timeSpan,
            zoneCount: zoneCount,
            homeMode: homeMode,
            isNight: isNight,
            avgConfidence: avgConfidence
        )
        
        // Likelihood: P(observations | pattern is coincidence)
        let likelihoodIfCoincidence = calculateLikelihoodIfCoincidence(
            pattern: pattern,
            eventCount: eventCount,
            timeSpan: timeSpan,
            zoneCount: zoneCount,
            homeMode: homeMode,
            isNight: isNight,
            avgConfidence: avgConfidence
        )
        
        // Bayesian update
        let numerator = likelihoodIfReal * priorReal
        let denominator = numerator + (likelihoodIfCoincidence * (1.0 - priorReal))
        
        return denominator > 0 ? numerator / denominator : priorReal
    }
    
    private func getPatternPrior(pattern: String) -> Double {
        switch pattern.lowercased() {
        case "package_delivery":      return 0.75  // ✅ Higher to prevent intrusion from winning
        case "intrusion_roam":        return 0.55
        case "prowler_activity":      return 0.45
        case "forced_entry":          return 0.85
        case "pet_false_positive":    return 0.80
        case "environmental_event":   return 0.55
        case "oscillating_signal":    return 0.75
        case "suspicious_loitering":  return 0.50
        default:                      return 0.40
        }
    }
    
    // ✅ ADD THESE HELPER FUNCTIONS
    
    private func clamp01(_ x: Double) -> Double { 
        max(0.0, min(1.0, x)) 
    }
    
    private func calculateLikelihoodIfRealPattern(
        pattern: String,
        eventCount: Int,
        timeSpan: Double,
        zoneCount: Int,
        homeMode: HomeMode,
        isNight: Bool,
        avgConfidence: Double
    ) -> Double {
        let ec = max(1, min(eventCount, 12))
        let normalizedEvents = Double(ec) / 12.0
        let shortSpanScore = clamp01(1.0 - (timeSpan / 180.0))  // <3 min better
        let tightZones = clamp01(1.0 - Double(max(0, zoneCount - 1)) / 3.0)  // single-zone best
        let conf = clamp01(avgConfidence)
        
        var base = 0.5
        
        switch pattern.lowercased() {
        case "package_delivery":
            // ✅ Compact, single zone, decent confidence → very high
            base = 0.35 + 0.25 * shortSpanScore + 0.25 * tightZones + 0.15 * conf
            // Deliveries less likely deep night but still happen
            if isNight { base -= 0.07 }
            
        case "intrusion_roam":
            // ✅ Longer span, multi-zone roaming, night → high
            let longSpan = clamp01((timeSpan - 90.0) / 600.0)  // >1.5 min ramps up
            let roamZones = clamp01(Double(max(0, zoneCount - 1)) / 4.0)
            base = 0.25 + 0.30 * longSpan + 0.25 * roamZones + 0.10 * (isNight ? 1.0 : 0.0) + 0.10 * conf
            
        case "suspicious_loitering":
            // ✅ Medium span near one zone, esp. at night
            let mediumSpan = clamp01(abs(timeSpan - 120.0) / 120.0)  // best near ~2 min
            base = 0.25 + 0.25 * (1.0 - mediumSpan) + 0.20 * tightZones + 0.20 * (isNight ? 1.0 : 0.0) + 0.10 * conf
            
        case "prowler_activity":
            // ✅ Multiple passes across zones at night
            let passes = normalizedEvents
            base = 0.25 + 0.25 * passes + 0.25 * (isNight ? 1.0 : 0.0) + 0.15 * (1.0 - tightZones) + 0.10 * conf
            
        case "forced_entry":
            // ✅ Short span, high confidence
            base = 0.60 + 0.20 * conf + 0.10 * shortSpanScore + 0.10 * (isNight ? 0.05 : 0.0)
            
        default:
            base = 0.50 * shortSpanScore + 0.30 * tightZones + 0.20 * conf
        }
        
        // Home mode influence
        switch homeMode {
        case .away:
            if pattern.lowercased() == "package_delivery" { base -= 0.03 }
            if pattern.lowercased().contains("intrusion") || pattern.lowercased().contains("prowler") { base += 0.05 }
        default: break
        }
        
        return clamp01(base)
    }
    
    private func calculateLikelihoodIfCoincidence(
        pattern: String,
        eventCount: Int,
        timeSpan: Double,
        zoneCount: Int,
        homeMode: HomeMode,
        isNight: Bool,
        avgConfidence: Double
    ) -> Double {
        // ✅ Coincidence is low confidence, very short, single signal
        let veryShort = clamp01(1.0 - (timeSpan / 20.0))  // <20s looks coincidental
        let lowConf = clamp01(1.0 - avgConfidence)
        let singleSignal = zoneCount <= 1 ? 0.6 : 0.2
        
        var base = 0.20 + 0.40 * veryShort + 0.30 * lowConf + 0.10 * singleSignal
        
        // Nighttime lowers coincidence for threat patterns
        if isNight && (pattern.lowercased().contains("intrusion") || pattern.lowercased().contains("prowler")) {
            base -= 0.05
        }
        
        return clamp01(base)
    }
}

// MARK: - Pattern Learning State

@available(iOS 15.0, macOS 12.0, *)
struct PatternLearningState: Codable {
    var patternName: String
    var realCount: Int = 0  // User confirmed it was real
    var falseCount: Int = 0  // User dismissed as false
    
    /// Bayesian pattern reliability
    func getReliability() -> Double {
        let total = realCount + falseCount
        guard total >= 3 else { return 0.50 }  // Neutral if insufficient data
        
        let alpha = Double(realCount) + 1.0
        let beta = Double(falseCount) + 1.0
        return alpha / (alpha + beta)
    }
}

@available(iOS 15.0, macOS 12.0, *)
class PatternLearner {
    private var patterns: [String: PatternLearningState] = [:]
    private let storageKey = "com.novinintelligence.pattern.learning"
    
    static let shared = PatternLearner()
    
    private init() {
        load()
    }
    
    func recordPattern(name: String, wasReal: Bool) {
        if var state = patterns[name] {
            if wasReal {
                state.realCount += 1
            } else {
                state.falseCount += 1
            }
            patterns[name] = state
        } else {
            patterns[name] = PatternLearningState(
                patternName: name,
                realCount: wasReal ? 1 : 0,
                falseCount: wasReal ? 0 : 1
            )
        }
        save()
    }
    
    func getReliability(for pattern: String) -> Double? {
        return patterns[pattern]?.getReliability()
    }
    
    private func save() {
        if let encoded = try? JSONEncoder().encode(patterns) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }
    
    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: PatternLearningState].self, from: data) else {
            return
        }
        patterns = decoded
    }
}






//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// BayesianRuleEngine.swift
// Adaptive rule engine with Bayesian confidence weighting
// Rules learn their effectiveness from user feedback

import Foundation

@available(iOS 15.0, macOS 12.0, *)
struct BayesianRule: Codable {
    let name: String
    let conditions: [String]
    var priorWeight: Double  // Starting weight (from domain expertise)
    var successCount: Int = 0
    var failureCount: Int = 0
    var lastUpdated: Date = Date()
    
    /// Bayesian adaptive weight: P(correct | rule_fires, context)
    func calculateAdaptiveWeight(context: [String: Any]) -> Double {
        let totalSamples = successCount + failureCount
        
        guard totalSamples >= 3 else {
            // Not enough data: use prior weight
            return priorWeight
        }
        
        // Calculate empirical accuracy
        let accuracy = Double(successCount) / Double(totalSamples)
        
        // Confidence in accuracy increases with sample count
        // Beta distribution: posterior mean with pseudocounts
        let alpha = Double(successCount) + 1.0  // Add pseudocount
        let beta = Double(failureCount) + 1.0
        let posteriorMean = alpha / (alpha + beta)
        
        // Blend prior weight with learned accuracy
        // More samples = more weight on learned, fewer samples = more weight on prior
        let sampleWeight = min(1.0, Double(totalSamples) / 20.0)  // Cap at 20 samples
        let blendedAccuracy = (priorWeight * (1.0 - sampleWeight)) + (posteriorMean * sampleWeight)
        
        // Convert accuracy to weight multiplier
        // High accuracy (0.9) → 1.5x weight, Low accuracy (0.3) → 0.5x weight
        return priorWeight * (0.5 + blendedAccuracy * 1.0)
    }
    
    /// Get confidence interval for this rule's effectiveness
    func getConfidenceInterval() -> (lower: Double, upper: Double) {
        let totalSamples = successCount + failureCount
        guard totalSamples >= 5 else {
            return (0.0, 1.0)  // Wide interval - low confidence
        }
        
        let alpha = Double(successCount) + 1.0
        let beta = Double(failureCount) + 1.0
        let mean = alpha / (alpha + beta)
        let variance = (alpha * beta) / ((alpha + beta) * (alpha + beta) * (alpha + beta + 1.0))
        let stdDev = sqrt(variance)
        
        // 95% confidence interval
        let margin = 1.96 * stdDev
        return (max(0.0, mean - margin), min(1.0, mean + margin))
    }
}

@available(iOS 15.0, macOS 12.0, *)
class BayesianRuleEngine {
    
    // MARK: - Storage
    
    private var rules: [BayesianRule] = []
    private let storageKey = "com.novinintelligence.bayesian.rules"
    private let queue = DispatchQueue(label: "com.novinintelligence.rule.learner")
    
    // MARK: - Singleton
    
    static let shared = BayesianRuleEngine()
    
    private init() {
        loadDefaultRules()
        loadLearnedRules()
    }
    
    // MARK: - Public API
    
    /// Evaluate rules and get risk score with Bayesian confidence
    func evaluateRules(context: [String: Any], features: [String: Double]) -> (score: Double, confidence: Double, firedRules: [String]) {
        return queue.sync {
            var totalScore: Double = 0.0
            var totalWeight: Double = 0.0
            var firedRules: [String] = []
            
            for rule in rules {
                if checkConditions(rule.conditions, context: context, features: features) {
                    let adaptiveWeight = rule.calculateAdaptiveWeight(context: context)
                    totalScore += adaptiveWeight
                    totalWeight += abs(adaptiveWeight)
                    firedRules.append(rule.name)
                }
            }
            
            // Normalize score by total weight
            let normalizedScore = totalWeight > 0 ? totalScore / totalWeight : 0.5
            
            // Confidence based on number of rules and their reliability
            let ruleConfidence = calculateRuleConfidence(firedRules: firedRules)
            
            return (min(1.0, max(0.0, normalizedScore)), ruleConfidence, firedRules)
        }
    }
    
    /// Record rule accuracy for learning
    func recordRuleFeedback(ruleName: String, wasCorrect: Bool) {
        queue.async { [weak self] in
            guard let self = self else { return }
            
            if let index = self.rules.firstIndex(where: { $0.name == ruleName }) {
                if wasCorrect {
                    self.rules[index].successCount += 1
                } else {
                    self.rules[index].failureCount += 1
                }
                self.rules[index].lastUpdated = Date()
                self.save()
            }
        }
    }
    
    /// Get summary of rule learning state
    func getSummary() -> String {
        return queue.sync {
            var summary = "Bayesian Rule Engine:\n"
            
            for rule in rules.sorted(by: { ($0.successCount + $0.failureCount) > ($1.successCount + $1.failureCount) }) {
                let total = rule.successCount + rule.failureCount
                if total > 0 {
                    let accuracy = Double(rule.successCount) / Double(total)
                    let ci = rule.getConfidenceInterval()
                    summary += "  \(rule.name): accuracy=\(String(format: "%.2f", accuracy)) "
                    summary += "CI:[\(String(format: "%.2f", ci.lower)),\(String(format: "%.2f", ci.upper))] "
                    summary += "n=\(total)\n"
                }
            }
            
            return summary
        }
    }
    
    // MARK: - Private Helpers
    
    private func loadDefaultRules() {
        // Starting rules with domain-expert priors
        rules = [
            BayesianRule(name: "night_motion_suspicious", conditions: ["time_night", "event_motion"], priorWeight: 1.5),
            BayesianRule(name: "door_open_away", conditions: ["away_mode", "event_door"], priorWeight: 2.0),
            BayesianRule(name: "glass_break_critical", conditions: ["event_glassbreak"], priorWeight: 2.5),
            BayesianRule(name: "person_away_elevated", conditions: ["away_mode", "event_person"], priorWeight: 2.2),
            BayesianRule(name: "loitering_suspicious", conditions: ["long_duration", "event_person"], priorWeight: 1.8),
            BayesianRule(name: "night_person_critical", conditions: ["time_night", "event_person"], priorWeight: 2.0),
            BayesianRule(name: "delivery_window_benign", conditions: ["delivery_hours", "event_doorbell"], priorWeight: -1.2),  // Negative = dampening
            BayesianRule(name: "pet_home_benign", conditions: ["home_mode", "event_pet"], priorWeight: -0.8),
            BayesianRule(name: "high_confidence_boost", conditions: ["high_confidence"], priorWeight: 1.2),
            BayesianRule(name: "multi_zone_prowler", conditions: ["multi_zone", "event_motion"], priorWeight: 1.7)
        ]
    }
    
    private func checkConditions(_ conditions: [String], context: [String: Any], features: [String: Double]) -> Bool {
        for condition in conditions {
            switch condition {
            case "time_night":
                let hour = context["hour"] as? Int ?? 12
                if !(hour >= 22 || hour < 6) { return false }
            case "event_motion":
                let type = (context["event_type"] as? String ?? "").lowercased()
                if !type.contains("motion") { return false }
            case "event_person":
                let type = (context["event_type"] as? String ?? "").lowercased()
                if !type.contains("person") { return false }
            case "event_door":
                let type = (context["event_type"] as? String ?? "").lowercased()
                if !type.contains("door") { return false }
            case "event_glassbreak":
                let type = (context["event_type"] as? String ?? "").lowercased()
                if !type.contains("glass") { return false }
            case "event_doorbell":
                let type = (context["event_type"] as? String ?? "").lowercased()
                if !type.contains("doorbell") { return false }
            case "event_pet":
                let type = (context["event_type"] as? String ?? "").lowercased()
                if !type.contains("pet") { return false }
            case "away_mode":
                let mode = (context["home_mode"] as? String ?? "").lowercased()
                if mode != "away" && mode != "vacation" { return false }
            case "home_mode":
                let mode = (context["home_mode"] as? String ?? "").lowercased()
                if mode != "home" { return false }
            case "long_duration":
                let duration = context["duration"] as? Double ?? 0.0
                if duration < 30 { return false }
            case "delivery_hours":
                let hour = context["hour"] as? Int ?? 12
                if !(hour >= 9 && hour < 19) { return false }
            case "high_confidence":
                let conf = context["confidence"] as? Double ?? 0.0
                if conf < 0.75 { return false }
            case "multi_zone":
                let zoneCount = context["zone_count"] as? Int ?? 0
                if zoneCount < 2 { return false }
            default:
                break
            }
        }
        return true
    }
    
    private func calculateRuleConfidence(firedRules: [String]) -> Double {
        guard !firedRules.isEmpty else { return 0.5 }
        
        var totalConfidence: Double = 0.0
        var count = 0
        
        for ruleName in firedRules {
            if let rule = rules.first(where: { $0.name == ruleName }) {
                let total = rule.successCount + rule.failureCount
                if total > 0 {
                    let ruleConfidence = Double(rule.successCount) / Double(total)
                    totalConfidence += ruleConfidence
                    count += 1
                } else {
                    totalConfidence += 0.7  // Default for untested rules
                    count += 1
                }
            }
        }
        
        return count > 0 ? totalConfidence / Double(count) : 0.7
    }
    
    private func save() {
        if let encoded = try? JSONEncoder().encode(rules) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }
    
    private func loadLearnedRules() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([BayesianRule].self, from: data) else {
            return
        }
        
        // Merge learned rules with defaults (preserve learning state)
        for learnedRule in decoded {
            if let index = rules.firstIndex(where: { $0.name == learnedRule.name }) {
                rules[index] = learnedRule
            }
        }
    }
}






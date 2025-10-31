//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// AdaptiveBayesianLearner.swift
// Adaptive learning system for Bayesian priors
// Learns from user feedback to improve predictions over time

import Foundation

@available(iOS 15.0, macOS 12.0, *)
class AdaptiveBayesianLearner {
    
    // MARK: - Types
    
    /// Beta distribution parameters for modeling uncertainty
    struct BetaDistribution: Codable {
        var alpha: Double  // Success count + 1
        var beta: Double   // Failure count + 1
        
        var mean: Double {
            alpha / (alpha + beta)
        }
        
        var variance: Double {
            let sum = alpha + beta
            return (alpha * beta) / (sum * sum * (sum + 1))
        }
        
        /// 95% confidence interval
        var confidenceInterval: (lower: Double, upper: Double) {
            // Approximate using normal distribution for large samples
            let stdDev = sqrt(variance)
            let margin = 1.96 * stdDev  // 95% CI
            return (max(0, mean - margin), min(1, mean + margin))
        }
    }
    
    /// Context for a learned probability
    struct LearnedContext: Codable {
        let eventType: String
        let homeMode: String
        let hourBucket: Int  // 0-23
        var distribution: BetaDistribution
        var totalObservations: Int
        var lastUpdated: Date
    }
    
    // MARK: - Storage
    
    private var learnedContexts: [String: LearnedContext] = [:]
    private let storageKey = "com.novinintelligence.bayesian.learned"
    private let queue = DispatchQueue(label: "com.novinintelligence.bayesian.learner")
    
    // MARK: - Singleton
    
    static let shared = AdaptiveBayesianLearner()
    
    private init() {
        load()
    }
    
    // MARK: - Public API
    
    /// Update priors based on user feedback
    /// - Parameters:
    ///   - eventType: Type of event
    ///   - homeMode: Home mode at time of event
    ///   - hour: Hour of day (0-23)
    ///   - wasThreat: True if user confirmed threat, false if dismissed as benign
    func updatePriors(eventType: EventType, homeMode: HomeMode, hour: Int, wasThreat: Bool) {
        queue.async { [weak self] in
            guard let self = self else { return }
            
            let key = self.makeKey(eventType: eventType.rawValue, homeMode: homeMode.rawValue, hour: hour)
            
            if var context = self.learnedContexts[key] {
                // Update existing distribution
                if wasThreat {
                    context.distribution.alpha += 1.0
                } else {
                    context.distribution.beta += 1.0
                }
                context.totalObservations += 1
                context.lastUpdated = Date()
                self.learnedContexts[key] = context
            } else {
                // Create new distribution
                // Start with weak prior (alpha=1, beta=1) and update
                let alpha = wasThreat ? 2.0 : 1.0
                let beta = wasThreat ? 1.0 : 2.0
                let context = LearnedContext(
                    eventType: eventType.rawValue,
                    homeMode: homeMode.rawValue,
                    hourBucket: hour,
                    distribution: BetaDistribution(alpha: alpha, beta: beta),
                    totalObservations: 1,
                    lastUpdated: Date()
                )
                self.learnedContexts[key] = context
            }
            
            self.save()
        }
    }
    
    /// Get Beta distribution for a specific context
    /// Returns nil if no learned data exists
    func getBetaDistribution(eventType: EventType, homeMode: HomeMode, hour: Int) -> BetaDistribution? {
        let key = makeKey(eventType: eventType.rawValue, homeMode: homeMode.rawValue, hour: hour)
        return queue.sync {
            return learnedContexts[key]?.distribution
        }
    }
    
    /// Get learned threat probability for a context
    /// Returns nil if insufficient data (< 5 observations)
    func getLearnedThreatProbability(eventType: EventType, homeMode: HomeMode, hour: Int) -> Double? {
        guard let context = queue.sync(execute: { learnedContexts[makeKey(eventType: eventType.rawValue, homeMode: homeMode.rawValue, hour: hour)] }) else {
            return nil
        }
        
        // Require at least 5 observations for confidence
        guard context.totalObservations >= 5 else {
            return nil
        }
        
        return context.distribution.mean
    }
    
    /// Get confidence interval for a learned probability
    func getConfidenceInterval(eventType: EventType, homeMode: HomeMode, hour: Int, confidence: Double = 0.95) -> (lower: Double, upper: Double)? {
        guard let context = queue.sync(execute: { learnedContexts[makeKey(eventType: eventType.rawValue, homeMode: homeMode.rawValue, hour: hour)] }) else {
            return nil
        }
        
        // Require at least 10 observations for reliable CI
        guard context.totalObservations >= 10 else {
            return nil
        }
        
        return context.distribution.confidenceInterval
    }
    
    /// Blend learned probability with model prior
    /// - Parameters:
    ///   - modelPrior: Prior from BayesianModels
    ///   - eventType: Event type
    ///   - homeMode: Home mode
    ///   - hour: Hour of day
    /// - Returns: Blended probability that accounts for learned data
    func blendWithLearned(modelPrior: Double, eventType: EventType, homeMode: HomeMode, hour: Int) -> Double {
        guard let learned = getLearnedThreatProbability(eventType: eventType, homeMode: homeMode, hour: hour),
              let context = queue.sync(execute: { learnedContexts[makeKey(eventType: eventType.rawValue, homeMode: homeMode.rawValue, hour: hour)] }) else {
            // No learned data: use model prior
            return modelPrior
        }
        
        // Weight by observation count (more observations = more weight on learned)
        // Cap at 30 observations for weight calculation
        let weight = min(30.0, Double(context.totalObservations)) / 30.0
        
        // Blend: modelPrior * (1 - weight) + learned * weight
        return modelPrior * (1.0 - weight) + learned * weight
    }
    
    /// Reset all learned data (for testing or user request)
    func reset() {
        queue.async { [weak self] in
            self?.learnedContexts.removeAll()
            self?.save()
        }
    }
    
    /// Get summary of learned contexts for debugging
    func getSummary() -> String {
        return queue.sync {
            var summary = "Learned Contexts: \(learnedContexts.count)\n"
            
            // Sort by observation count
            let sorted = learnedContexts.values.sorted { $0.totalObservations > $1.totalObservations }
            
            for context in sorted.prefix(10) {
                let prob = context.distribution.mean
                let ci = context.distribution.confidenceInterval
                summary += "  \(context.eventType) @ \(context.homeMode) hour \(context.hourBucket): "
                summary += "P(threat) = \(String(format: "%.2f", prob)) "
                summary += "CI: [\(String(format: "%.2f", ci.lower)), \(String(format: "%.2f", ci.upper))] "
                summary += "n=\(context.totalObservations)\n"
            }
            
            return summary
        }
    }
    
    // MARK: - Private Helpers
    
    private func makeKey(eventType: String, homeMode: String, hour: Int) -> String {
        return "\(eventType)_\(homeMode)_\(hour)"
    }
    
    private func save() {
        // Save to UserDefaults
        if let encoded = try? JSONEncoder().encode(learnedContexts) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }
    
    private func load() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([String: LearnedContext].self, from: data) {
            learnedContexts = decoded
        }
    }
}

// MARK: - Integration with UserPatterns

@available(iOS 15.0, macOS 12.0, *)
extension UserPatterns {
    /// Record user feedback for Bayesian learning
    func recordBayesianFeedback(eventType: EventType, homeMode: HomeMode, hour: Int, wasThreat: Bool) {
        AdaptiveBayesianLearner.shared.updatePriors(
            eventType: eventType,
            homeMode: homeMode,
            hour: hour,
            wasThreat: wasThreat
        )
    }
    
    /// Get Bayesian-adjusted threat probability
    func getBayesianThreatProbability(eventType: EventType, homeMode: HomeMode, hour: Int, modelPrior: Double) -> Double {
        return AdaptiveBayesianLearner.shared.blendWithLearned(
            modelPrior: modelPrior,
            eventType: eventType,
            homeMode: homeMode,
            hour: hour
        )
    }
}






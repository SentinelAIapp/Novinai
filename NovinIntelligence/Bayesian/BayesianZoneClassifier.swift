//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// BayesianZoneClassifier.swift
// Adaptive zone risk classification that learns from user feedback
// Replaces fixed zone scores with P(threat | zone, time, mode, history)

import Foundation

@available(iOS 15.0, macOS 12.0, *)
class BayesianZoneClassifier {
    
    // MARK: - Types
    
    struct ZoneLearningState: Codable {
        let zoneName: String
        var threatCount: Int = 0
        var benignCount: Int = 0
        var falsePositiveCount: Int = 0  // Zone-specific false positive tracking
        var lastUpdated: Date = Date()
        
        /// Bayesian zone risk: P(threat | zone)
        func calculateZoneRisk(defaultRisk: Double) -> Double {
            let totalSamples = threatCount + benignCount
            
            guard totalSamples >= 5 else {
                // Not enough data: use default
                return defaultRisk
            }
            
            // Beta distribution for zone threat probability
            let alpha = Double(threatCount) + 1.0
            let beta = Double(benignCount) + 1.0
            let posteriorMean = alpha / (alpha + beta)
            
            // Blend with default (more samples = more weight on learned)
            let sampleWeight = min(1.0, Double(totalSamples) / 30.0)
            return (defaultRisk * (1.0 - sampleWeight)) + (posteriorMean * sampleWeight)
        }
        
        /// False positive rate for this zone
        func getFalsePositiveRate() -> Double {
            let total = threatCount + benignCount
            guard total > 0 else { return 0.0 }
            return Double(falsePositiveCount) / Double(total)
        }
    }
    
    // MARK: - Storage
    
    private var zones: [String: ZoneLearningState] = [:]
    private let storageKey = "com.novinintelligence.zone.learning"
    private let queue = DispatchQueue(label: "com.novinintelligence.zone.learner")
    
    // MARK: - Singleton
    
    static let shared = BayesianZoneClassifier()
    
    private init() {
        load()
    }
    
    // MARK: - Public API
    
    /// Calculate adaptive zone risk with Bayesian learning
    /// P(threat | zone, time, home_mode, historical_events)
    func calculateZoneRisk(
        zone: String,
        hour: Int,
        homeMode: HomeMode,
        eventType: EventType
    ) -> Double {
        // Get default risk (domain expert prior)
        let defaultRisk = getDefaultZoneRisk(zone: zone)
        
        // Get learned risk if available
        let learnedRisk = queue.sync {
            zones[zone]?.calculateZoneRisk(defaultRisk: defaultRisk) ?? defaultRisk
        }
        
        // Bayesian time adjustment: P(threat | zone, time)
        let timeAdjustment = calculateTimeAdjustment(hour: hour, zone: zone)
        
        // Bayesian mode adjustment: P(threat | zone, mode)
        let modeAdjustment = calculateModeAdjustment(homeMode: homeMode, zone: zone)
        
        // Combine factors
        let adjustedRisk = learnedRisk * timeAdjustment * modeAdjustment
        
        return min(1.0, max(0.0, adjustedRisk))
    }
    
    /// Record zone feedback for learning
    func recordZoneFeedback(zone: String, wasThreat: Bool, wasFalsePositive: Bool) {
        queue.async { [weak self] in
            guard let self = self else { return }
            
            if var state = self.zones[zone] {
                if wasThreat {
                    state.threatCount += 1
                } else {
                    state.benignCount += 1
                }
                if wasFalsePositive {
                    state.falsePositiveCount += 1
                }
                state.lastUpdated = Date()
                self.zones[zone] = state
            } else {
                self.zones[zone] = ZoneLearningState(
                    zoneName: zone,
                    threatCount: wasThreat ? 1 : 0,
                    benignCount: wasThreat ? 0 : 1,
                    falsePositiveCount: wasFalsePositive ? 1 : 0
                )
            }
            
            self.save()
        }
    }
    
    /// Get false positive rate for zone (for dampening)
    func getFalsePositiveRate(zone: String) -> Double {
        return queue.sync {
            zones[zone]?.getFalsePositiveRate() ?? 0.0
        }
    }
    
    /// Get summary of zone learning
    func getSummary() -> String {
        return queue.sync {
            var summary = "Zone Learning State:\n"
            
            for (zoneName, state) in zones.sorted(by: { $0.value.threatCount + $0.value.benignCount > $1.value.threatCount + $1.value.benignCount }) {
                let total = state.threatCount + state.benignCount
                if total > 0 {
                    let riskProb = state.calculateZoneRisk(defaultRisk: 0.5)
                    let fpRate = state.getFalsePositiveRate()
                    summary += "  \(zoneName): P(threat)=\(String(format: "%.2f", riskProb)) "
                    summary += "FP=\(String(format: "%.1f%%", fpRate * 100)) n=\(total)\n"
                }
            }
            
            return summary
        }
    }
    
    // MARK: - Private Helpers
    
    private func getDefaultZoneRisk(zone: String) -> Double {
        let z = zone.lowercased()
        
        // Exterior zones - higher risk
        if z.contains("door") || z.contains("window") || z.contains("entry") {
            return 0.70
        }
        
        // Perimeter zones
        if z.contains("yard") || z.contains("garden") || z.contains("porch") || 
           z.contains("driveway") || z.contains("garage") {
            return 0.65
        }
        
        // Interior zones - context dependent
        if z.contains("bedroom") || z.contains("office") {
            return 0.45  // Higher than common areas
        }
        
        if z.contains("living") || z.contains("kitchen") || z.contains("hallway") {
            return 0.35  // Lower - high activity areas
        }
        
        // Unknown zones
        return 0.50
    }
    
    private func calculateTimeAdjustment(hour: Int, zone: String) -> Double {
        // Bayesian: P(threat | zone, hour)
        let isNight = hour >= 22 || hour < 6
        let isLateNight = hour >= 21 || hour < 6
        
        let z = zone.lowercased()
        
        // Exterior zones at night = higher risk
        if (z.contains("door") || z.contains("window") || z.contains("yard")) && isNight {
            return 1.25  // 25% increase
        }
        
        // Interior zones at night = less expected activity
        if (z.contains("bedroom") || z.contains("living")) && isLateNight {
            return 1.15  // 15% increase
        }
        
        // Daytime = neutral
        return 1.0
    }
    
    private func calculateModeAdjustment(homeMode: HomeMode, zone: String) -> Double {
        // Bayesian: P(threat | zone, mode)
        switch homeMode {
        case .away, .vacation:
            // Any activity when away is more suspicious
            return 1.35  // 35% increase
            
        case .sleep, .night:
            // Activity while sleeping is moderately suspicious
            return 1.20  // 20% increase
            
        case .home:
            // Interior zones less suspicious when home
            let z = zone.lowercased()
            if z.contains("living") || z.contains("kitchen") || z.contains("hallway") {
                return 0.70  // 30% decrease - expected activity
            }
            return 1.0
        }
    }
    
    private func save() {
        if let encoded = try? JSONEncoder().encode(zones) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }
    
    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: ZoneLearningState].self, from: data) else {
            return
        }
        zones = decoded
    }
}






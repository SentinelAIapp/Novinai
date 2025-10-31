//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Enterprise AI: Privacy-safe telemetry for temporal dampening
/// No PII, no cloud sync, on-device analytics only
public class TemporalTelemetry {
    
    // MARK: - Metrics
    
    private var dampeningEvents: [DampeningEvent] = []
    private let maxEventsStored: Int = 500
    private let queue = DispatchQueue(label: "com.novinintelligence.temporaltelemetry", attributes: .concurrent)
    
    // MARK: - Singleton
    
    public static let shared = TemporalTelemetry()
    private init() {}
    
    // MARK: - Recording
    
    /// Record a dampening event
    public func record(
        eventType: String,
        originalScore: Double,
        dampenedScore: Double,
        dampeningType: DampeningType,
        timestamp: Date = Date()
    ) {
        let event = DampeningEvent(
            eventType: eventType,
            originalScore: originalScore,
            dampenedScore: dampenedScore,
            dampeningType: dampeningType,
            timestamp: timestamp
        )
        
        queue.async(flags: .barrier) {
            self.dampeningEvents.append(event)
            
            // Trim to max size
            if self.dampeningEvents.count > self.maxEventsStored {
                self.dampeningEvents.removeFirst(self.dampeningEvents.count - self.maxEventsStored)
            }
        }
    }
    
    // MARK: - Analytics
    
    /// Get dampening effectiveness metrics
    public func getMetrics() -> DampeningMetrics {
        return queue.sync {
            guard !self.dampeningEvents.isEmpty else {
                return DampeningMetrics.empty
            }
            
            let events = self.dampeningEvents
            let totalEvents = events.count
            let dampenedEvents = events.filter { $0.dampenedScore < $0.originalScore }
            let boostedEvents = events.filter { $0.dampenedScore > $0.originalScore }
            
            let averageReduction = dampenedEvents.map { $0.originalScore - $0.dampenedScore }.reduce(0, +) / Double(max(1, dampenedEvents.count))
            let averageBoost = boostedEvents.map { $0.dampenedScore - $0.originalScore }.reduce(0, +) / Double(max(1, boostedEvents.count))
            
            // Group by dampening type
            var typeBreakdown: [DampeningType: Int] = [:]
            for event in events {
                typeBreakdown[event.dampeningType, default: 0] += 1
            }
            
            // Recent performance (last 24 hours)
            let recentEvents = events.filter { abs($0.timestamp.timeIntervalSinceNow) < 24 * 3600 }
            
            // Determine system health based on metrics
            let healthStatus: String
            let errorRate = Double(dampenedEvents.count) / Double(max(1, totalEvents))
            if errorRate > 0.5 {
                healthStatus = "emergency"
            } else if errorRate > 0.2 {
                healthStatus = "critical"
            } else if errorRate > 0.05 {
                healthStatus = "degraded"
            } else {
                healthStatus = "healthy"
            }
            
            let effectiveness = calculateEffectiveness(
                totalEvents: totalEvents,
                dampenedEvents: dampenedEvents.count,
                boostedEvents: boostedEvents.count
            )
            
            return DampeningMetrics(
                totalEvents: totalEvents,
                dampenedEvents: dampenedEvents.count,
                boostedEvents: boostedEvents.count,
                averageReduction: averageReduction,
                averageBoost: averageBoost,
                typeBreakdown: typeBreakdown,
                recentEvents24h: recentEvents.count,
                effectiveness: effectiveness,
                systemHealth: healthStatus
            )
        }
    }
    
    /// Calculate overall effectiveness score
    private func calculateEffectiveness(totalEvents: Int, dampenedEvents: Int, boostedEvents: Int) -> Double {
        // Simple heuristic: More dampening with fewer boosts = more effective
        guard totalEvents > 0 else { return 0.0 }
        
        let dampeningRatio = Double(dampenedEvents) / Double(totalEvents)
        let boostRatio = Double(boostedEvents) / Double(totalEvents)
        
        // Effectiveness: 70% dampening, 30% appropriate boosting
        return min(1.0, dampeningRatio * 0.7 + (1.0 - boostRatio) * 0.3)
    }
    
    /// Export metrics as JSON (privacy-safe, no PII)
    public func exportMetrics() -> String? {
        let metrics = getMetrics()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        
        guard let data = try? encoder.encode(metrics),
              let json = String(data: data, encoding: .utf8) else {
            return nil
        }
        
        return json
    }
    
    /// Reset telemetry (for testing)
    public func reset() {
        queue.async(flags: .barrier) {
            self.dampeningEvents.removeAll()
        }
    }
}

// MARK: - Models

public struct DampeningEvent: Codable {
    let eventType: String
    let originalScore: Double
    let dampenedScore: Double
    let dampeningType: DampeningType
    let timestamp: Date
}

public enum DampeningType: String, Codable {
    case deliveryWindow = "delivery_window"
    case nightVigilance = "night_vigilance"
    case petMotion = "pet_motion"
    case homeMode = "home_mode"
    case weekend = "weekend"
    case glassBreakOverride = "glass_break_override"
    case userPattern = "user_pattern"
    case contextualBoost = "contextual_boost"
    case lowConfidence = "low_confidence"
    case neuralOverride = "neural_override"  // Neural AI confidence overrode dampening
    case geofenceAwareness = "geofence_awareness"  // Geofence-based resident awareness
    case socialGathering = "social_gathering"  // Party or social event dampening
    case kidsPlaying = "kids_playing"  // Children playing in backyard/garden
    case none = "none"
}

public struct DampeningMetrics: Codable {
    public let totalEvents: Int
    public let dampenedEvents: Int
    public let boostedEvents: Int
    public let averageReduction: Double
    public let averageBoost: Double
    public let typeBreakdown: [DampeningType: Int]
    public let recentEvents24h: Int
    public let effectiveness: Double
    public let systemHealth: String
    
    public static let empty = DampeningMetrics(
        totalEvents: 0,
        dampenedEvents: 0,
        boostedEvents: 0,
        averageReduction: 0.0,
        averageBoost: 0.0,
        typeBreakdown: [:],
        recentEvents24h: 0,
        effectiveness: 0.0,
        systemHealth: "healthy"
    )
}

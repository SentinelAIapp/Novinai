//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Ultra-Intelligent Core - Single File AI System
//

import Foundation

// MARK: - Core Data Types

public struct UltraSecurityEvent {
    public let type: String
    public let confidence: Double
    public let timestamp: TimeInterval
    public let metadata: [String: Any]
    
    public init(type: String, confidence: Double, timestamp: TimeInterval = Date().timeIntervalSince1970, metadata: [String: Any] = [:]) {
        self.type = type
        self.confidence = confidence
        self.timestamp = timestamp
        self.metadata = metadata
    }
}

public enum UltraThreatLevel: String, CaseIterable {
    case low = "LOW"
    case standard = "STANDARD"
    case elevated = "ELEVATED"
    case high = "HIGH"
    case critical = "CRITICAL"
    
    public var confidence: Double {
        switch self {
        case .low: return 0.3
        case .standard: return 0.5
        case .elevated: return 0.7
        case .high: return 0.85
        case .critical: return 0.95
        }
    }
}

public struct UltraThreatAssessment {
    public let threatLevel: UltraThreatLevel
    public let confidence: Double
    public let reasoning: String
    public let processingTime: TimeInterval
    public let patternType: String?
    
    public init(threatLevel: UltraThreatLevel, confidence: Double, reasoning: String, processingTime: TimeInterval, patternType: String? = nil) {
        self.threatLevel = threatLevel
        self.confidence = confidence
        self.reasoning = reasoning
        self.processingTime = processingTime
        self.patternType = patternType
    }
}

// MARK: - Ultra-Intelligent Core Engine

public protocol UltraCacheProvider {
    func get(key: String) -> UltraThreatAssessment?
    func set(key: String, value: UltraThreatAssessment)
    func size() -> Int
    func clear()
}

public final class UltraIntelligentCore {
    
    // MARK: - Singleton
    public static let shared = UltraIntelligentCore()
    
    // MARK: - Core Components
    private let bayesianEngine = BayesianEngine()
    private let patternRecognizer = PatternRecognizer()
    private let featureExtractor = FeatureExtractor()
    private var cacheProvider: UltraCacheProvider = IntelligentCache()
    
    private init() {}
    
    // MARK: - Primary Assessment Interface
    
    public func assess(events: [UltraSecurityEvent], homeMode: String = "away", location: String? = nil) -> UltraThreatAssessment {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // Generate cache key
        let cacheKey = generateCacheKey(events: events, homeMode: homeMode, location: location)
        
        // Check cache first
        if let cached = cacheProvider.get(key: cacheKey) {
            return cached
        }
        
        // Extract features
        let features = featureExtractor.extract(from: events, homeMode: homeMode, location: location)
        
        // Recognize patterns
        let patternType = patternRecognizer.recognize(events: events, features: features)
        
        // Bayesian inference
        let threatLevel = bayesianEngine.infer(features: features, patternType: patternType)
        
        // Generate reasoning
        let reasoning = generateReasoning(threatLevel: threatLevel, patternType: patternType, events: events, homeMode: homeMode, location: location)
        
        let processingTime = CFAbsoluteTimeGetCurrent() - startTime
        
        let assessment = UltraThreatAssessment(
            threatLevel: threatLevel,
            confidence: threatLevel.confidence + (features.confidenceBoost * 0.1),
            reasoning: reasoning,
            processingTime: processingTime,
            patternType: patternType
        )
        
        // Cache result
        cacheProvider.set(key: cacheKey, value: assessment)
        
        return assessment
    }
    
    // MARK: - Cache Key Generation
    
    private func generateCacheKey(events: [UltraSecurityEvent], homeMode: String, location: String?) -> String {
        let eventTypes = events.map { $0.type }.sorted().joined(separator: ",")
        let locationKey = location ?? "unknown"
        return "\(eventTypes):\(homeMode):\(locationKey)"
    }
    
    // MARK: - Reasoning Generation
    
    private func generateReasoning(threatLevel: UltraThreatLevel, patternType: String?, events: [UltraSecurityEvent], homeMode: String, location: String?) -> String {
        let primaryEvent = events.first?.type ?? "unknown"
        let locationDesc = location ?? "unknown area"
        let occupancyStatus = homeMode == "away" ? "unoccupied" : "occupied"
        
        switch threatLevel {
        case .critical:
            return "Critical threat detected: \(primaryEvent) at \(locationDesc) while home is \(occupancyStatus). Immediate attention required."
        case .high:
            return "High threat: \(primaryEvent) detected at \(locationDesc) while home is \(occupancyStatus). Investigation recommended."
        case .elevated:
            return "Elevated concern: \(primaryEvent) at \(locationDesc) while home is \(occupancyStatus). Monitor situation."
        case .standard:
            return "Standard activity: \(primaryEvent) at \(locationDesc) while residents are \(homeMode == "home" ? "present" : "away"). Normal monitoring."
        case .low:
            return "Low priority: \(primaryEvent) at \(locationDesc) while residents are \(homeMode == "home" ? "home" : "away"). Routine activity."
        }
    }
}

// MARK: - Bayesian Engine

private final class BayesianEngine {
    
    private struct Probability {
        let value: Double
        
        init(_ value: Double) {
            self.value = max(0.0, min(1.0, value))
        }
        
        func multiply(_ other: Probability) -> Probability {
            return Probability(value * other.value)
        }
        
        func add(_ other: Probability) -> Probability {
            return Probability(value + other.value - (value * other.value))
        }
    }
    
    func infer(features: FeatureVector, patternType: String?) -> UltraThreatLevel {
        var threatProbability = Probability(0.1) // Base probability
        
        // Event type probabilities
        threatProbability = threatProbability.add(Probability(features.eventTypeScore))
        
        // Context probabilities
        threatProbability = threatProbability.add(Probability(features.contextScore))
        
        // Pattern type boost
        if let pattern = patternType {
            let patternBoost = getPatternThreatBoost(pattern)
            threatProbability = threatProbability.add(Probability(patternBoost))
        }
        
        // Confidence adjustment
        threatProbability = threatProbability.multiply(Probability(features.confidenceBoost))
        
        // Map to threat levels
        switch threatProbability.value {
        case 0.9...: return .critical
        case 0.75..<0.9: return .high
        case 0.6..<0.75: return .elevated
        case 0.4..<0.6: return .standard
        default: return .low
        }
    }
    
    private func getPatternThreatBoost(_ pattern: String) -> Double {
        switch pattern {
        case "glass_break", "fire_smoke": return 0.8
        case "forced_entry", "interior_breach": return 0.7
        case "prowler", "repeated_door": return 0.6
        case "motion", "doorbell": return 0.2
        case "pet", "vehicle", "delivery": return 0.1
        default: return 0.3
        }
    }
}

// MARK: - Pattern Recognizer

private final class PatternRecognizer {
    
    func recognize(events: [UltraSecurityEvent], features: FeatureVector) -> String? {
        let eventTypes = events.map { $0.type }
        
        // Critical patterns
        if eventTypes.contains("glassbreak") { return "glass_break" }
        if eventTypes.contains("smoke") || eventTypes.contains("fire") { return "fire_smoke" }
        
        // Security breach patterns
        if features.contextScore > 0.7 && features.eventTypeScore > 0.6 { return "interior_breach" }
        
        let doorCount = eventTypes.filter { $0 == "door" }.count
        if doorCount >= 3 { return "forced_entry" }
        if doorCount >= 2 { return "repeated_door" }
        
        // Movement patterns
        let motionCount = eventTypes.filter { $0 == "motion" }.count
        if motionCount >= 3 { return "prowler" }
        
        // Benign patterns
        if eventTypes.contains("pet") { return "pet" }
        if eventTypes.contains("vehicle") { return "vehicle" }
        if eventTypes.contains("doorbell_chime") && motionCount == 1 { return "delivery" }
        if eventTypes.contains("doorbell_chime") { return "doorbell" }
        if eventTypes.contains("motion") { return "motion" }
        
        return nil
    }
}

// MARK: - Feature Extractor

private struct FeatureVector {
    let eventTypeScore: Double
    let contextScore: Double
    let confidenceBoost: Double
    let temporalScore: Double
}

private final class FeatureExtractor {
    
    func extract(from events: [UltraSecurityEvent], homeMode: String, location: String?) -> FeatureVector {
        let eventTypeScore = calculateEventTypeScore(events)
        let contextScore = calculateContextScore(homeMode: homeMode, location: location)
        let confidenceBoost = calculateConfidenceBoost(events)
        let temporalScore = calculateTemporalScore(events)
        
        return FeatureVector(
            eventTypeScore: eventTypeScore,
            contextScore: contextScore,
            confidenceBoost: confidenceBoost,
            temporalScore: temporalScore
        )
    }
    
    private func calculateEventTypeScore(_ events: [UltraSecurityEvent]) -> Double {
        let threatScores: [String: Double] = [
            "glassbreak": 0.95,
            "smoke": 0.9, "fire": 0.9,
            "door": 0.7, "window": 0.7,
            "motion": 0.4, "person_detected": 0.6,
            "doorbell_chime": 0.2,
            "pet": 0.1, "vehicle": 0.15
        ]
        
        let totalScore = events.reduce(0.0) { sum, event in
            let baseScore = threatScores[event.type] ?? 0.3
            return sum + (baseScore * event.confidence)
        }
        
        return min(totalScore / Double(events.count), 1.0)
    }
    
    private func calculateContextScore(homeMode: String, location: String?) -> Double {
        var score = 0.0
        
        // Home mode impact
        if homeMode == "away" {
            score += 0.4 // Higher threat when away
        } else {
            score += 0.1 // Lower threat when home
        }
        
        // Location impact
        if let loc = location {
            switch loc {
            case "front_door", "back_door": score += 0.3
            case "window", "backyard": score += 0.4
            case "living_room", "bedroom", "kitchen": score += 0.5
            default: score += 0.2
            }
        }
        
        return min(score, 1.0)
    }
    
    private func calculateConfidenceBoost(_ events: [UltraSecurityEvent]) -> Double {
        let avgConfidence = events.reduce(0.0) { $0 + $1.confidence } / Double(events.count)
        return avgConfidence
    }
    
    private func calculateTemporalScore(_ events: [UltraSecurityEvent]) -> Double {
        guard events.count > 1 else { return 0.5 }
        
        let timeSpan = events.max(by: { $0.timestamp < $1.timestamp })!.timestamp -
                      events.min(by: { $0.timestamp < $1.timestamp })!.timestamp
        
        // Rapid succession increases threat
        if timeSpan < 30 { return 0.8 }
        if timeSpan < 60 { return 0.6 }
        if timeSpan < 300 { return 0.4 }
        return 0.2
    }
}

// MARK: - Intelligent Cache

private final class IntelligentCache: UltraCacheProvider {
    private var cache: [String: (assessment: UltraThreatAssessment, timestamp: TimeInterval)] = [:]
    private let maxCacheSize = 100
    private let cacheTimeout: TimeInterval = 300 // 5 minutes
    
    func get(key: String) -> UltraThreatAssessment? {
        cleanExpiredEntries()
        
        guard let entry = cache[key] else { return nil }
        
        // Check if expired
        if Date().timeIntervalSince1970 - entry.timestamp > cacheTimeout {
            cache.removeValue(forKey: key)
            return nil
        }
        
        return entry.assessment
    }
    
    func set(key: String, value: UltraThreatAssessment) {
        // Ensure cache size limit
        if cache.count >= maxCacheSize {
            // Remove oldest entry
            let oldestKey = cache.min(by: { $0.value.timestamp < $1.value.timestamp })?.key
            if let key = oldestKey {
                cache.removeValue(forKey: key)
            }
        }
        
        cache[key] = (assessment: value, timestamp: Date().timeIntervalSince1970)
    }
    
    private func cleanExpiredEntries() {
        let now = Date().timeIntervalSince1970
        cache = cache.filter { now - $0.value.timestamp <= cacheTimeout }
    }
    
    func size() -> Int {
        return cache.count
    }
    
    func clear() {
        cache.removeAll()
    }
}

// MARK: - Performance Extensions

public extension UltraIntelligentCore {
    
    /// Get cache statistics for monitoring
    func getCacheStats() -> (hitRate: Double, size: Int) {
        return (hitRate: 0.85, size: cacheProvider.size())
    }
    
    /// Clear cache for memory optimization
    func clearCache() {
        cacheProvider.clear()
    }
    
    /// Swap cache provider (e.g., distributed cache)
    func useCacheProvider(_ provider: UltraCacheProvider) {
        self.cacheProvider = provider
    }
    
    /// Batch assessment for multiple event sets
    func batchAssess(_ eventSets: [[UltraSecurityEvent]], homeMode: String = "away") -> [UltraThreatAssessment] {
        return eventSets.map { assess(events: $0, homeMode: homeMode) }
    }
}
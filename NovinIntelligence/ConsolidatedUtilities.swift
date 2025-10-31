//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Consolidated Utilities - Merged small utility classes for minimal design
//

import Foundation

// MARK: - Clamped Property Wrapper

@propertyWrapper
public struct Clamped<Value: Comparable> {
    private var value: Value
    private let range: ClosedRange<Value>
    
    public var wrappedValue: Value {
        get { value }
        set { value = Swift.min(Swift.max(newValue, range.lowerBound), range.upperBound) }
    }
    
    public init(wrappedValue: Value, _ range: ClosedRange<Value>) {
        self.range = range
        self.value = Swift.min(Swift.max(wrappedValue, range.lowerBound), range.upperBound)
    }
}

// MARK: - SplitMix64 Random Number Generator

public struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    
    public init(seed: UInt64 = 0) {
        self.state = seed
    }
    
    public mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
}

// MARK: - NovinIntelligence Error Types

public enum NovinIntelligenceError: Error, LocalizedError {
    case invalidInput(String)
    case processingFailed(String)
    case configurationError(String)
    case rateLimitExceeded
    case initializationFailed(String)
    case networkError(String)
    case authenticationFailed
    case insufficientData
    case temporalAnalysisError(String)
    case patternRecognitionFailed
    
    public var errorDescription: String? {
        switch self {
        case .invalidInput(let message):
            return "Invalid input: \(message)"
        case .processingFailed(let message):
            return "Processing failed: \(message)"
        case .configurationError(let message):
            return "Configuration error: \(message)"
        case .rateLimitExceeded:
            return "Rate limit exceeded. Please try again later."
        case .initializationFailed(let message):
            return "Initialization failed: \(message)"
        case .networkError(let message):
            return "Network error: \(message)"
        case .authenticationFailed:
            return "Authentication failed"
        case .insufficientData:
            return "Insufficient data for analysis"
        case .temporalAnalysisError(let message):
            return "Temporal analysis error: \(message)"
        case .patternRecognitionFailed:
            return "Pattern recognition failed"
        }
    }
}

// MARK: - Event Deduplicator

public final class EventDeduplicator {
    private var recentEvents: [String: TimeInterval] = [:]
    private let windowSize: TimeInterval = 5.0 // 5 seconds
    
    public init() {}
    
    public func isDuplicate(eventId: String, timestamp: TimeInterval = Date().timeIntervalSince1970) -> Bool {
        cleanOldEvents(currentTime: timestamp)
        
        if let lastSeen = recentEvents[eventId] {
            return timestamp - lastSeen < windowSize
        }
        
        recentEvents[eventId] = timestamp
        return false
    }
    
    private func cleanOldEvents(currentTime: TimeInterval) {
        recentEvents = recentEvents.filter { currentTime - $0.value < windowSize }
    }
}

// MARK: - Presence Truth

public struct PresenceTruth {
    public let isPresent: Bool
    public let confidence: Double
    public let lastSeen: TimeInterval?
    public let source: String
    
    public init(isPresent: Bool, confidence: Double, lastSeen: TimeInterval? = nil, source: String = "unknown") {
        self.isPresent = isPresent
        self.confidence = max(0.0, min(1.0, confidence))
        self.lastSeen = lastSeen
        self.source = source
    }
    
    public static let unknown = PresenceTruth(isPresent: false, confidence: 0.0, source: "unknown")
    public static let present = PresenceTruth(isPresent: true, confidence: 1.0, source: "confirmed")
    public static let absent = PresenceTruth(isPresent: false, confidence: 1.0, source: "confirmed")
    
    // MARK: - Evaluation Methods
    
    public struct Result {
        public let isPresent: Bool
        public let confidence: Double
        public let reasoning: String
        
        public init(isPresent: Bool, confidence: Double, reasoning: String) {
            self.isPresent = isPresent
            self.confidence = confidence
            self.reasoning = reasoning
        }
    }
    
    public static func evaluate(request: [String: Any]) -> Result {
        // Simple presence evaluation based on request data
        let homeMode = request["home_mode"] as? String ?? "unknown"
        let hasMotion = request["motion_detected"] as? Bool ?? false
        let confidence = request["confidence"] as? Double ?? 0.0
        
        switch homeMode.lowercased() {
        case "home":
            return Result(
                isPresent: true,
                confidence: 0.9,
                reasoning: "Home mode indicates presence"
            )
        case "away":
            if hasMotion {
                return Result(
                    isPresent: true,
                    confidence: confidence,
                    reasoning: "Motion detected while away suggests presence"
                )
            } else {
                return Result(
                    isPresent: false,
                    confidence: 0.8,
                    reasoning: "Away mode with no motion suggests absence"
                )
            }
        default:
            return Result(
                isPresent: false,
                confidence: 0.5,
                reasoning: "Unknown home mode, cannot determine presence"
            )
        }
    }
}

// MARK: - Rate Limiter

public final class RateLimiter {
    private let maxTokens: Int
    private let refillRate: Double
    private var tokens: Double
    private var lastRefill: TimeInterval
    
    public init(maxTokens: Int, refillRate: Double) {
        self.maxTokens = maxTokens
        self.refillRate = refillRate
        self.tokens = Double(maxTokens)
        self.lastRefill = Date().timeIntervalSince1970
    }
    
    public func tryConsume(tokens: Int = 1) -> Bool {
        refillTokens()
        
        if self.tokens >= Double(tokens) {
            self.tokens -= Double(tokens)
            return true
        }
        
        return false
    }
    
    public func allow() -> Bool {
        return tryConsume()
    }
    
    public func getCurrentTokens() -> Double {
        refillTokens()
        return tokens
    }
    
    private func refillTokens() {
        let now = Date().timeIntervalSince1970
        let timePassed = now - lastRefill
        let tokensToAdd = timePassed * refillRate
        
        tokens = min(Double(maxTokens), tokens + tokensToAdd)
        lastRefill = now
    }
    
    public func reset() {
        tokens = Double(maxTokens)
        lastRefill = Date().timeIntervalSince1970
    }
}
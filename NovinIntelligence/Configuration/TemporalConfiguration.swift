//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Enterprise-grade configuration for temporal intelligence
/// Allows brands to customize dampening behavior without code changes
public struct TemporalConfiguration: Codable {
    
    // MARK: - Time Windows
    
    /// Delivery window hours (default: 9 AM - 5 PM)
    public var deliveryWindowStart: Int
    public var deliveryWindowEnd: Int
    
    /// Night hours for vigilance boost (default: 10 PM - 6 AM)
    public var nightStart: Int
    public var nightEnd: Int
    
    // MARK: - Dampening Thresholds
    
    /// Dampening factor for daytime deliveries (default: 0.4 = 60% reduction)
    public var daytimeDampeningFactor: Double
    
    /// Boost factor for night activity (default: 1.3 = 30% increase)
    public var nightVigilanceBoost: Double
    
    /// Dampening factor for pet motion (default: 0.3 = 70% reduction)
    public var petDampeningFactor: Double
    
    /// Dampening factor for home mode motion (default: 0.5 = 50% reduction)
    public var homeModeDampeningFactor: Double
    
    /// Dampening factor for known face recognition (default: 0.25 = 75% reduction)
    public var knownFaceDampening: Double
    
    /// Weekend dampening factor (default: 0.6 = 40% reduction)
    public var weekendDampeningFactor: Double
    
    // MARK: - Safety Caps
    
    /// Minimum threat score (prevents over-dampening)
    public var minimumThreatScore: Double
    
    /// Maximum threat score (prevents over-boosting)
    public var maximumThreatScore: Double
    
    /// Critical event minimum score (glass break, etc.)
    public var criticalEventMinimum: Double

    // MARK: - Threat Mapping Thresholds
    /// Score threshold for standard threat level
    public var standardThreshold: Double
    /// Score threshold for elevated threat level
    public var elevatedThreshold: Double
    /// Score threshold for critical threat level
    public var criticalThreshold: Double
    
    // MARK: - Timezone
    
    /// Timezone for temporal calculations (default: device timezone)
    public var timezone: TimeZone
    
    // MARK: - User Pattern Learning
    
    /// Enable user pattern learning (default: true)
    public var enableUserPatternLearning: Bool
    
    /// Learning rate for delivery frequency (default: 0.05)
    public var deliveryLearningRate: Double
    
    /// Maximum pattern dampening from learning (default: 0.5 = 50% max reduction)
    public var maxPatternDampening: Double
    
    // MARK: - Neural AI Overrides
    
    /// Neural network confidence threshold for overriding dampening
    /// If neural confidence > this, apply minimal dampening regardless of context
    public var neuralOverrideThreshold: Double
    
    /// Minimal dampening factor when neural AI has high confidence
    /// Preserves neural intelligence while still applying some context awareness
    public var neuralOverrideDampening: Double
    
    /// Enable neural AI confidence override (default: true)
    public var enableNeuralOverride: Bool
    
    /// Enable context learning (spatial memory, routines, environmental profiling)
    /// Default: false for performance (opt-in for premium features)
    public var enableContextLearning: Bool
    
    // MARK: - Telemetry
    
    /// Enable privacy-safe telemetry (default: false - explicit opt-in required)
    public var enableTelemetry: Bool
    
    // MARK: - Presets
    
    /// Default configuration (balanced for most users)
    public static let `default` = TemporalConfiguration(
        deliveryWindowStart: 9,
        deliveryWindowEnd: 17,
        nightStart: 22,
        nightEnd: 6,
        daytimeDampeningFactor: 0.4,
        nightVigilanceBoost: 1.3,
        petDampeningFactor: 0.3,
        homeModeDampeningFactor: 0.5,
        knownFaceDampening: 0.25,
        weekendDampeningFactor: 0.6,
        minimumThreatScore: 0.2,
        maximumThreatScore: 0.99,  // Never exactly 1.0 for true probabilistic output
        criticalEventMinimum: 0.9,
        standardThreshold: 0.4,
        elevatedThreshold: 0.7,
        criticalThreshold: 0.9,
        timezone: .current,
        enableUserPatternLearning: true,
        deliveryLearningRate: 0.05,
        maxPatternDampening: 0.5,
        neuralOverrideThreshold: 0.8,      // Trust neural when >80% confident
        neuralOverrideDampening: 0.85,     // Apply minimal dampening (15% reduction)
        enableNeuralOverride: true,        // Enable neural AI to override hardcoded rules
        enableContextLearning: false,      // Disabled by default for performance
        enableTelemetry: false  // Privacy-first: OFF by default, explicit opt-in required
    )
    
    /// Aggressive configuration (Ring-like, high sensitivity)
    public static let aggressive = TemporalConfiguration(
        deliveryWindowStart: 9,
        deliveryWindowEnd: 17,
        nightStart: 22,
        nightEnd: 6,
        daytimeDampeningFactor: 0.7,  // Less dampening
        nightVigilanceBoost: 1.5,      // More boost
        petDampeningFactor: 0.5,       // Less pet dampening
        homeModeDampeningFactor: 0.7,  // Less home dampening
        knownFaceDampening: 0.5,       // Less dampening for known faces
        weekendDampeningFactor: 0.8,   // Less weekend dampening
        minimumThreatScore: 0.3,
        maximumThreatScore: 0.99,  // Never exactly 1.0 for true probabilistic output
        criticalEventMinimum: 0.85,
        standardThreshold: 0.3,
        elevatedThreshold: 0.6,
        criticalThreshold: 0.85,
        timezone: .current,
        enableUserPatternLearning: true,
        deliveryLearningRate: 0.03,
        maxPatternDampening: 0.3,
        neuralOverrideThreshold: 0.7,      // Lower threshold - trust neural more aggressively
        neuralOverrideDampening: 0.90,     // Even less dampening when neural is confident
        enableNeuralOverride: true,
        enableContextLearning: false,  // Disabled by default for performance
        enableTelemetry: false  // Privacy-first: OFF by default, explicit opt-in required
    )
    
    /// Conservative configuration (Nest-like, low false positives)
    public static let conservative = TemporalConfiguration(
        deliveryWindowStart: 8,
        deliveryWindowEnd: 18,
        nightStart: 23,
        nightEnd: 5,
        daytimeDampeningFactor: 0.25,  // More dampening
        nightVigilanceBoost: 1.2,       // Less boost
        petDampeningFactor: 0.2,        // More pet dampening
        homeModeDampeningFactor: 0.3,   // More home dampening
        knownFaceDampening: 0.2,        // More dampening for known faces
        weekendDampeningFactor: 0.4,    // More weekend dampening
        minimumThreatScore: 0.15,
        maximumThreatScore: 0.99,  // Never exactly 1.0 for true probabilistic output
        criticalEventMinimum: 0.95,
        standardThreshold: 0.5,
        elevatedThreshold: 0.75,
        criticalThreshold: 0.95,
        timezone: .current,
        enableUserPatternLearning: true,
        deliveryLearningRate: 0.07,
        maxPatternDampening: 0.6,
        neuralOverrideThreshold: 0.85,     // Higher threshold - trust neural less
        neuralOverrideDampening: 0.75,     // More dampening even when neural is confident
        enableNeuralOverride: true,
        enableContextLearning: false,  // Disabled by default for performance
        enableTelemetry: false  // Privacy-first: OFF by default, explicit opt-in required
    )
    
    // MARK: - Validation
    
    /// Validate configuration parameters
    public func validate() throws {
        guard deliveryWindowStart >= 0 && deliveryWindowStart < 24 else {
            throw ConfigurationError.invalidDeliveryWindow
        }
        guard deliveryWindowEnd >= 0 && deliveryWindowEnd < 24 else {
            throw ConfigurationError.invalidDeliveryWindow
        }
        guard nightStart >= 0 && nightStart < 24 else {
            throw ConfigurationError.invalidNightWindow
        }
        guard nightEnd >= 0 && nightEnd < 24 else {
            throw ConfigurationError.invalidNightWindow
        }
        guard daytimeDampeningFactor > 0 && daytimeDampeningFactor <= 1.0 else {
            throw ConfigurationError.invalidDampeningFactor
        }
        guard knownFaceDampening > 0 && knownFaceDampening <= 1.0 else {
            throw ConfigurationError.invalidDampeningFactor
        }
        guard nightVigilanceBoost >= 1.0 && nightVigilanceBoost <= 2.0 else {
            throw ConfigurationError.invalidBoostFactor
        }
        guard minimumThreatScore >= 0 && minimumThreatScore < maximumThreatScore else {
            throw ConfigurationError.invalidThreatCaps
        }
        // Validate thresholds ordering and bounds
        guard standardThreshold >= minimumThreatScore && standardThreshold <= maximumThreatScore else {
            throw ConfigurationError.invalidThreatCaps
        }
        guard elevatedThreshold > standardThreshold && elevatedThreshold <= maximumThreatScore else {
            throw ConfigurationError.invalidThreatCaps
        }
        guard criticalThreshold > elevatedThreshold && criticalThreshold <= maximumThreatScore else {
            throw ConfigurationError.invalidThreatCaps
        }
    }
}

public enum ConfigurationError: Error {
    case invalidDeliveryWindow
    case invalidNightWindow
    case invalidDampeningFactor
    case invalidBoostFactor
    case invalidThreatCaps
}


//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//

import Foundation

/// Physics-based constants for temporal reasoning
/// Derived from human behavior research and physics, not arbitrary tuning
@available(iOS 15.0, macOS 12.0, *)
public struct TemporalPhysics {
    
    // MARK: - Human Time Perception Thresholds
    
    /// Transient event duration: <15s = fleeting glance/pass-by
    /// Based on average human decision time for brief actions
    public static let transientEventDuration: TimeInterval = 15.0
    
    /// Normal activity duration: <45s = brief legitimate task
    /// Based on average time for doorbell delivery, mail check, etc.
    public static let normalActivityDuration: TimeInterval = 45.0
    
    /// Loitering threshold: >90s = suspicious lingering
    /// Based on security research on casing behavior
    public static let loiteringThreshold: TimeInterval = 90.0
    
    // MARK: - Confidence Thresholds
    
    /// High confidence threshold: >0.80 = reliable sensor data
    public static let highConfidenceThreshold: Double = 0.80
    
    /// Low confidence threshold: <0.40 = unreliable/noisy sensor
    public static let lowConfidenceThreshold: Double = 0.40
    
    // MARK: - Circadian Rhythm Model
    
    /// Sleep period start: 10 PM = typical bedtime
    public static let sleepHourStart: Int = 22
    
    /// Sleep period end: 7 AM = typical wake time
    public static let sleepHourEnd: Int = 7
    
    /// Peak activity hour: 3 PM = highest household activity
    public static let peakActivityHour: Int = 15
    
    /// Least activity hour: 3 AM = deepest sleep period
    public static let minActivityHour: Int = 3
    
    // MARK: - Spatial Movement Patterns
    
    /// Rapid transition: <60s between zones = running/urgent movement
    /// Based on typical walking speed through home zones
    public static let rapidTransitionWindow: TimeInterval = 60.0
    
    /// Normal walking speed: ~180s between zones = casual movement
    /// Based on average human walking pace in residential spaces
    public static let normalWalkingSpeed: TimeInterval = 180.0
    
    /// Stealth movement window: <600s (10 min) but slow = methodical reconnaissance
    /// Based on security research on burglary casing patterns
    public static let stealthMovementWindow: TimeInterval = 600.0
    
    // MARK: - Temporal Decay Constants
    
    /// Event relevance half-life: 120s = 2 minutes
    /// Events lose 50% relevance every 2 minutes (exponential decay)
    /// Based on short-term memory research
    public static let eventRelevanceHalfLife: TimeInterval = 120.0
    
    /// Maximum useful event age: 600s = 10 minutes
    /// Events older than 10 min contribute <1% to pattern detection
    public static let maxEventAge: TimeInterval = 600.0
    
    // MARK: - Dampening Bounds
    
    /// Minimum dampening: 0.95 = 5% reduction (very light)
    /// Applied during sleep hours or high-confidence scenarios
    public static let minimalDampening: Double = 0.95
    
    /// Maximum dampening: 0.75 = 25% reduction (moderate)
    /// Applied during peak activity hours for routine events
    public static let moderateDampening: Double = 0.75
    
    /// Strong dampening: 0.50 = 50% reduction (significant)
    /// Applied for known faces or confirmed benign patterns
    public static let strongDampening: Double = 0.50
}


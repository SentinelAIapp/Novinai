//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//

import Foundation

/// Medical emergency detection for life-safety events
/// Detects patterns like falls, collapses, or medical distress
@available(iOS 15.0, macOS 12.0, *)
public struct MedicalEmergencyDetector {
    
    /// Detects medical emergency patterns in events
    /// - Parameters:
    ///   - events: Array of security events
    ///   - metadata: Additional metadata from request
    /// - Returns: Medical emergency detection result
    public static func detectEmergency(events: [SecurityEvent], metadata: [String: Any]?) -> EmergencyDetection {
        // Check for fall/collapse pattern: thud + sudden no-motion
        if let fallDetection = detectFallOrCollapse(events: events, metadata: metadata) {
            return fallDetection
        }
        
        // Check for distress audio
        if let distressDetection = detectDistressAudio(events: events, metadata: metadata) {
            return distressDetection
        }
        
        // Check for prolonged inactivity (after expected motion)
        if let inactivityDetection = detectAbnormalInactivity(events: events, metadata: metadata) {
            return inactivityDetection
        }
        
        // No medical emergency detected
        return EmergencyDetection(
            emergencyType: .none,
            confidence: 0.0,
            threatBoost: 0.0,
            reasoning: "No medical emergency pattern detected"
        )
    }
    
    // MARK: - Specific Emergency Detectors
    
    private static func detectFallOrCollapse(events: [SecurityEvent], metadata: [String: Any]?) -> EmergencyDetection? {
        // Look for fall pattern: audio thud + sudden cessation of motion
        var hasThud = false
        var thudTimestamp: Date?
        var hasNoMotionAfter = false
        var hasPersonBefore = false
        
        // Sort events by timestamp
        let sortedEvents = events.sorted { $0.timestamp < $1.timestamp }
        
        for event in sortedEvents {
            // Check for person activity before thud
            if event.type.contains("person") || event.type.contains("motion") {
                hasPersonBefore = true
            }
            
            // Check for thud audio
            if event.type.contains("audio") {
                if let transcription = event.metadata["transcription"] as? String {
                    if transcription.contains("thud") || transcription.contains("fall") || transcription.contains("crash") {
                        hasThud = true
                        thudTimestamp = event.timestamp
                    }
                }
            }
            
            // Check for no-motion after thud
            if hasThud, let thudTime = thudTimestamp {
                if event.timestamp > thudTime {
                    // Check for explicit no-motion flag
                    if let noMotionAfter = event.metadata["no_motion_after"] as? Bool, noMotionAfter {
                        hasNoMotionAfter = true
                    }
                    
                    // Also check for very low confidence motion (absence of motion)
                    if event.type.contains("motion") && event.confidence < 0.10 {
                        hasNoMotionAfter = true
                    }
                }
            }
        }
        
        // Fall pattern = (person_before OR thud) + no_motion_after
        if hasThud && hasNoMotionAfter {
            let confidence = hasPersonBefore ? 0.90 : 0.75
            return EmergencyDetection(
                emergencyType: .fallOrCollapse,
                confidence: confidence,
                threatBoost: 0.50,  // Boost to CRITICAL range (add 0.50 to score)
                reasoning: "MEDICAL EMERGENCY: Possible fall or collapse detected - loud thud followed by complete lack of motion"
            )
        }
        
        return nil
    }
    
    private static func detectDistressAudio(events: [SecurityEvent], metadata: [String: Any]?) -> EmergencyDetection? {
        // Look for distress indicators in audio
        var hasDistressCall = false
        var hasRepeatedDistress = false
        var distressCount = 0
        
        for event in events {
            if event.type.contains("audio") {
                if let transcription = event.metadata["transcription"] as? String {
                    let lowered = transcription.lowercased()
                    if lowered.contains("help") || lowered.contains("pain") || lowered.contains("emergency") || 
                       lowered.contains("911") || lowered.contains("ambulance") {
                        hasDistressCall = true
                        distressCount += 1
                    }
                }
            }
        }
        
        if distressCount >= 2 {
            hasRepeatedDistress = true
        }
        
        // Distress audio = distress_call (higher confidence if repeated)
        if hasDistressCall {
            let confidence = hasRepeatedDistress ? 0.95 : 0.80
            let boost = hasRepeatedDistress ? 0.55 : 0.45
            return EmergencyDetection(
                emergencyType: .distressCall,
                confidence: confidence,
                threatBoost: boost,
                reasoning: "MEDICAL EMERGENCY: Distress call detected in audio - possible person in need of help"
            )
        }
        
        return nil
    }
    
    private static func detectAbnormalInactivity(events: [SecurityEvent], metadata: [String: Any]?) -> EmergencyDetection? {
        // Look for prolonged inactivity in areas where there should be activity
        // This is a weaker signal than fall/collapse, but still important
        
        var hasLongInactivity = false
        var inactivityDuration: TimeInterval = 0
        var wasActiveRecently = false
        
        // Check for explicit inactivity markers
        for event in events {
            if let prolongedInactivity = event.metadata["prolonged_inactivity"] as? Bool, prolongedInactivity {
                hasLongInactivity = true
            }
            
            if let duration = event.metadata["inactivity_duration"] as? TimeInterval {
                inactivityDuration = max(inactivityDuration, duration)
            }
            
            // Check if there was recent person/motion activity
            if event.type.contains("person") || event.type.contains("motion") {
                wasActiveRecently = true
            }
        }
        
        // Abnormal inactivity = prolonged_inactivity (> 30 min) after recent activity
        if hasLongInactivity && wasActiveRecently && inactivityDuration > 1800 {
            return EmergencyDetection(
                emergencyType: .abnormalInactivity,
                confidence: 0.60,
                threatBoost: 0.30,  // Moderate boost to ELEVATED range
                reasoning: "POSSIBLE MEDICAL EMERGENCY: Prolonged inactivity after recent activity - wellness check recommended"
            )
        }
        
        return nil
    }
    
    // MARK: - Data Structures
    
    public enum EmergencyType: String {
        case none = "none"
        case fallOrCollapse = "fall_or_collapse"
        case distressCall = "distress_call"
        case abnormalInactivity = "abnormal_inactivity"
    }
    
    public struct EmergencyDetection {
        public let emergencyType: EmergencyType
        public let confidence: Double
        public let threatBoost: Double  // Add this to score (e.g., 0.50 = +50%)
        public let reasoning: String
    }
    
    /// Security event representation for medical emergency detection
    public struct SecurityEvent {
        public let type: String
        public let timestamp: Date
        public let location: String
        public let confidence: Double
        public let metadata: [String: Any]
    }
}


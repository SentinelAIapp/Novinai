//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//

import Foundation

/// Environmental and sensor quirk detection for distinguishing sensor artifacts from real events
/// Handles: lens obstructions, balloon drifts, light reflections, robot vacuums, ice makers, etc.
@available(iOS 15.0, macOS 12.0, *)
public struct EnvironmentalQuirkDetector {
    
    /// Detects environmental quirk patterns that should be dampened
    /// - Parameters:
    ///   - events: Array of security events
    ///   - metadata: Additional metadata from request
    /// - Returns: Quirk detection result with dampening factor
    public static func detectQuirk(events: [SecurityEvent], metadata: [String: Any]?) -> QuirkDetection {
        // Check for each quirk type in order of specificity
        
        // 1. Lens obstruction (spider web, insect, close object)
        if let lensQuirk = detectLensObstruction(events: events, metadata: metadata) {
            return lensQuirk
        }
        
        // 2. Drifting balloon / floating object
        if let balloonQuirk = detectDriftingBalloon(events: events, metadata: metadata) {
            return balloonQuirk
        }
        
        // 3. Reflected headlights / light patterns
        if let lightQuirk = detectReflectedLight(events: events, metadata: metadata) {
            return lightQuirk
        }
        
        // 4. Robot vacuum
        if let vacuumQuirk = detectRobotVacuum(events: events, metadata: metadata) {
            return vacuumQuirk
        }
        
        // 5. Ice maker crash
        if let iceMakerQuirk = detectIceMaker(events: events, metadata: metadata) {
            return iceMakerQuirk
        }
        
        // 6. Movie/TV audio
        if let tvQuirk = detectTVAudio(events: events, metadata: metadata) {
            return tvQuirk
        }
        
        // No quirk detected
        return QuirkDetection(
            quirkType: .none,
            confidence: 0.0,
            dampeningFactor: 1.0,
            reasoning: "No environmental quirk detected"
        )
    }
    
    // MARK: - Specific Quirk Detectors
    
    private static func detectLensObstruction(events: [SecurityEvent], metadata: [String: Any]?) -> QuirkDetection? {
        // Look for close-to-lens indicators
        var hasCloseToLens = false
        var hasInsectOrWeb = false
        var hasLargeApparentMotion = false
        var hasTinyHeat = false
        
        for event in events {
            if event.type.contains("motion") {
                hasLargeApparentMotion = true
            }
            
            if let closeToLens = event.metadata["close_to_lens"] as? Bool, closeToLens {
                hasCloseToLens = true
            }
            
            if let insectOrWeb = event.metadata["insect_or_web"] as? Bool, insectOrWeb {
                hasInsectOrWeb = true
            }
            
            if let tinyHeat = event.metadata["tiny_heat"] as? Bool, tinyHeat {
                hasTinyHeat = true
            }
        }
        
        // Lens obstruction = motion + (close_to_lens OR insect_or_web)
        if hasLargeApparentMotion && (hasCloseToLens || hasInsectOrWeb) {
            return QuirkDetection(
                quirkType: .lensObstruction,
                confidence: 0.90,
                dampeningFactor: 0.10,  // Suppress to 10% of original score (LOW)
                reasoning: "Likely lens obstruction: object very close to camera (spider web, insect, etc.)"
            )
        }
        
        return nil
    }
    
    private static func detectDriftingBalloon(events: [SecurityEvent], metadata: [String: Any]?) -> QuirkDetection? {
        // Look for balloon indicators: erratic motion, low/no heat, slow
        var hasErratic = false
        var hasLowHeat = false
        var hasSlowMotion = false
        var lowConfidenceCount = 0
        
        for event in events {
            if event.type.contains("motion") && event.confidence < 0.50 {
                lowConfidenceCount += 1
            }
            
            if let erratic = event.metadata["erratic"] as? Bool, erratic {
                hasErratic = true
            }
            
            if let lowHeat = event.metadata["low_heat"] as? Bool, lowHeat {
                hasLowHeat = true
            }
            
            if let slow = event.metadata["slow"] as? Bool, slow {
                hasSlowMotion = true
            }
        }
        
        // Balloon = erratic + (low_heat OR low_confidence)
        if hasErratic && (hasLowHeat || lowConfidenceCount >= 1) {
            return QuirkDetection(
                quirkType: .driftingBalloon,
                confidence: 0.85,
                dampeningFactor: 0.15,  // Suppress to 15% (LOW)
                reasoning: "Likely drifting balloon or floating object: erratic motion with low/no heat signature"
            )
        }
        
        return nil
    }
    
    private static func detectReflectedLight(events: [SecurityEvent], metadata: [String: Any]?) -> QuirkDetection? {
        // Look for light flicker indicators
        var hasLightFlicker = false
        var hasSourceOutside = false
        var hasFastMotion = false
        
        for event in events {
            if let lightFlicker = event.metadata["light_flicker"] as? Bool, lightFlicker {
                hasLightFlicker = true
            }
            
            if let sourceOutside = event.metadata["source_outside"] as? Bool, sourceOutside {
                hasSourceOutside = true
            }
            
            if event.type.contains("motion") && event.confidence < 0.40 {
                hasFastMotion = true
            }
        }
        
        // Reflected light = light_flicker OR (source_outside AND fast_motion)
        if hasLightFlicker || (hasSourceOutside && hasFastMotion) {
            return QuirkDetection(
                quirkType: .reflectedLight,
                confidence: 0.80,
                dampeningFactor: 0.20,  // Suppress to 20% (LOW)
                reasoning: "Likely reflected headlights or light patterns from outside"
            )
        }
        
        return nil
    }
    
    private static func detectRobotVacuum(events: [SecurityEvent], metadata: [String: Any]?) -> QuirkDetection? {
        // Look for robot vacuum indicators: low height, predictable, repetitive
        var hasLowHeight = false
        var hasPredictable = false
        var hasRepetitiveBumping = false
        var hasScheduledTime = false
        
        for event in events {
            if let lowHeight = event.metadata["low_height"] as? Bool, lowHeight {
                hasLowHeight = true
            }
            
            if let predictable = event.metadata["predictable"] as? Bool, predictable {
                hasPredictable = true
            }
            
            if let repetitiveBumping = event.metadata["repetitive_bumping"] as? Bool, repetitiveBumping {
                hasRepetitiveBumping = true
            }
            
            // Check if event is at typical robot vacuum time (3 AM, etc.)
            let calendar = Calendar.current
            let hour = calendar.component(.hour, from: event.timestamp)
            if hour >= 2 && hour <= 4 {
                hasScheduledTime = true
            }
        }
        
        // Robot vacuum = low_height + (predictable OR repetitive_bumping)
        if hasLowHeight && (hasPredictable || hasRepetitiveBumping) {
            let confidence = hasScheduledTime ? 0.90 : 0.75
            return QuirkDetection(
                quirkType: .robotVacuum,
                confidence: confidence,
                dampeningFactor: 0.15,  // Suppress to 15% (LOW)
                reasoning: "Likely robot vacuum cleaner: low-height predictable motion pattern"
            )
        }
        
        return nil
    }
    
    private static func detectIceMaker(events: [SecurityEvent], metadata: [String: Any]?) -> QuirkDetection? {
        // Look for ice maker indicators: audio crash, possible_glass, no motion
        var hasAudioCrash = false
        var hasPossibleGlass = false
        var hasNoMotion = true
        
        for event in events {
            if event.type.contains("audio") {
                if let transcription = event.metadata["transcription"] as? String {
                    if transcription.contains("crash") || transcription.contains("break") {
                        hasAudioCrash = true
                    }
                }
                
                if let possibleGlass = event.metadata["possible_glass"] as? Bool, possibleGlass {
                    hasPossibleGlass = true
                }
            }
            
            if event.type.contains("motion") {
                hasNoMotion = false
            }
        }
        
        // Ice maker = audio_crash + (possible_glass OR no_motion)
        if hasAudioCrash && (hasPossibleGlass || hasNoMotion) {
            return QuirkDetection(
                quirkType: .iceMaker,
                confidence: 0.70,
                dampeningFactor: 0.25,  // Suppress to 25% (LOW-STANDARD)
                reasoning: "Likely ice maker: crash sound without associated motion or person activity"
            )
        }
        
        return nil
    }
    
    private static func detectTVAudio(events: [SecurityEvent], metadata: [String: Any]?) -> QuirkDetection? {
        // Look for TV audio indicators
        var hasTVSource = false
        var hasLoudAudio = false
        var hasGunshot = false
        
        if let audioSource = metadata?["audio_source"] as? String, audioSource == "tv" {
            hasTVSource = true
        }
        
        for event in events {
            if event.type.contains("audio") {
                if let transcription = event.metadata["transcription"] as? String {
                    if transcription.contains("gunshot") || transcription.contains("explosion") || transcription.contains("scream") {
                        hasLoudAudio = true
                        if transcription.contains("gunshot") {
                            hasGunshot = true
                        }
                    }
                }
                
                if let source = event.metadata["source"] as? String, source == "tv" {
                    hasTVSource = true
                }
            }
        }
        
        // TV audio = audio_source:tv OR (loud_audio + tv metadata)
        if hasTVSource {
            return QuirkDetection(
                quirkType: .tvAudio,
                confidence: 0.95,
                dampeningFactor: 0.10,  // Suppress to 10% (LOW)
                reasoning: "Likely TV/movie audio: identified as entertainment source"
            )
        }
        
        return nil
    }
    
    // MARK: - Data Structures
    
    public enum QuirkType: String {
        case none = "none"
        case lensObstruction = "lens_obstruction"
        case driftingBalloon = "drifting_balloon"
        case reflectedLight = "reflected_light"
        case robotVacuum = "robot_vacuum"
        case iceMaker = "ice_maker"
        case tvAudio = "tv_audio"
    }
    
    public struct QuirkDetection {
        public let quirkType: QuirkType
        public let confidence: Double
        public let dampeningFactor: Double  // Multiply score by this (e.g., 0.15 = 85% reduction)
        public let reasoning: String
    }
    
    /// Security event representation for quirk detection
    public struct SecurityEvent {
        public let type: String
        public let timestamp: Date
        public let location: String
        public let confidence: Double
        public let metadata: [String: Any]
    }
}


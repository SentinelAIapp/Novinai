//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// User intent/scenario classification for natural language generation
@available(iOS 15.0, macOS 12.0, *)
public enum Intent: String, Codable {
    case delivery
    case familyReturn
    case petActivity
    case intruder
    case maintenance
    case neighborVisit
    case emergency
    case environmental
    case sensorGlitch
    case unknown
    
    /// Human-readable description of this intent
    public var description: String {
        switch self {
        case .delivery:
            return "package delivery"
        case .familyReturn:
            return "family member"
        case .petActivity:
            return "pet activity"
        case .intruder:
            return "unknown person"
        case .maintenance:
            return "maintenance work"
        case .neighborVisit:
            return "neighbor visit"
        case .emergency:
            return "emergency situation"
        case .environmental:
            return "environmental event"
        case .sensorGlitch:
            return "sensor issue"
        case .unknown:
            return "activity"
        }
    }
    
    /// Is this intent inherently benign?
    public var isBenign: Bool {
        switch self {
        case .delivery, .familyReturn, .petActivity, .neighborVisit, .maintenance, .environmental, .sensorGlitch:
            return true
        case .intruder, .emergency, .unknown:
            return false
        }
    }
}

/// Classifies user intent from technical reasoning and context
@available(iOS 15.0, macOS 12.0, *)
public struct IntentClassifier {
    
    /// Classify intent from AI reasoning and event context
    /// - Parameters:
    ///   - reasoning: Technical reasoning string from AI
    ///   - eventType: Type of event detected
    ///   - chainPattern: Detected chain pattern name (if any)
    ///   - metadata: Event metadata for additional signals
    /// - Returns: Classified user intent
    public static func classify(
        from reasoning: String,
        eventType: EventType,
        chainPattern: String?,
        metadata: [String: Any] = [:]
    ) -> Intent {
        let lower = reasoning.lowercased()
        
        // PRIORITY 0: Conflict Detection (OVERRIDES ALL OTHER INTENTS)
        // If presence conflict or multi-zone simultaneity detected, treat as suspicious
        let presenceConflict = (metadata["presence_conflict"] as? Bool) ?? false
        let multiZone = (metadata["multi_zone_simultaneity"] as? Double) ?? 0.0
        let geoMode = (metadata["geolocation_mode"] as? String)?.lowercased() ?? ""
        let sysMode = reasoning.contains("home mode: home") ? "home" : "away"
        
        // Special case: if phone says home but system says away, this might be a false alarm
        // The user may have just arrived home and not updated the system
        if presenceConflict && geoMode == "home" && sysMode == "away" {
            // Check for other suspicious signals before overriding
            let hasOtherSuspiciousSignals = 
                reasoning.contains("tool") || 
                reasoning.contains("multiple areas") || 
                reasoning.contains("unusual hour") ||
                multiZone > 0.5
                
            if !hasOtherSuspiciousSignals {
                // Likely the user just arrived home - don't override to intruder
                return .familyReturn
            }
        }
        
        if presenceConflict || multiZone > 0.5 {
            // Don't return benign intents when conflicts are present
            if let pattern = chainPattern?.lowercased() {
                if pattern.contains("prowler") || pattern.contains("forced_entry") || pattern.contains("intrusion") {
                    return .intruder
                }
            }
            // Default to intruder when conflicts detected
            return .intruder
        }
        
        // Priority 1: Chain patterns (highest confidence intent signals)
        if let pattern = chainPattern?.lowercased() {
            if pattern.contains("delivery") || pattern.contains("package") {
                return .delivery
            }
            if pattern.contains("pet_false_positive") || pattern.contains("pet") {
                return .petActivity
            }
            if pattern.contains("prowler") || pattern.contains("forced_entry") || pattern.contains("intrusion") {
                return .intruder
            }
            if pattern.contains("environmental") || pattern.contains("earthquake") || pattern.contains("seismic") {
                return .environmental
            }
            if pattern.contains("sensor_failure") || pattern.contains("oscillating") {
                return .sensorGlitch
            }
        }
        
        // Priority 2: Event type classification
        if eventType.isEmergency {
            return .emergency
        }
        
        // 🆕 FIX 4: Pet detection BEFORE delivery (prevent misclassification)
        if eventType == .pet {
            return .petActivity
        }
        
        // Priority 3: Metadata signals
        if let face = metadata["face"] as? String, face.lowercased() == "known" {
            return .familyReturn
        }
        if let authorized = metadata["authorized"] as? String, !authorized.isEmpty {
            if authorized.lowercased().contains("cleaner") || authorized.lowercased().contains("maintenance") {
                return .maintenance
            }
        }
        if metadata["pet"] as? Bool == true {
            return .petActivity
        }
        if metadata["environmental"] != nil || metadata["seismic"] as? Bool == true {
            return .environmental
        }
        
        // 🆕 FIX 4: Object detection refinement (package vs unknown object)
        if eventType == .package || eventType == .packageDelivery {
            return .delivery
        }
        
        // Priority 4: Reasoning keyword analysis
        if lower.contains("package") || lower.contains("delivery") || lower.contains("package_drop") {
            return .delivery
        }
        if lower.contains("known") && lower.contains("face") {
            return .familyReturn
        }
        if lower.contains("pet") || eventType == .pet {
            return .petActivity
        }
        if lower.contains("maintenance") || lower.contains("scheduled") || lower.contains("tool") && lower.contains("weekend") {
            return .maintenance
        }
        if lower.contains("neighbor") || lower.contains("semi_known") {
            return .neighborVisit
        }
        if lower.contains("environmental") || lower.contains("wind") || lower.contains("earthquake") {
            return .environmental
        }
        if lower.contains("oscillating") || lower.contains("sensor") && lower.contains("failure") {
            return .sensorGlitch
        }
        
        // Priority 5: Default based on event type
        if eventType == .doorbell {
            return .delivery  // Doorbells are usually deliveries
        }
        if eventType == .pet {
            return .petActivity
        }
        if eventType == .vehicle {
            return .delivery  // Vehicles often indicate deliveries
        }
        
        // Final fallback: unknown/intruder for anything suspicious
        return .unknown
    }
}


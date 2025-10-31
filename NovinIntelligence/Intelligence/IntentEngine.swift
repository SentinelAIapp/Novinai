//
// IntentEngine.swift
// Determine WHY someone is at the property
//

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public struct IntentEngine {
    
    public enum Intent {
        case resident(confidence: Double)
        case delivery(confidence: Double)
        case maintenance(confidence: Double)
        case social(confidence: Double)
        case passingBy(confidence: Double)
        case suspicious(confidence: Double)
        case breakIn(confidence: Double)
        case emergency(confidence: Double)
        
        public var type: String {
            switch self {
            case .resident: return "resident"
            case .delivery: return "delivery"
            case .maintenance: return "maintenance"
            case .social: return "social"
            case .passingBy: return "passingBy"
            case .suspicious: return "suspicious"
            case .breakIn: return "breakIn"
            case .emergency: return "emergency"
            }
        }
        
        public var isHighImpact: Bool {
            switch self {
            case .breakIn, .emergency:
                return true
            case .suspicious(let confidence):
                return confidence >= 0.85
            default:
                return false
            }
        }

        public var confidence: Double {
            switch self {
            case .resident(let c),
                 .delivery(let c),
                 .maintenance(let c),
                 .social(let c),
                 .passingBy(let c),
                 .suspicious(let c),
                 .breakIn(let c),
                 .emergency(let c):
                return c
            }
        }
    }
    
    public static func recognize(context: ContextExtractor.EventContext) -> Intent {
        // EMERGENCY OVERRIDE: Environmental hazards
        if context.hasSmoke || context.hasCO {
            // Use context confidence to allow scaling in ThreatAssessor
            let conf = max(0.0, min(1.0, context.confidence))
            return .emergency(confidence: conf)
        }
        // FORCED ENTRY = BREAK-IN (highest priority)
        if context.hasForcedEntry {
            return .breakIn(confidence: 0.95)
        }
        
        // KNOWN PERSON WITH VALID ENTRY = RESIDENT
        if context.personType == .known && context.hasValidEntry {
            return .resident(confidence: 0.95)
        }
        
        // KNOWN PERSON WITHOUT ENTRY = SOCIAL VISIT
        if context.personType == .known {
            return .social(confidence: 0.85)
        }
        
        // SERVICE WORKER = MAINTENANCE
        if context.personType == .serviceWorker && 
           context.timeOfDay == .daytime &&
           context.zoneType != .interior {
            return .maintenance(confidence: 0.90)
        }
        
        // DELIVERY PERSON = DELIVERY
        if context.personType == .delivery &&
           context.timeOfDay == .daytime &&
           context.zoneType != .interior {
            return .delivery(confidence: 0.90)
        }
        
        // UNIFORM ONLY (no tools/package) = LIKELY DELIVERY
        if context.hasUniform && 
           context.timeOfDay == .daytime &&
           context.duration < 60 &&
           context.zoneType != .interior {
            return .delivery(confidence: 0.75)
        }
        
        // PUBLIC SPACE: Day vs Night
        if context.zoneType == .publicSpace {
            if context.timeOfDay == .night {
                return .suspicious(confidence: 0.75)
            } else {
                return .passingBy(confidence: 0.80)
            }
        }
        // DELIVERY HEURISTIC: Front door daytime activity → delivery (avoid escalation)
        if context.timeOfDay == .daytime &&
           context.zoneType == .perimeter &&
           context.location.lowercased().contains("front_door") {
            return .delivery(confidence: 0.80)
        }
        // NIGHTTIME BASELINE: Non-public space nighttime presence → suspicious
        if context.timeOfDay == .night &&
           (context.zoneType == .perimeter || context.zoneType == .interior) {
            return .suspicious(confidence: 0.75)
        }
        // PROWLER: Multi-zone quick succession (regardless of time)
        if context.zoneCount >= 3 && context.eventSpanSeconds <= 60 {
            return .suspicious(confidence: 0.90)
        }
        // DAYTIME PERIMETER UNKNOWN = PASSING BY (avoid over-escalation at 3 PM)
        if context.timeOfDay == .daytime &&
           context.zoneType == .perimeter &&
           context.personType == .unknown &&
           context.activityType != .loitering {
            return .passingBy(confidence: 0.55)
        }
        
        // INTERIOR + UNKNOWN + NIGHT = BREAK-IN
        if context.zoneType == .interior &&
           context.personType == .unknown &&
           context.timeOfDay == .night &&
           context.homeMode == .away {
            return .breakIn(confidence: 0.85)
        }
        
        // LOITERING + MULTIPLE ZONES = SUSPICIOUS (proactive analysis)
        if context.activityType == .loitering &&
           context.zoneCount >= 2 {
            // Proactive threat assessment: systematic reconnaissance pattern
            let riskMultiplier = context.timeOfDay == .night ? 1.2 : 1.0
            let confidence = min(0.95, 0.75 * riskMultiplier)
            return .suspicious(confidence: confidence)
        }
        
        // PROACTIVE: UNKNOWN PERSON + NIGHTTIME = SUSPICIOUS
        if context.personType == .unknown &&
           context.timeOfDay == .night &&
           context.zoneType != .publicSpace {
            // Proactive analysis: nighttime unknown presence = high risk
            let riskMultiplier = context.homeMode == .away ? 1.3 : 1.1
            let confidence = min(0.90, 0.70 * riskMultiplier)
            return .suspicious(confidence: confidence)
        }
        
        // PROACTIVE: UNKNOWN PERSON + INTERIOR = BREAK-IN ATTEMPT
        // BUT: Only if property is away OR nighttime - don't trigger on daytime home mode
        // During 'home' mode + daytime, interior motion is expected (residents, pets, etc.)
        if context.personType == .unknown &&
           context.zoneType == .interior &&
           !context.hasValidEntry &&
           (context.homeMode == .away || context.timeOfDay == .night) {
            // Proactive analysis: unauthorized interior access when property should be empty
            let confidence = context.timeOfDay == .night ? 0.95 : 0.85
            return .breakIn(confidence: confidence)
        }
        
        // ENVIRONMENTAL = PASSING BY (low threat)
        if context.isEnvironmental {
            return .passingBy(confidence: 0.80)
        }
        
        // MOTION-ONLY IN INTERIOR (could be pet, environmental, or resident)
        if context.zoneType == .interior && 
           context.personType == .unknown &&
           context.confidence < 0.60 {
            // Low confidence interior motion = likely environmental/pet
            return .passingBy(confidence: 0.60)
        }
        
        // DEFAULT = SUSPICIOUS (unknown person on property)
        if context.zoneType == .perimeter || context.zoneType == .interior {
            let conf = context.timeOfDay == .night ? 0.70 : 0.55
            return .suspicious(confidence: conf)
        }
        
        // FALLBACK = PASSING BY
        return .passingBy(confidence: 0.50)
    }
}

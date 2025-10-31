//
// ContextExtractor.swift
// Extract WHO/WHAT/WHERE/WHEN from events
//

import Foundation

// Types are already public in the NovinIntelligence module

@available(iOS 15.0, macOS 12.0, *)
public struct ContextExtractor {
    
    // MARK: - Types
    
    public enum PersonType {
        case known              // Face recognized or valid code/key
        case serviceWorker      // Uniform + tools/vehicle
        case delivery           // Uniform + package
        case unknown            // No identification
    }
    
    public enum ActivityType {
        case entering           // Coming into property
        case exiting            // Leaving property
        case working            // Tools + extended duration
        case delivering         // Brief + front door
        case loitering          // Lingering without clear purpose
        case passing            // Just moving through
    }
    
    public enum ZoneType {
        case publicSpace        // Street/sidewalk
        case perimeter          // Yard/driveway
        case interior           // Inside home
    }
    
    public enum TimeOfDay {
        case daytime            // 7 AM - 7 PM
        case evening            // 7 PM - 11 PM
        case night              // 11 PM - 7 AM
    }
    
    public struct EventContext {
        // WHO
        public let personType: PersonType
        public let hasValidEntry: Bool
        public let isKnownFace: Bool
        
        // WHAT
        public let activityType: ActivityType
        public let hasTools: Bool
        public let hasPackage: Bool
        public let hasUniform: Bool
        public let hasVehicle: Bool
        public let duration: TimeInterval
        
        // WHERE
        public let zoneType: ZoneType
        public let location: String
        public let zoneCount: Int
        
        // WHEN
        public let timeOfDay: TimeOfDay
        public let hour: Int
        public let homeMode: HomeMode
        
        // METADATA
        public let confidence: Double
        public let hasForcedEntry: Bool
        public let isEnvironmental: Bool
        public let hasSmoke: Bool
        public let hasCO: Bool

        // PATTERN SIGNALS
        public let motionEventCount: Int
        public let eventSpanSeconds: TimeInterval
    }
    
    // MARK: - Extraction
    
    public static func extract(from events: [[String: Any]], metadata: [String: Any]?, timestamp: TimeInterval) -> EventContext {
        // Extract WHO
        var isKnownFace = false
        var hasValidEntry = false
        var hasUniform = false
        var hasPackage = false
        var hasTools = false
        var hasVehicle = false
        var hasForcedEntry = false
        var isEnvironmental = false
        var hasPersonEvent = false
        var hasSmoke = false
        var hasCO = false
        
        for event in events {
            let type = (event["type"] as? String) ?? ""
            let meta = (event["metadata"] as? [String: Any]) ?? [:]
            
            // Person detection
            if type == "person" || type == "face" || type == "person_detected" || meta["person_detected"] as? Bool == true {
                hasPersonEvent = true
                if (meta["face"] as? String) == "known" || meta["isKnown"] as? Bool == true || meta["is_known_person"] as? Bool == true {
                    isKnownFace = true
                }
            }
            
            // Entry detection
            if type == "door" {
                if meta["key_used"] as? Bool == true {
                    hasValidEntry = true
                }
                if meta["code_used"] as? Bool == true && meta["valid_code"] as? Bool == true {
                    hasValidEntry = true
                }
                if meta["forced"] as? Bool == true {
                    hasForcedEntry = true
                }
            }

            // Glass break implies forced entry (treat as breach indicator)
            if type.lowercased() == "glassbreak" || type.lowercased() == "glass_break" || type.lowercased().contains("glass") {
                hasForcedEntry = true
            }
            
            // Service indicators
            if meta["uniform"] as? Bool == true {
                hasUniform = true
            }
            if meta["carrying_package"] as? Bool == true {
                hasPackage = true
            }
            if meta["tools"] as? Bool == true || meta["tool"] != nil {
                hasTools = true
            }
            if type == "vehicle" {
                hasVehicle = true
            }
            
            // Environmental
            if meta["environmental"] as? Bool == true {
                isEnvironmental = true
            }
            
            // Pet detection
            if meta["pet"] as? Bool == true {
                isEnvironmental = true  // Treat pet activity as environmental
            }
            
            if type == "smoke" {
                hasSmoke = true
            }
            if type == "co" {
                hasCO = true
            }
        }
        
        // Determine person type
        let personType: PersonType
        if isKnownFace || hasValidEntry {
            personType = .known
        } else if hasPersonEvent {
            // Actual person detected
            if hasUniform && (hasTools || hasVehicle) {
                personType = .serviceWorker
            } else if hasUniform && hasPackage {
                personType = .delivery
            } else if hasUniform {
                // Uniform alone during daytime = likely delivery/service
                personType = .delivery
            } else {
                personType = .unknown
            }
        } else {
            // No person event = just motion/environmental
            personType = .unknown
        }
        
        // Extract WHERE
        var locations: Set<String> = []
        var location = "unknown"
        for event in events {
            let meta = (event["metadata"] as? [String: Any]) ?? [:]
            if let loc = (event["location"] as? String) ?? (meta["location"] as? String) {
                locations.insert(loc.lowercased())
                location = loc
            }
        }
        if let metaLoc = metadata?["location"] as? String {
            location = metaLoc
        }
        
        let zoneType: ZoneType
        let locationLower = location.lowercased()
        if locationLower.contains("street") || locationLower.contains("sidewalk") || locationLower.contains("road") {
            zoneType = .publicSpace
        } else if locationLower.contains("living") || locationLower.contains("kitchen") || 
                  locationLower.contains("bedroom") || locationLower.contains("bathroom") || 
                  locationLower.contains("hallway") {
            zoneType = .interior
        } else {
            zoneType = .perimeter
        }
        
        // Extract WHEN
        let calendar = Calendar.current
        let date = Date(timeIntervalSince1970: timestamp)
        let hour = calendar.component(.hour, from: date)
        
        let timeOfDay: TimeOfDay
        if hour >= 7 && hour < 19 {
            timeOfDay = .daytime
        } else if hour >= 19 && hour < 23 {
            timeOfDay = .evening
        } else {
            timeOfDay = .night
        }
        
        let homeMode = HomeMode.parse((metadata?["home_mode"] as? String))
        
        // Extract WHAT (activity)
        var totalDuration: TimeInterval = 0
        var maxDuration: TimeInterval = 0
        var hasDoorEvent = false
        var hasMotionOnly = false
        var motionEventCount = 0
        var earliestTs: Double? = nil
        var latestTs: Double? = nil
        
        for event in events {
            let type = (event["type"] as? String) ?? ""
            let meta = (event["metadata"] as? [String: Any]) ?? [:]
            let duration = (meta["duration"] as? Double) ?? 0
            
            totalDuration += duration
            maxDuration = max(maxDuration, duration)
            
            if type == "door" {
                hasDoorEvent = true
            }
            if type == "motion" {
                hasMotionOnly = true
                motionEventCount += 1
            }

            if let ts = event["timestamp"] as? Double {
                if earliestTs == nil || ts < (earliestTs ?? ts) { earliestTs = ts }
                if latestTs == nil || ts > (latestTs ?? ts) { latestTs = ts }
            }
        }
        
        let activityType: ActivityType
        if hasTools && maxDuration > 60 {
            activityType = .working
        } else if hasPackage || (hasUniform && maxDuration < 30) {
            activityType = .delivering
        } else if hasDoorEvent {
            activityType = .entering
        } else if maxDuration > 30 && !hasTools {
            activityType = .loitering
        } else {
            activityType = .passing
        }

        let eventSpanSeconds: TimeInterval = {
            if let start = earliestTs, let end = latestTs, end >= start { return end - start }
            return 0
        }()

        // Extract confidence - simple default when missing (confidence isn't critical)
        // Threat assessment is based on STORY/PATTERN, not confidence values
        var avgConfidence = 0.0
        var confCount = 0
        
        for event in events {
            if let conf = event["confidence"] as? Double {
                avgConfidence += conf
                confCount += 1
            }
        }
        
        if confCount > 0 {
            avgConfidence /= Double(confCount)
        } else {
            // Simple default - confidence isn't used for threat determination
            // Threat levels come from the STORY (what happened, where, when, patterns)
            avgConfidence = 0.0
        }
        
        return EventContext(
            personType: personType,
            hasValidEntry: hasValidEntry,
            isKnownFace: isKnownFace,
            activityType: activityType,
            hasTools: hasTools,
            hasPackage: hasPackage,
            hasUniform: hasUniform,
            hasVehicle: hasVehicle,
            duration: maxDuration,
            zoneType: zoneType,
            location: location,
            zoneCount: locations.count,
            timeOfDay: timeOfDay,
            hour: hour,
            homeMode: homeMode,
            confidence: avgConfidence,
            hasForcedEntry: hasForcedEntry,
            isEnvironmental: isEnvironmental,
            hasSmoke: hasSmoke,
            hasCO: hasCO,
            motionEventCount: motionEventCount,
            eventSpanSeconds: eventSpanSeconds
        )
    }
}


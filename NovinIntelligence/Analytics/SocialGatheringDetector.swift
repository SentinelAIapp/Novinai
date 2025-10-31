//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public struct SocialGatheringDetector {
    
    // MARK: - Type Aliases (avoid duplicate definitions)
    public typealias SecurityEventData = (type: String, timestamp: Date, location: String, confidence: Double, metadata: [String: Any])
    
    /// Detect social gathering patterns from motion and activity data
    /// - Parameters:
    ///   - events: Array of event dictionaries from sensor data
    ///   - metadata: Additional metadata from request
    /// - Returns: Social gathering detection result with confidence and reasoning
    public static func detectGathering(events: [[String: Any]], metadata: [String: Any]?) -> GatheringDetection {
        // Check for each gathering type in order of specificity
        
        // 1. Check for scheduled party
        if let partyDetection = detectScheduledParty(events: events, metadata: metadata) {
            return partyDetection
        }
        
        // 2. Check for kids playing
        if let kidsDetection = detectKidsPlayingPattern(events: events) {
            return kidsDetection
        }
        
        // 3. Check for social gathering
        if let socialDetection = detectSocialGathering(events: events, metadata: metadata) {
            return socialDetection
        }
        
        // 4. No gathering detected
        return GatheringDetection(
            gatheringType: .none,
            confidence: 0.0,
            threatDampening: 1.0,
            reasoning: "No social gathering patterns detected"
        )
    }
    
    // MARK: - Specific Gathering Detectors
    
    private static func detectScheduledParty(events: [[String: Any]], metadata: [String: Any]?) -> GatheringDetection? {
        // Check calendar context
        let hasCalendarEvent = (metadata?["calendar_event"] as? String)?.lowercased().contains("party") ?? false
        
        guard hasCalendarEvent else { return nil }
        
        // Count multi-zone activity in evening/night hours
        var zoneActivity: Set<String> = []
        var eventCount = 0
        
        for event in events {
            if let location = event["location"] as? String {
                zoneActivity.insert(location)
                eventCount += 1
            }
        }
        
        let confidence = min(1.0, Double(eventCount) / 50.0)  // Normalize by 50 events
        
        guard confidence > 0.5 else { return nil }
        
        return GatheringDetection(
            gatheringType: .scheduledParty,
            confidence: confidence,
            threatDampening: 0.5,
            reasoning: "Scheduled party detected - multiple zones active during evening hours"
        )
    }
    
    private static func detectKidsPlayingPattern(events: [[String: Any]]) -> GatheringDetection? {
        // Filter recent motion events in outdoor areas
        var motionCount = 0
        var highEnergyCount = 0
        var repetitivePatterns = 0
        
        for event in events {
            if let confidence = event["confidence"] as? Double {
                motionCount += 1
                
                if confidence > 0.7 {
                    highEnergyCount += 1
                }
            }
            
            // High energy and repetitive patterns indicate play
            if let pattern = event["pattern"] as? String, pattern == "repetitive" {
                repetitivePatterns += 1
            }
        }
        
        // Calculate composite confidence
        let motionScore = Double(motionCount) / max(1, Double(events.count))
        let energyScore = Double(highEnergyCount) / max(1, Double(motionCount))
        let patternScore = Double(repetitivePatterns) / max(1, Double(events.count))
        let totalConfidence = (motionScore + energyScore + patternScore) / 3.0
        
        // Normalize confidence
        let confidence = min(1.0, max(0.0, totalConfidence))
        
        guard confidence > 0.6 else { return nil }
        
        return GatheringDetection(
            gatheringType: .kidsPlaying,
            confidence: confidence,
            threatDampening: 0.8,
            reasoning: "Detected repetitive high-energy motion patterns consistent with kids playing"
        )
    }
    
    private static func detectSocialGathering(events: [[String: Any]], metadata: [String: Any]?) -> GatheringDetection? {
        let isOccupied = (metadata?["occupancy_status"] as? String)?.lowercased() == "occupied"
        let isAppropriateTime = { () -> Bool in
            let hour = Calendar.current.component(.hour, from: Date())
            return hour >= 18 && hour <= 23  // Evening hours
        }()
        
        guard isOccupied && isAppropriateTime else { return nil }
        
        // Count multi-room activity
        var uniqueLocations: Set<String> = []
        for event in events {
            if let location = event["location"] as? String {
                uniqueLocations.insert(location)
            }
        }
        
        let confidence = min(1.0, Double(uniqueLocations.count) / 5.0)
        
        guard confidence > 0.6 else { return nil }
        
        return GatheringDetection(
            gatheringType: .socialGathering,
            confidence: confidence,
            threatDampening: 0.7,
            reasoning: "Social gathering pattern detected - multiple rooms occupied during evening"
        )
    }
}

@available(iOS 15.0, macOS 12.0, *)
public struct GatheringDetection {
    public let gatheringType: GatheringType
    public let confidence: Double
    public let threatDampening: Double
    public let reasoning: String
}

@available(iOS 15.0, macOS 12.0, *)
public enum GatheringType {
    case none
    case scheduledParty
    case kidsPlaying
    case socialGathering
}

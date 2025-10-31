//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//

import Foundation
import CoreLocation

/// Enhances narratives with geofence-based context
@available(iOS 14.0, macOS 11.0, *)
public struct GeofenceNarrativeEnhancer {
    
    /// Enhances a narrative with geofence context
    /// - Parameters:
    ///   - narrative: Original narrative
    ///   - geofenceContext: Geofence context
    ///   - eventType: Primary event type
    ///   - location: Event location
    ///   - threatLevel: Assessed threat level
    /// - Returns: Enhanced narrative with resident context
    public static func enhanceNarrative(
        narrative: String,
        geofenceContext: GeofenceContext,
        eventType: String,
        location: String,
        threatLevel: ThreatLevel
    ) -> String {
        // 🔧 FIX: Use actual geofence state, don't contradict reality
        
        // Priority order:
        // 1. Medical/life-safety events (no geofence override)
        // 2. Critical threats (always prioritize)
        // 3. Recent arrivals (explain low-threat motion)
        // 4. Approaching residents (context for motion)
        // 5. All residents away (elevate concern)
        
        // Medical/life-safety: Don't modify these narratives
        if narrative.contains("MEDICAL EMERGENCY") || narrative.contains("URGENT") {
            return narrative
        }
        
        // Scenario 1: Recent resident arrival (explains motion)
        if geofenceContext.hasRecentEntry(within: 300) {
            let resident = geofenceContext.recentEntries.first!.resident
            
            if (eventType.contains("motion") || eventType.contains("door")) && 
               (threatLevel == .standard || threatLevel == .low) {
                return "Motion at \(location) likely caused by \(resident.name) who just arrived home."
            }
        }
        
        // Scenario 2: All residents away (no one should be home)
        if geofenceContext.allResidentsAway {
            // 🔧 FIX: ALWAYS mention residents are away for elevated+ threats
            if threatLevel == .elevated || threatLevel == .critical {
                // Check if narrative already mentions this (avoid duplication)
                if !narrative.lowercased().contains("no residents") && 
                   !narrative.lowercased().contains("empty") &&
                   !narrative.lowercased().contains("away") {
                    return "⚠️ All residents are away. " + narrative
                }
            }
        }
        
        // Scenario 3: Approaching resident (within 3 minutes)
        if let approaching = geofenceContext.residentsApproaching.first, 
           approaching.eta < 180 {
            
            let etaMinutes = max(1, Int(ceil(approaching.eta / 60)))
            let etaText = etaMinutes == 1 ? "about 1 minute" : "about \(etaMinutes) minutes"
            
            // Only mention for motion/door events at front of property
            if (eventType.contains("motion") || eventType.contains("door")) &&
               (location.contains("front") || location.contains("yard") || location.contains("driveway")) {
                
                if threatLevel == .standard || threatLevel == .low {
                    return "Motion at \(location). Note: \(approaching.resident.name) is approaching home (arriving in \(etaText))."
                } else {
                    // For elevated threats, still show approaching but don't dismiss
                    return narrative + " Note: \(approaching.resident.name) is approaching home (arriving in \(etaText))."
                }
            }
        }
        
        // Scenario 4: Critical event while residents home (life-safety priority)
        if !geofenceContext.residentsAtHome.isEmpty && 
           (eventType.contains("glass") || eventType.contains("forced") || eventType.contains("break")) &&
           threatLevel == .critical {
            
            let residentCount = geofenceContext.residentsAtHome.count
            let residentText = residentCount == 1 ? "a resident is" : "\(residentCount) residents are"
            return "🚨 URGENT: \(narrative) - \(residentText) currently home."
        }
        
        // Scenario 5: Multiple residents home with elevated activity
        if geofenceContext.residentsAtHome.count >= 2 && 
           threatLevel == .elevated &&
           !eventType.contains("glass") &&
           !eventType.contains("forced") {
            
            return narrative + " (Note: \(geofenceContext.residentsAtHome.count) residents are home)"
        }
        
        // Scenario 6: Single resident home with standard activity
        if geofenceContext.residentsAtHome.count == 1 && 
           (threatLevel == .low || threatLevel == .standard) &&
           (eventType.contains("motion") || eventType.contains("door")) {
            
            let resident = geofenceContext.residentsAtHome.first!
            // Only explain if it's likely them
            if location.contains("living") || location.contains("kitchen") || location.contains("bedroom") {
                return "Motion at \(location) - \(resident.name) is home."
            }
        }
        
        return narrative
    }
    
    /// Replaces generic detection narrative with resident-aware narrative
    /// - Parameters:
    ///   - narrative: Original narrative
    ///   - replacement: Resident-aware replacement
    /// - Returns: Enhanced narrative
    private static func replaceGenericWithResident(narrative: String, replacement: String) -> String {
        // Common patterns for generic detection narratives
        let patterns = [
            "Motion detected at .*\\.",
            "Activity detected at .*\\.",
            "Movement detected at .*\\.",
            "Motion observed at .*\\."
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(narrative.startIndex..<narrative.endIndex, in: narrative)
                if regex.firstMatch(in: narrative, range: range) != nil {
                    return replacement
                }
            }
        }
        
        // If no pattern matched, append to the narrative
        return replacement
    }
}

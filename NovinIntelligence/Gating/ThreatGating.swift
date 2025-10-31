//
// ThreatGating.swift
// Unified gating policy for final score/confidence adjustments (Swift-only)
//

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public enum ThreatGating {
    public static func apply(
        score: Double,
        confidence: Double,
        chainName: String?,
        eventType: EventType,
        isNight: Bool,
        homeMode: HomeMode,
        highCrime: Double,
        config: TemporalConfiguration
    ) -> (score: Double, confidence: Double) {
        var s = score
        var c = confidence

        // Strong intrusion floors
        if let chain = chainName?.lowercased() {
            if chain.contains("active_break_in") || chain.contains("forced_entry") || chain.contains("interior_breach") {
                s = max(s, config.criticalThreshold)
                c = max(c, 0.95)
            } else if chain.contains("intrusion_roam") {
                let floor = (homeMode == .away || isNight) ? config.elevatedThreshold : config.standardThreshold
                s = max(s, floor)
                c = max(c, 0.88)
            } else if chain.contains("package_delivery") || chain.contains("environmental_event") {
                // De-escalations shouldn't exceed STANDARD
                s = min(s, config.standardThreshold)
                c = max(c, min(0.85, c))
            }
        }

        // Late night motion/person cap to at least STANDARD
        if (isNight || homeMode == .sleep) && (eventType.isMotionBased || eventType == .person) {
            s = max(s, config.standardThreshold)
        }

        // High crime contextual floor (light)
        if highCrime >= 0.75 && (isNight || homeMode == .away || homeMode == .vacation || homeMode == .sleep) && (eventType.isMotionBased || eventType.isDoorWindowSensor) {
            s = max(s, 0.72)
        }

        // Clamp to safety caps
        s = min(max(s, config.minimumThreatScore), config.maximumThreatScore)
        c = min(max(c, 0.0), 1.0)
        return (s, c)
    }
}

//
// UniversalChainScorer.swift
// Generic chain scoring templates for EventGraphActor
//

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public enum UniversalChainScorer {
    public struct PatternResult: Sendable {
        public let name: String
        public let threatDelta: Double
        public let confidence: Double
        public let reasoning: String
    }

    public static func score(nodes: [EventGraphActor.Node], reference: Date) -> PatternResult? {
        guard !nodes.isEmpty else { return nil }
        // Priority order: environmental → critical intrusions → prowler → deliveries → diagnostics → de-escalations
        if let result = detectEnvironmental(nodes, reference) { return result }
        if let result = detectActiveBreakIn(nodes) { return result }
        if let result = detectForcedEntry(nodes, reference) { return result }
        if let result = detectIntrusionRoam(nodes, reference) { return result }
        if let result = detectIntrusionSequence(nodes) { return result }
        if let result = detectProwler(nodes, reference) { return result }
        if let result = detectSuspiciousLoitering(nodes, reference) { return result }
        // detectMultiDeviceConflict not implemented yet - skip
        if let result = detectOscillatingLoop(nodes, reference) { return result }
        if let result = detectSensorFailure(nodes, reference) { return result }
        if let result = detectPetFalsePositive(nodes, reference) { return result }
        return detectDelivery(nodes)
    }

    // MARK: - Helpers

    private static func isInterior(_ loc: String) -> Bool {
        let l = loc.lowercased()
        let interior = ["living","hall","kitchen","bed","office","stairs","dining","bath","master"]
        return interior.contains { l.contains($0) }
    }

    private static func within(_ t1: Date, _ t2: Date, seconds: TimeInterval) -> Bool { abs(t2.timeIntervalSince(t1)) <= seconds }

    // MARK: - Patterns

    private static func detectEnvironmental(_ nodes: [EventGraphActor.Node], _ ref: Date) -> PatternResult? {
        let last10 = ref.addingTimeInterval(-10)
        let recent = nodes.filter { $0.timestamp >= last10 }
        guard recent.count >= 3 else { return nil }
        let motion = recent.filter { $0.type.contains("motion") || $0.type.contains("seismic") || $0.type.contains("vibration") }
        guard motion.count >= 3 else { return nil }
        let zones = Set(motion.map { $0.location }).count
        if zones >= 3 {
            return .init(name: "environmental_event", threatDelta: -0.8, confidence: 0.9, reasoning: "Synchronized multi-zone motion within ~10s")
        }
        return nil
    }

    private static func detectActiveBreakIn(_ nodes: [EventGraphActor.Node]) -> PatternResult? {
        for (i, n) in nodes.enumerated() where n.type.contains("glass") {
            // Look forward for motion within 20s
            if nodes.dropFirst(i+1).contains(where: { $0.type.contains("motion") && within(n.timestamp, $0.timestamp, seconds: 20) }) {
                return .init(name: "active_break_in", threatDelta: 0.7, confidence: 0.95, reasoning: "Glass break followed by motion")
            }
        }
        return nil
    }

    private static func detectForcedEntry(_ nodes: [EventGraphActor.Node], _ ref: Date) -> PatternResult? {
        let last15 = ref.addingTimeInterval(-15)
        let doors = nodes.filter { ($0.type.contains("door") || $0.type.contains("window") || $0.type.contains("contact")) && $0.timestamp >= last15 }
        if doors.count >= 3 {
            return .init(name: "forced_entry", threatDelta: 0.8, confidence: 0.92, reasoning: "3+ door/window events in 15s")
        }
        return nil
    }

    private static func detectIntrusionSequence(_ nodes: [EventGraphActor.Node]) -> PatternResult? {
        guard nodes.count >= 3 else { return nil }
        for i in 0..<(nodes.count - 2) {
            let a = nodes[i], b = nodes[i+1], c = nodes[i+2]
            if a.type.contains("motion") && (b.type.contains("door") || b.type.contains("window") || b.type.contains("contact")) && c.type.contains("motion") {
                if within(a.timestamp, b.timestamp, seconds: 30) && within(b.timestamp, c.timestamp, seconds: 30) {
                    return .init(name: "intrusion_sequence", threatDelta: 0.5, confidence: 0.9, reasoning: "Motion→Door/Window→Motion within 30s")
                }
            }
        }
        return nil
    }

    private static func detectIntrusionRoam(_ nodes: [EventGraphActor.Node], _ ref: Date) -> PatternResult? {
        guard nodes.count >= 3 else { return nil }
        for (idx, e) in nodes.enumerated() where (e.type.contains("door") || e.type.contains("window") || e.type.contains("contact")) {
            // approach in 60s
            let priorStart = e.timestamp.addingTimeInterval(-TemporalPhysics.rapidTransitionWindow)
            let hadApproach = nodes.prefix(idx).contains { $0.type.contains("motion") && $0.timestamp >= priorStart }
            guard hadApproach else { continue }
            // interior roaming within stealth window
            let postEnd = e.timestamp.addingTimeInterval(TemporalPhysics.stealthMovementWindow)
            let post = nodes.suffix(from: idx+1).filter { $0.timestamp <= postEnd && $0.type.contains("motion") && isInterior($0.location) }
            let zones = Set(post.map { $0.location }).count
            if zones >= 2 {
                let conf = min(0.95, 0.7 + Double(min(3, zones)) * 0.1)
                let delta = min(0.7, 0.5 + Double(min(3, zones)) * 0.05)
                return .init(name: "intrusion_roam", threatDelta: delta, confidence: conf, reasoning: "Approach→Entry→Interior roaming across \(zones) zones")
            }
        }
        return nil
    }

    private static func detectProwler(_ nodes: [EventGraphActor.Node], _ ref: Date) -> PatternResult? {
        let motions = nodes.filter { $0.type.contains("motion") }
        guard motions.count >= 2 else { return nil }
        let zones = Set(motions.map { $0.location }).count
        if zones >= 3 {
            return .init(name: "prowler_activity", threatDelta: 0.5, confidence: 0.85, reasoning: "Motion across \(zones) zones")
        }
        return nil
    }

    private static func detectDelivery(_ nodes: [EventGraphActor.Node]) -> PatternResult? {
        for (i, n) in nodes.enumerated() where n.type.contains("doorbell") || n.type.contains("chime") {
            // brief motion within 30s
            if nodes.dropFirst(i+1).contains(where: { $0.type.contains("motion") && within(n.timestamp, $0.timestamp, seconds: 30) }) {
                return .init(name: "package_delivery", threatDelta: -0.4, confidence: 0.85, reasoning: "Doorbell + brief motion")
            }
        }
        return nil
    }

    private static func detectSuspiciousLoitering(_ nodes: [EventGraphActor.Node], _ ref: Date) -> PatternResult? {
        // Look for delivery first then lingering > 30s with peering/testing
        guard let delIdx = nodes.firstIndex(where: { $0.type.contains("doorbell") || $0.type.contains("chime") }) else { return nil }
        let base = nodes[delIdx]
        let post = nodes.suffix(from: delIdx+1).filter { $0.type.contains("motion") && $0.timestamp.timeIntervalSince(base.timestamp) < 180 }
        for e in post {
            let dur = (e.metadata["duration"] as? Double) ?? 0
            let hasPeering = e.metadata["peering"] != nil
            let hasTesting = e.metadata["testing_handle"] != nil || e.metadata["testing"] != nil
            if dur >= 30 || hasPeering || hasTesting {
                return .init(name: "suspicious_loitering", threatDelta: 0.4, confidence: 0.75, reasoning: "Delivery evolved to loitering")
            }
        }
        return nil
    }

    private static func detectPetFalsePositive(_ nodes: [EventGraphActor.Node], _ ref: Date) -> PatternResult? {
        let last30 = ref.addingTimeInterval(-30)
        let recent = nodes.filter { $0.timestamp >= last30 }
        let lowConfMotion = recent.filter { $0.type.contains("motion") && $0.confidence < 0.4 }
        if lowConfMotion.count >= 3 {
            return .init(name: "pet_false_positive", threatDelta: -0.6, confidence: 0.85, reasoning: "Low-conf bursts in daytime imply pet/wind")
        }
        return nil
    }

    private static func detectOscillatingLoop(_ nodes: [EventGraphActor.Node], _ ref: Date) -> PatternResult? {
        let last60 = ref.addingTimeInterval(-60)
        let recent = nodes.filter { $0.timestamp >= last60 }
        let motions = recent.filter { $0.type.contains("motion") }
        guard motions.count >= 3 else { return nil }
        let confs = motions.map { $0.confidence }
        if confs.count >= 3 {
            var swings = 0
            for i in 0..<(confs.count-1) { if abs(confs[i] - confs[i+1]) > 0.5 { swings += 1 } }
            if swings >= 1 {
                return .init(name: "oscillating_loop", threatDelta: -0.2, confidence: 0.70, reasoning: "High variance confidence swings")
            }
        }
        return nil
    }

    private static func detectSensorFailure(_ nodes: [EventGraphActor.Node], _ ref: Date) -> PatternResult? {
        let last60 = ref.addingTimeInterval(-60)
        let recent = nodes.filter { $0.timestamp >= last60 }
        guard recent.count >= 3 else { return nil }
        // high → low → high on same sensor type/location
        for i in 0..<(recent.count - 2) {
            let a = recent[i], b = recent[i+1], c = recent[i+2]
            if a.location == b.location && b.location == c.location && a.type == c.type {
                if a.confidence > 0.7 && b.confidence < 0.2 && c.confidence > 0.7 {
                    return .init(name: "sensor_failure", threatDelta: -0.3, confidence: 0.75, reasoning: "High-zero-high pattern on same device")
                }
            }
        }
        return nil
    }
}

//
// DirectTest.swift
// Tests SDK components directly without consent checks
//

import Foundation
import NovinIntelligence

@available(iOS 15.0, macOS 12.0, *)
@main
struct DirectTest {
    static func main() async {
        print("=" .repeating(count: 80))
        print("DIRECT COMPONENT TEST: Daytime Routine Motion")
        print("=" .repeating(count: 80))
        print()
        
        // Create a date for 3 PM (daytime)
        let calendar = Calendar.current
        let now = Date()
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.hour = 15  // 3 PM
        components.minute = 0
        let time3PM = calendar.date(from: components)!
        
        print("Testing Confidence Inference (Missing Confidence Handling)")
        print("=" .repeating(count: 80))
        print()
        
        // TEST 1: Motion without confidence (most common case)
        print("TEST 1: Motion WITHOUT Confidence (Brand doesn't provide)")
        print("  Time: 3 PM (daytime)")
        print("  Home Mode: home")
        print("  Event: motion in living_room (NO confidence provided)")
        print()
        
        let eventData: [String: Any] = [
            "type": "motion",
            // ❌ No confidence - AI should infer it
            "timestamp": time3PM.timeIntervalSince1970,
            "metadata": ["location": "living_room"]
        ]
        
        let metadata: [String: Any] = [
            "home_mode": "home",
            "timestamp": time3PM.timeIntervalSince1970
        ]
        
        let context1 = ContextExtractor.extract(
            from: [eventData],
            metadata: metadata,
            timestamp: time3PM.timeIntervalSince1970
        )
        
        print("CONTEXT EXTRACTION:")
        print("  ✅ Inferred Confidence: \(String(format: "%.2f", context1.confidence))")
        print("  Time of Day: \(context1.timeOfDay)")
        print("  Home Mode: \(context1.homeMode)")
        print("  Zone Type: \(context1.zoneType)")
        print()
        
        let intent1 = IntentEngine.recognize(context: context1)
        let assessment1 = ThreatAssessor.assess(intent: intent1, context: context1)
        
        print("RESULT:")
        print("  Intent: \(intent1)")
        print("  Threat Level: \(assessment1.threatLevel.rawValue.uppercased())")
        print("  Score: \(String(format: "%.3f", assessment1.score))")
        print()
        
        if context1.confidence < 0.60 {
            print("  ✅ PASS: Low confidence inferred (< 0.60) - triggers conservative handling")
        }
        if assessment1.threatLevel == .low || assessment1.threatLevel == .standard {
            print("  ✅ PASS: Threat level is LOW/STANDARD (expected for routine daytime activity)")
        }
        print()
        print("-" .repeating(count: 80))
        print()
        
        // TEST 2: Glass break without confidence (should infer high confidence)
        print("TEST 2: Glass Break WITHOUT Confidence (Critical event)")
        print("  Event: glass_break in front_window (NO confidence provided)")
        print()
        
        let glassBreakEvent: [String: Any] = [
            "type": "glass_break",
            // ❌ No confidence - AI should infer 0.85
            "timestamp": time3PM.timeIntervalSince1970,
            "metadata": ["location": "front_window"]
        ]
        
        let context2 = ContextExtractor.extract(
            from: [glassBreakEvent],
            metadata: ["home_mode": "away"],
            timestamp: time3PM.timeIntervalSince1970
        )
        
        print("CONTEXT EXTRACTION:")
        print("  ✅ Inferred Confidence: \(String(format: "%.2f", context2.confidence))")
        print("  Zone Type: \(context2.zoneType)")
        print()
        
        let intent2 = IntentEngine.recognize(context: context2)
        let assessment2 = ThreatAssessor.assess(intent: intent2, context: context2)
        
        print("RESULT:")
        print("  Intent: \(intent2)")
        print("  Threat Level: \(assessment2.threatLevel.rawValue.uppercased())")
        print("  Score: \(String(format: "%.3f", assessment2.score))")
        print()
        
        if context2.confidence >= 0.80 {
            print("  ✅ PASS: High confidence inferred (>= 0.80) for critical event")
        }
        if assessment2.threatLevel == .critical || assessment2.threatLevel == .elevated {
            print("  ✅ PASS: Appropriate threat level for glass break")
        }
        
        print()
        print("=" .repeating(count: 80))
        print()
        print("NOTE: This tests core logic components directly.")
        print("Full SDK test requires keychain access (macOS security restriction).")
        print("=" .repeating(count: 80))
    }
}

extension String {
    func repeating(count: Int) -> String {
        return String(repeating: self, count: count)
    }
}


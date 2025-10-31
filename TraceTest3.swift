//
// TraceTest3.swift
// Deep dive into why Test 3 is classified as ELEVATED
//

import Foundation
import NovinIntelligence

@available(iOS 15.0, macOS 12.0, *)
@main
struct TraceTest3 {
    static func main() async {
        print("🔍 DEEP DIVE: Why Test 3 (Routine Activity) is ELEVATED")
        print("=" .repeating(count: 80))
        print()
        
        _ = ConsentManager.shared.setConsent(token: "test-consent")
        
        // Recreate Test 3 exactly
        let calendar = Calendar.current
        let now = Date()
        let threePM = calendar.date(bySettingHour: 15, minute: 0, second: 0, of: now)!
        
        print("📋 TEST 3 INPUT DATA:")
        print("-" .repeating(count: 80))
        print("Timestamp: \(threePM)")
        print("Hour: \(calendar.component(.hour, from: threePM))")
        print("Home Mode: home")
        print("Events:")
        print("  - type: motion")
        print("  - confidence: 0.8")
        print("  - location: living_room")
        print()
        
        let routineJSON = """
        {
            "timestamp": \(threePM.timeIntervalSince1970),
            "home_mode": "home",
            "events": [{
                "type": "motion",
                "confidence": 0.8,
                "timestamp": \(threePM.timeIntervalSince1970),
                "location": "living_room"
            }]
        }
        """
        
        print("📋 CONTEXT EXTRACTION ANALYSIS:")
        print("-" .repeating(count: 80))
        
        // Simulate what ContextExtractor.extract() does
        let events: [[String: Any]] = [
            [
                "type": "motion",
                "confidence": 0.8,
                "metadata": ["location": "living_room"]
            ]
        ]
        
        let metadata: [String: Any] = [
            "home_mode": "home"
        ]
        
        let context = ContextExtractor.extract(
            from: events,
            metadata: metadata,
            timestamp: threePM.timeIntervalSince1970
        )
        
        print("Extracted Context:")
        print("  Person Type: \(context.personType)")
        print("  Zone Type: \(context.zoneType)")
        print("  Time of Day: \(context.timeOfDay)")
        print("  Home Mode: \(context.homeMode)")
        print("  Has Valid Entry: \(context.hasValidEntry)")
        print("  Is Known Face: \(context.isKnownFace)")
        print("  Activity Type: \(context.activityType)")
        print("  Zone Count: \(context.zoneCount)")
        print("  Has Forced Entry: \(context.hasForcedEntry)")
        print("  Is Environmental: \(context.isEnvironmental)")
        print("  Confidence: \(context.confidence)")
        print()
        
        print("📋 INTENT RECOGNITION ANALYSIS:")
        print("-" .repeating(count: 80))
        
        let intent = IntentEngine.recognize(context: context)
        print("Recognized Intent: \(intent.type)")
        print("Intent Confidence: \(String(format: "%.2f", intent.confidence))")
        print()
        
        // Trace through IntentEngine logic
        print("IntentEngine Decision Path:")
        if context.hasForcedEntry {
            print("  → FORCED ENTRY detected → .breakIn")
        } else if context.personType == .known && context.hasValidEntry {
            print("  → KNOWN PERSON with VALID ENTRY → .resident")
        } else if context.personType == .known {
            print("  → KNOWN PERSON → .social")
        } else if context.personType == .unknown && 
                  context.zoneType == .interior && 
                  !context.hasValidEntry {
            print("  ⚠️ MATCHED: UNKNOWN + INTERIOR + NO VALID ENTRY → .breakIn")
            print("     This is the problematic rule!")
            let confidence = context.timeOfDay == .night ? 0.95 : 0.85
            print("     Confidence: \(confidence) (daytime = 0.85)")
        } else if context.zoneType == .publicSpace {
            print("  → PUBLIC SPACE → .passingBy")
        } else {
            print("  → DEFAULT FALLBACK → .suspicious")
        }
        print()
        
        print("📋 THREAT ASSESSMENT ANALYSIS:")
        print("-" .repeating(count: 80))
        
        let assessment = ThreatAssessor.assess(intent: intent, context: context)
        print("Threat Score: \(String(format: "%.3f", assessment.score))")
        print("Threat Level: \(assessment.threatLevel)")
        print("Reasoning: \(assessment.reasoning)")
        print()
        
        // Now run actual assessment to see final result
        print("📋 FINAL ASSESSMENT RESULT:")
        print("-" .repeating(count: 80))
        
        do {
            let finalAssessment = try await NovinIntelligence.shared.assess(requestJson: routineJSON)
            
            print("Final Threat Level: \(finalAssessment.threatLevel)")
            print("Final Score: \(String(format: "%.3f", finalAssessment.finalScore))")
            print("Confidence: \(String(format: "%.2f", finalAssessment.confidence))")
            print()
            
            if let summary = finalAssessment.summary {
                print("Summary (first 200 chars):")
                print(summary.prefix(200))
            }
        } catch {
            print("Error: \(error)")
        }
        
        print()
        print("=" .repeating(count: 80))
        print("🎯 ROOT CAUSE ANALYSIS")
        print("=" .repeating(count: 80))
        print()
        print("PROBLEM IDENTIFIED:")
        print()
        print("The IntentEngine has an aggressive rule at lines 116-123:")
        print("  'UNKNOWN PERSON + INTERIOR + NO VALID ENTRY = BREAK-IN ATTEMPT'")
        print()
        print("This rule triggers even when:")
        print("  ✓ Home mode = 'home' (residents should be present)")
        print("  ✓ Time = daytime (3 PM)")
        print("  ✓ Just motion sensor trigger (no person detected)")
        print()
        print("WHY IT'S TOO AGGRESSIVE:")
        print("  1. Motion sensors alone don't mean 'person' - could be pet, environmental")
        print("  2. 'home' mode means residents are expected - interior motion is normal")
        print("  3. No actual 'person' event was detected - just motion")
        print("  4. Daytime interior activity during 'home' mode should be LOW, not break-in")
        print()
        print("RECOMMENDED FIX:")
        print("  Add a check: Only trigger break-in intent if:")
        print("    - home_mode == .away (not home)")
        print("    OR timeOfDay == .night (during night hours)")
        print("  For daytime + home mode, interior motion should be .resident or .suspicious")
    }
}

extension String {
    func repeating(count: Int) -> String {
        return String(repeating: self, count: count)
    }
}



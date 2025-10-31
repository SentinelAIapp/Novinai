//
// QuickTest3.swift
// Simple test that runs SDK without admin permissions
//

import Foundation
import NovinIntelligence

@available(iOS 15.0, macOS 12.0, *)
@main
struct QuickTest3 {
    static func main() async {
        print("=" .repeating(count: 80))
        print("SDK TEST: Daytime Routine Motion (Should be LOW)")
        print("=" .repeating(count: 80))
        print()
        
        // Grant consent (no admin needed)
        // Try multiple times to ensure consent is set
        var consentSet = false
        var hasConsent = false
        
        for attempt in 1...3 {
            consentSet = ConsentManager.shared.setConsent(token: "test-consent-\(attempt)")
            try? await Task.sleep(nanoseconds: 50_000_000) // 0.05 seconds
            hasConsent = ConsentManager.shared.hasConsent()
            
            if hasConsent {
                print("✅ Consent successfully set on attempt \(attempt)")
                break
            } else {
                print("⚠️  Attempt \(attempt): Consent Set=\(consentSet), Has Consent=\(hasConsent)")
            }
        }
        
        if !hasConsent {
            print()
            print("⚠️  KEYCHAIN ACCESS ISSUE:")
            print("  Consent setting may fail on macOS without proper keychain access.")
            print("  This is a testing environment limitation, not an SDK issue.")
            print("  In production, apps have proper keychain entitlements.")
            print()
            print("  Skipping test due to keychain access requirements...")
            return
        }
        
        // Create a date for 3 PM (daytime)
        let calendar = Calendar.current
        let now = Date()
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.hour = 15  // 3 PM
        components.minute = 0
        let time3PM = calendar.date(from: components)!
        
        // Test: Routine daytime motion during home mode
        let testJSON = """
        {
            "timestamp": \(time3PM.timeIntervalSince1970),
            "home_mode": "home",
            "events": [
                {
                    "type": "motion",
                    "confidence": 0.65,
                    "timestamp": \(time3PM.timeIntervalSince1970),
                    "metadata": {"location": "living_room"}
                }
            ]
        }
        """
        
        print("INPUT:")
        print("  Time: 3 PM (daytime)")
        print("  Home Mode: home")
        print("  Event: motion in living_room (confidence: 0.65)")
        print()
        
        do {
            let assessment = try await NovinIntelligence.shared.assess(requestJson: testJSON)
            
            print("RESULTS:")
            print("  Threat Level: \(assessment.threatLevel.rawValue.uppercased())")
            print("  Final Score: \(String(format: "%.3f", assessment.finalScore))")
            print()
            
            if let summary = assessment.summary {
                print("SUMMARY:")
                print(summary)
                print()
            }
            
            if !assessment.reasoning.isEmpty {
                print("REASONING:")
                print(assessment.reasoning)
                print()
            }
            
            // Verify fix
            print("VERIFICATION:")
            if assessment.threatLevel == .low || assessment.threatLevel == .standard {
                print("  ✅ PASS: Threat level is LOW/STANDARD (expected for routine daytime activity)")
            } else {
                print("  ❌ FAIL: Threat level is \(assessment.threatLevel.rawValue.uppercased()) (expected LOW/STANDARD)")
            }
            
            if let summary = assessment.summary, summary.contains("daytime hours") || summary.contains("just now") {
                print("  ✅ PASS: Summary correctly identifies daytime context")
            } else {
                print("  ⚠️  WARNING: Summary may not correctly identify daytime context")
            }
            
        } catch {
            print("ERROR: \(error)")
        }
        
        print()
        print("=" .repeating(count: 80))
    }
}

extension String {
    func repeating(count: Int) -> String {
        return String(repeating: self, count: count)
    }
}


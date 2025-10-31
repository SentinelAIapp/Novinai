//
// TestSummaryOutput.swift
// Test script to show actual SDK summary and reasoning outputs
//

import Foundation
import NovinIntelligence

@available(iOS 15.0, macOS 12.0, *)
@main
struct TestSummaryOutput {
    static func main() async {
        print("🧪 Testing Improved Summary & Reasoning Outputs")
        print("=" .repeating(count: 80))
        print()
        
        // Grant consent
        _ = ConsentManager.shared.setConsent(token: "test-consent")
        
        // Test 1: Critical Threat - Glass Break
        print("📋 TEST 1: Critical Threat - Glass Break Detection")
        print("-" .repeating(count: 80))
        print()
        
        let now = Date()
        let glassBreakJSON = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "away",
            "events": [
                {
                    "type": "glass_break",
                    "confidence": 0.95,
                    "timestamp": \(now.timeIntervalSince1970),
                    "location": "living_room"
                },
                {
                    "type": "motion",
                    "confidence": 0.9,
                    "timestamp": \(now.addingTimeInterval(5).timeIntervalSince1970),
                    "location": "living_room"
                }
            ]
        }
        """
        
        do {
            let assessment = try await NovinIntelligence.shared.assess(requestJson: glassBreakJSON)
            
            print("THREAT LEVEL: \(assessment.threatLevel.rawValue.uppercased())")
            print("CONFIDENCE: \(String(format: "%.2f", assessment.confidence))")
            print("SCORE: \(String(format: "%.3f", assessment.finalScore))")
            print()
            
            print("📄 SUMMARY OUTPUT:")
            print("─" .repeating(count: 80))
            if let summary = assessment.summary {
                print(summary)
            } else {
                print("(No summary provided)")
            }
            print()
            
            print("📝 DETAILED REASONING OUTPUT:")
            print("─" .repeating(count: 80))
            if let reasoning = assessment.detailedReasoning {
                print(reasoning)
            } else {
                print("(No detailed reasoning provided)")
            }
            print()
            
        } catch {
            print("❌ Error: \(error)")
        }
        
        print()
        print()
        
        // Test 2: Elevated Threat - Suspicious Nighttime Activity
        print("📋 TEST 2: Elevated Threat - Suspicious Nighttime Activity")
        print("-" .repeating(count: 80))
        print()
        
        let calendar = Calendar.current
        let threeAM = calendar.date(bySettingHour: 3, minute: 0, second: 0, of: now)!
        let suspiciousJSON = """
        {
            "timestamp": \(threeAM.timeIntervalSince1970),
            "home_mode": "away",
            "events": [
                {
                    "type": "motion",
                    "confidence": 0.85,
                    "timestamp": \(threeAM.timeIntervalSince1970),
                    "location": "front_door"
                },
                {
                    "type": "motion",
                    "confidence": 0.82,
                    "timestamp": \(threeAM.addingTimeInterval(30).timeIntervalSince1970),
                    "location": "backyard"
                }
            ]
        }
        """
        
        do {
            let assessment = try await NovinIntelligence.shared.assess(requestJson: suspiciousJSON)
            
            print("THREAT LEVEL: \(assessment.threatLevel.rawValue.uppercased())")
            print("CONFIDENCE: \(String(format: "%.2f", assessment.confidence))")
            print("SCORE: \(String(format: "%.3f", assessment.finalScore))")
            print()
            
            print("📄 SUMMARY OUTPUT:")
            print("─" .repeating(count: 80))
            if let summary = assessment.summary {
                print(summary)
            } else {
                print("(No summary provided)")
            }
            print()
            
            print("📝 DETAILED REASONING OUTPUT:")
            print("─" .repeating(count: 80))
            if let reasoning = assessment.detailedReasoning {
                print(reasoning)
            } else {
                print("(No detailed reasoning provided)")
            }
            print()
            
        } catch {
            print("❌ Error: \(error)")
        }
        
        print()
        print()
        
        // Test 3: Low Threat - Routine Activity
        print("📋 TEST 3: Low Threat - Routine Daytime Activity")
        print("-" .repeating(count: 80))
        print()
        
        let threePM = calendar.date(bySettingHour: 15, minute: 0, second: 0, of: now)!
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
        
        do {
            let assessment = try await NovinIntelligence.shared.assess(requestJson: routineJSON)
            
            print("THREAT LEVEL: \(assessment.threatLevel.rawValue.uppercased())")
            print("CONFIDENCE: \(String(format: "%.2f", assessment.confidence))")
            print("SCORE: \(String(format: "%.3f", assessment.finalScore))")
            print()
            
            print("📄 SUMMARY OUTPUT:")
            print("─" .repeating(count: 80))
            if let summary = assessment.summary {
                print(summary)
            } else {
                print("(No summary provided)")
            }
            print()
            
            print("📝 DETAILED REASONING OUTPUT:")
            print("─" .repeating(count: 80))
            if let reasoning = assessment.detailedReasoning {
                print(reasoning)
            } else {
                print("(No detailed reasoning provided)")
            }
            
        } catch {
            print("❌ Error: \(error)")
        }
        
        print()
        print("=" .repeating(count: 80))
        print("✅ Test Complete - All outputs shown above")
    }
}

extension String {
    func repeating(count: Int) -> String {
        return String(repeating: self, count: count)
    }
}



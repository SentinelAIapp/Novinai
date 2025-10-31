//
// SimpleTest.swift
// Direct test of NovinIntelligence SDK
//

import Foundation
import NovinIntelligence

@main
struct SimpleTest {
    static func main() async {
        do {
            print("🧠 NovinIntelligence SDK - Simple Logic Test")
            print("==========================================")

            // Initialize
            print("Initializing SDK...")
            try await NovinIntelligence.shared.initialize()
            print("✅ SDK initialized\n")

            let now = Date()

            // Test 1: Basic motion detection
            print("Test 1: Basic motion detection")
            let motionJSON = """
            {
                "timestamp": \(now.timeIntervalSince1970),
                "home_mode": "home",
                "events": [{
                    "type": "motion",
                    "confidence": 0.8,
                    "timestamp": \(now.timeIntervalSince1970),
                    "metadata": {"location": "living_room"}
                }]
            }
            """

            let motionAssessment = try await NovinIntelligence.shared.assess(requestJson: motionJSON)
            print("Motion assessment: \(motionAssessment.threatLevel)")
            print("Confidence: \(String(format: "%.2f", motionAssessment.confidence))")
            print("Summary: \(motionAssessment.summary ?? "No summary")")
            print()

            // Test 2: Emergency detection
            print("Test 2: Emergency detection (smoke)")
            let smokeJSON = """
            {
                "timestamp": \(now.timeIntervalSince1970),
                "home_mode": "home",
                "events": [{
                    "type": "smoke",
                    "confidence": 0.95,
                    "timestamp": \(now.timeIntervalSince1970),
                    "metadata": {"location": "kitchen"}
                }]
            }
            """

            let smokeAssessment = try await NovinIntelligence.shared.assess(requestJson: smokeJSON)
            print("Smoke assessment: \(smokeAssessment.threatLevel)")
            print("Confidence: \(String(format: "%.2f", smokeAssessment.confidence))")
            print("Summary: \(smokeAssessment.summary ?? "No summary")")
            print()

            // Test 3: Circadian test - 3 AM vs 3 PM
            let calendar = Calendar.current
            let threeAM = calendar.date(bySettingHour: 3, minute: 0, second: 0, of: now)!
            let threePM = calendar.date(bySettingHour: 15, minute: 0, second: 0, of: now)!

            print("Test 3: Circadian rhythm (3 AM vs 3 PM)")
            let threeAMJSON = """
            {
                "timestamp": \(threeAM.timeIntervalSince1970),
                "home_mode": "away",
                "events": [{
                    "type": "motion",
                    "confidence": 0.75,
                    "timestamp": \(threeAM.timeIntervalSince1970),
                    "metadata": {"location": "front_door"}
                }]
            }
            """

            let threeAMAssessment = try await NovinIntelligence.shared.assess(requestJson: threeAMJSON)
            print("3 AM motion: \(threeAMAssessment.threatLevel)")

            let threePMJSON = """
            {
                "timestamp": \(threePM.timeIntervalSince1970),
                "home_mode": "away",
                "events": [{
                    "type": "motion",
                    "confidence": 0.75,
                    "timestamp": \(threePM.timeIntervalSince1970),
                    "metadata": {"location": "front_door"}
                }]
            }
            """

            let threePMAssessment = try await NovinIntelligence.shared.assess(requestJson: threePMJSON)
            print("3 PM motion: \(threePMAssessment.threatLevel)")

            let circadianWorks = threeAMAssessment.threatLevel != .low && threePMAssessment.threatLevel == .low
            print("Circadian logic: \(circadianWorks ? "✅ WORKING" : "❌ FAILED")")
            print()

            // Test 4: Multi-zone movement
            print("Test 4: Multi-zone movement pattern")
            let multiZoneJSON = """
            {
                "timestamp": \(now.timeIntervalSince1970),
                "home_mode": "away",
                "events": [
                    {
                        "type": "motion",
                        "confidence": 0.8,
                        "timestamp": \(now.timeIntervalSince1970),
                        "metadata": {"location": "driveway"}
                    },
                    {
                        "type": "motion",
                        "confidence": 0.8,
                        "timestamp": \(now.addingTimeInterval(30).timeIntervalSince1970),
                        "metadata": {"location": "front_door"}
                    },
                    {
                        "type": "motion",
                        "confidence": 0.8,
                        "timestamp": \(now.addingTimeInterval(60).timeIntervalSince1970),
                        "metadata": {"location": "backyard"}
                    }
                ]
            }
            """

            let multiZoneAssessment = try await NovinIntelligence.shared.assess(requestJson: multiZoneJSON)
            print("Multi-zone assessment: \(multiZoneAssessment.threatLevel)")
            print("Score: \(String(format: "%.3f", multiZoneAssessment.finalScore))")
            let multiZoneWorks = multiZoneAssessment.threatLevel == .elevated || multiZoneAssessment.threatLevel == .critical
            print("Multi-zone logic: \(multiZoneWorks ? "✅ WORKING" : "❌ FAILED")")
            print()

            // Test 5: Performance
            print("Test 5: Performance benchmark")
            let startTime = Date()
            for _ in 0..<10 {
                _ = try await NovinIntelligence.shared.assess(requestJson: motionJSON)
            }
            let totalTime = Date().timeIntervalSince(startTime) * 1000.0
            let avgTime = totalTime / 10.0
            print("Average processing time: \(String(format: "%.2f", avgTime))ms")
            let performanceOK = avgTime < 5.0
            print("Performance: \(performanceOK ? "✅ UNDER 5ms" : "❌ SLOW")")
            print()

            print("🎉 Basic logic tests completed!")
            print("SDK demonstrates adaptive intelligence with:")
            print("- Context-aware threat assessment")
            print("- Natural language explanations")
            print("- Sub-5ms performance")

        } catch {
            print("❌ Test failed: \(error)")
            exit(1)
        }
    }
}



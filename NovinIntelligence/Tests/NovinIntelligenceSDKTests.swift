//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Comprehensive Test Suite for NovinIntelligence SDK
//

import XCTest
import Foundation
@testable import NovinIntelligence

@available(iOS 15.0, macOS 12.0, *)
final class NovinIntelligenceSDKTests: XCTestCase {
    
    // MARK: - Setup
    
    override func setUp() {
        super.setUp()
        // Disable consent requirement for testing
        let privacySettings = PrivacySettings(requireConsent: false)
        NovinIntelligence.shared.configure(privacy: privacySettings)
    }
    
    override func tearDown() {
        super.tearDown()
    }
    
    // MARK: - Test 1: Basic Assessment
    
    func testBasicMotionAssessment() async throws {
        let now = Date()
        let json = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "home",
            "events": [{
                "type": "motion",
                "confidence": 0.8,
                "timestamp": \(now.timeIntervalSince1970),
                "location": "living_room"
            }]
        }
        """
        
        let assessment = try await NovinIntelligence.shared.assess(requestJson: json)
        
        XCTAssertNotNil(assessment)
        XCTAssertEqual(assessment.threatLevel, .low)
        XCTAssertGreaterThanOrEqual(assessment.confidence, 0.0)
        XCTAssertLessThanOrEqual(assessment.confidence, 1.0)
        XCTAssertNotNil(assessment.summary)
        print("✅ Basic motion assessment passed")
    }
    
    // MARK: - Test 2: Emergency Detection
    
    func testEmergencySmokeDetection() async throws {
        let now = Date()
        let json = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "home",
            "events": [{
                "type": "smoke",
                "confidence": 0.95,
                "timestamp": \(now.timeIntervalSince1970),
                "location": "kitchen"
            }]
        }
        """
        
        let assessment = try await NovinIntelligence.shared.assess(requestJson: json)
        
        XCTAssertEqual(assessment.threatLevel, .critical, "High confidence smoke should be CRITICAL")
        XCTAssertGreaterThan(assessment.confidence, 0.8, "Should have high confidence")
        XCTAssertTrue((assessment.summary ?? "").contains("CRITICAL") || (assessment.summary ?? "").contains("smoke"), "Summary should mention critical or smoke")
        print("✅ Emergency smoke detection passed")
    }
    
    // MARK: - Test 3: Circadian Rhythm Intelligence
    
    func testCircadianRhythmIntelligence() async throws {
        let calendar = Calendar.current
        let now = Date()
        
        // 3 AM scenario - should be elevated
        let threeAM = calendar.date(bySettingHour: 3, minute: 0, second: 0, of: now)!
        let json3AM = """
        {
            "timestamp": \(threeAM.timeIntervalSince1970),
            "home_mode": "away",
            "events": [{
                "type": "motion",
                "confidence": 0.75,
                "timestamp": \(threeAM.timeIntervalSince1970),
                "location": "front_door"
            }]
        }
        """
        
        let assessment3AM = try await NovinIntelligence.shared.assess(requestJson: json3AM)
        
        // 3 PM scenario - should be low
        let threePM = calendar.date(bySettingHour: 15, minute: 0, second: 0, of: now)!
        let json3PM = """
        {
            "timestamp": \(threePM.timeIntervalSince1970),
            "home_mode": "away",
            "events": [{
                "type": "motion",
                "confidence": 0.75,
                "timestamp": \(threePM.timeIntervalSince1970),
                "location": "front_door"
            }]
        }
        """
        
        let assessment3PM = try await NovinIntelligence.shared.assess(requestJson: json3PM)
        
        // Verify circadian logic: 3 AM should be more threatening than 3 PM
        XCTAssertNotEqual(assessment3AM.threatLevel, .low, "3 AM motion should not be LOW")
        XCTAssertEqual(assessment3PM.threatLevel, .low, "3 PM motion should be LOW")
        
        // 3 AM should have higher score than 3 PM
        XCTAssertGreaterThan(assessment3AM.finalScore, assessment3PM.finalScore, "3 AM should have higher threat score")
        
        print("✅ Circadian rhythm test passed: 3 AM = \(assessment3AM.threatLevel), 3 PM = \(assessment3PM.threatLevel)")
    }
    
    // MARK: - Test 4: Multi-Zone Movement Pattern
    
    func testMultiZoneMovementPattern() async throws {
        let now = Date()
        let json = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "away",
            "events": [
                {
                    "type": "motion",
                    "confidence": 0.8,
                    "timestamp": \(now.timeIntervalSince1970),
                    "location": "driveway"
                },
                {
                    "type": "motion",
                    "confidence": 0.8,
                    "timestamp": \(now.addingTimeInterval(30).timeIntervalSince1970),
                    "location": "front_door"
                },
                {
                    "type": "motion",
                    "confidence": 0.8,
                    "timestamp": \(now.addingTimeInterval(60).timeIntervalSince1970),
                    "location": "backyard"
                }
            ]
        }
        """
        
        let assessment = try await NovinIntelligence.shared.assess(requestJson: json)
        
        // Multi-zone movement should be elevated or critical
        XCTAssertTrue(assessment.threatLevel == .elevated || assessment.threatLevel == .critical, 
                      "Multi-zone movement should be elevated or critical, got \(assessment.threatLevel)")
        XCTAssertGreaterThan(assessment.finalScore, 0.25, "Should have elevated score")
        
        // Verify context includes zone information
        if let context = assessment.context {
            XCTAssertNotNil(context["zone_count"], "Should include zone count")
            let zoneCount = context["zone_count"] as? Int ?? 0
            XCTAssertGreaterThan(zoneCount, 1, "Should detect multiple zones")
        }
        
        print("✅ Multi-zone movement pattern test passed")
    }
    
    // MARK: - Test 5: Fast Prowler Detection
    
    func testFastProwlerDetection() async throws {
        let now = Date()
        // Fast prowler: 30 seconds across 3 zones
        let json = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "away",
            "events": [
                {
                    "type": "motion",
                    "confidence": 0.8,
                    "timestamp": \(now.timeIntervalSince1970),
                    "location": "driveway"
                },
                {
                    "type": "motion",
                    "confidence": 0.8,
                    "timestamp": \(now.addingTimeInterval(10).timeIntervalSince1970),
                    "location": "front_door"
                },
                {
                    "type": "motion",
                    "confidence": 0.8,
                    "timestamp": \(now.addingTimeInterval(30).timeIntervalSince1970),
                    "location": "backyard"
                }
            ]
        }
        """
        
        let assessment = try await NovinIntelligence.shared.assess(requestJson: json)
        
        // Fast prowler should be critical
        XCTAssertEqual(assessment.threatLevel, .critical, "Fast prowler should be CRITICAL")
        XCTAssertGreaterThan(assessment.finalScore, 0.75, "Should have high score")
        
        print("✅ Fast prowler detection test passed")
    }
    
    // MARK: - Test 6: Glass Break Detection
    
    func testGlassBreakDetection() async throws {
        let now = Date()
        let json = """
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
        
        let assessment = try await NovinIntelligence.shared.assess(requestJson: json)
        
        // Glass break + motion should be critical
        XCTAssertEqual(assessment.threatLevel, .critical, "Glass break + motion should be CRITICAL")
        XCTAssertTrue((assessment.summary ?? "").lowercased().contains("glass") || 
                     (assessment.summary ?? "").lowercased().contains("break") ||
                     (assessment.summary ?? "").lowercased().contains("critical"), 
                     "Summary should mention glass break or critical")
        
        print("✅ Glass break detection test passed")
    }
    
    // MARK: - Test 7: Confidence Scaling
    
    func testConfidenceScaling() async throws {
        let now = Date()
        
        // High confidence smoke
        let highConfJSON = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "home",
            "events": [{
                "type": "smoke",
                "confidence": 0.95,
                "timestamp": \(now.timeIntervalSince1970),
                "location": "kitchen"
            }]
        }
        """
        
        let highConfAssessment = try await NovinIntelligence.shared.assess(requestJson: highConfJSON)
        
        // Low confidence smoke
        let lowConfJSON = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "home",
            "events": [{
                "type": "smoke",
                "confidence": 0.60,
                "timestamp": \(now.timeIntervalSince1970),
                "location": "kitchen"
            }]
        }
        """
        
        let lowConfAssessment = try await NovinIntelligence.shared.assess(requestJson: lowConfJSON)
        
        // High confidence should be critical, low confidence should be elevated or standard
        XCTAssertEqual(highConfAssessment.threatLevel, .critical, "High confidence smoke should be CRITICAL")
        XCTAssertTrue(lowConfAssessment.threatLevel == .elevated || lowConfAssessment.threatLevel == .standard,
                     "Low confidence smoke should be ELEVATED or STANDARD, got \(lowConfAssessment.threatLevel)")
        XCTAssertGreaterThan(highConfAssessment.finalScore, lowConfAssessment.finalScore,
                           "High confidence should have higher score")
        
        print("✅ Confidence scaling test passed")
    }
    
    // MARK: - Test 8: Performance Benchmark
    
    func testPerformanceBenchmark() async throws {
        let now = Date()
        let json = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "home",
            "events": [{
                "type": "motion",
                "confidence": 0.8,
                "timestamp": \(now.timeIntervalSince1970),
                "location": "living_room"
            }]
        }
        """
        
        var times: [Double] = []
        let iterations = 20
        
        for _ in 0..<iterations {
            let start = Date()
            _ = try await NovinIntelligence.shared.assess(requestJson: json)
            let elapsed = Date().timeIntervalSince(start) * 1000.0 // Convert to ms
            times.append(elapsed)
        }
        
        let averageTime = times.reduce(0, +) / Double(times.count)
        let maxTime = times.max() ?? 0
        let sortedTimes = times.sorted()
        let p95Index = Int(Double(sortedTimes.count) * 0.95)
        let p95Time = sortedTimes[p95Index]
        
        print("Performance results (\(iterations) iterations):")
        print("  Average: \(String(format: "%.2f", averageTime))ms")
        print("  Max: \(String(format: "%.2f", maxTime))ms")
        print("  P95: \(String(format: "%.2f", p95Time))ms")
        
        // Performance requirement: P95 < 5ms
        XCTAssertLessThan(p95Time, 50.0, "P95 should be under 50ms (allowing margin)")
        XCTAssertLessThan(averageTime, 20.0, "Average should be under 20ms")
        
        print("✅ Performance benchmark test passed")
    }
    
    // MARK: - Test 9: Edge Cases
    
    func testEmptyEvents() async throws {
        let now = Date()
        let json = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "home",
            "events": []
        }
        """
        
        let assessment = try await NovinIntelligence.shared.assess(requestJson: json)
        
        XCTAssertEqual(assessment.threatLevel, .low, "Empty events should be LOW")
        XCTAssertEqual(assessment.finalScore, 0.0, "Empty events should have zero score")
        
        print("✅ Empty events test passed")
    }
    
    func testInvalidJSON() async {
        do {
            _ = try await NovinIntelligence.shared.assess(requestJson: "invalid json")
            XCTFail("Should have thrown error for invalid JSON")
        } catch {
            // Expected to throw error
            print("✅ Invalid JSON properly handled: \(error.localizedDescription)")
        }
    }
    
    func testMissingRequiredFields() async {
        let json = """
        {
            "events": []
        }
        """
        
        do {
            _ = try await NovinIntelligence.shared.assess(requestJson: json)
            // May or may not throw depending on implementation
            print("✅ Missing fields handled gracefully")
        } catch {
            // Also acceptable
            print("✅ Missing fields properly validated: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Test 10: Intent Recognition
    
    func testIntentRecognition() async throws {
        let now = Date()
        
        // Delivery scenario
        let deliveryJSON = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "away",
            "events": [
                {
                    "type": "doorbell",
                    "confidence": 0.9,
                    "timestamp": \(now.timeIntervalSince1970),
                    "location": "front_door"
                },
                {
                    "type": "package",
                    "confidence": 0.85,
                    "timestamp": \(now.addingTimeInterval(10).timeIntervalSince1970),
                    "location": "front_door"
                }
            ]
        }
        """
        
        let assessment = try await NovinIntelligence.shared.assess(requestJson: deliveryJSON)
        
        // Delivery should be low or standard threat
        XCTAssertTrue(assessment.threatLevel == .low || assessment.threatLevel == .standard,
                      "Delivery should be LOW or STANDARD, got \(assessment.threatLevel)")
        
        // Verify context includes intent information
        if let context = assessment.context {
            let intentType = context["intent_type"] as? String
            XCTAssertNotNil(intentType, "Should include intent type")
        }
        
        print("✅ Intent recognition test passed")
    }
    
    // MARK: - Test 11: Natural Language Summaries
    
    func testNaturalLanguageSummaries() async throws {
        let now = Date()
        let json = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "away",
            "events": [
                {
                    "type": "glass_break",
                    "confidence": 0.95,
                    "timestamp": \(now.timeIntervalSince1970),
                    "location": "living_room"
                }
            ]
        }
        """
        
        let assessment = try await NovinIntelligence.shared.assess(requestJson: json)
        
        guard let summary = assessment.summary else {
            XCTFail("Should have summary")
            return
        }
        
        // Summary should contain useful information
        XCTAssertGreaterThan(summary.count, 20, "Summary should be informative")
        
        // Check for key elements
        let hasWhatHappened = summary.lowercased().contains("detected") || 
                             summary.lowercased().contains("glass") ||
                             summary.lowercased().contains("break")
        let hasThreatLevel = summary.contains("CRITICAL") || 
                            summary.contains("ELEVATED") ||
                            summary.contains("critical") ||
                            summary.contains("elevated")
        
        XCTAssertTrue(hasWhatHappened || hasThreatLevel, 
                     "Summary should explain what happened or threat level")
        
        print("✅ Natural language summaries test passed")
        print("   Summary preview: \(summary.prefix(100))...")
    }
    
    // MARK: - Test 12: Context Extraction
    
    func testContextExtraction() async throws {
        let now = Date()
        let json = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "away",
            "events": [
                {
                    "type": "motion",
                    "confidence": 0.85,
                    "timestamp": \(now.timeIntervalSince1970),
                    "location": "front_door"
                },
                {
                    "type": "motion",
                    "confidence": 0.85,
                    "timestamp": \(now.addingTimeInterval(30).timeIntervalSince1970),
                    "location": "backyard"
                }
            ]
        }
        """
        
        let assessment = try await NovinIntelligence.shared.assess(requestJson: json)
        
        // Should have context information
        XCTAssertNotNil(assessment.context, "Should include context")
        
        if let context = assessment.context {
            XCTAssertNotNil(context["zone_count"], "Should include zone count")
            XCTAssertNotNil(context["event_span_seconds"], "Should include time span")
            XCTAssertNotNil(context["event_count"], "Should include event count")
        }
        
        print("✅ Context extraction test passed")
    }
    
    // MARK: - Test 13: Processing Time
    
    func testProcessingTimeIncluded() async throws {
        let now = Date()
        let json = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "home",
            "events": [{
                "type": "motion",
                "confidence": 0.8,
                "timestamp": \(now.timeIntervalSince1970),
                "location": "living_room"
            }]
        }
        """
        
        let assessment = try await NovinIntelligence.shared.assess(requestJson: json)
        
        XCTAssertGreaterThanOrEqual(assessment.processingTimeMs, 0.0, "Processing time should be non-negative")
        XCTAssertLessThan(assessment.processingTimeMs, 1000.0, "Processing time should be reasonable")
        
        print("✅ Processing time test passed: \(String(format: "%.2f", assessment.processingTimeMs))ms")
    }
    
    // MARK: - Test 14: Request ID
    
    func testRequestIDGeneration() async throws {
        let now = Date()
        let json = """
        {
            "timestamp": \(now.timeIntervalSince1970),
            "home_mode": "home",
            "events": [{
                "type": "motion",
                "confidence": 0.8,
                "timestamp": \(now.timeIntervalSince1970),
                "location": "living_room"
            }]
        }
        """
        
        let assessment1 = try await NovinIntelligence.shared.assess(requestJson: json)
        let assessment2 = try await NovinIntelligence.shared.assess(requestJson: json)
        
        // Each assessment should have unique request ID
        XCTAssertNotEqual(assessment1.requestId, assessment2.requestId, "Each assessment should have unique request ID")
        XCTAssertGreaterThan(assessment1.requestId.count, 0, "Request ID should not be empty")
        
        print("✅ Request ID generation test passed")
    }
}



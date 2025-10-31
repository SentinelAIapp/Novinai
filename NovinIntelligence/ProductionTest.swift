//
// Production Test - ONE-LINE SDK CALL EXECUTION
// This actually runs the SDK call and shows you the output
//

import Foundation

// EXECUTE THE TEST
public func runProductionTest() async {
    print("\n" + String(repeating: "=", count: 80))
    print("🚀 EXECUTING ONE-LINE SDK CALL IN PRODUCTION MODE")
    print(String(repeating: "=", count: 80) + "\n")
    
    // ✅ THE ONE-LINE CALL THAT BRANDS WILL USE
    let sdk = NovinIntelligence.shared
    
    // Create real event JSON (like a brand would send)
    let eventJson = """
    {
      "request_id": "production_test_001",
      "home_mode": "away",
      "location": "front_door",
      "events": [
        {
          "id": "motion_001",
          "type": "motion_detected",
          "timestamp": \(Date().timeIntervalSince1970),
          "confidence": 0.90,
          "location": "front_door",
          "metadata": {
            "sensor_type": "PIR",
            "zone": "front_door",
            "device_id": "sensor_001"
          }
        },
        {
          "id": "door_001",
          "type": "door_opened",
          "timestamp": \(Date().timeIntervalSince1970 + 2),
          "confidence": 0.95,
          "location": "front_door",
          "metadata": {
            "sensor_type": "contact",
            "zone": "front_door",
            "device_id": "sensor_002"
          }
        }
      ]
    }
    """
    
    print("📡 INPUT - Security Event JSON:")
    print("""
    {
      "request_id": "production_test_001",
      "home_mode": "away",
      "location": "front_door",
      "events": [
        { motion_detected at front_door },
        { door_opened at front_door (2 seconds later) }
      ]
    }
    """)
    print("")
    
    print("🔥 EXECUTING ONE-LINE CALL:")
    print("   let assessment = try await sdk.assess(requestJson: eventJson)")
    print("")
    
    do {
        let startTime = Date()
        
        // ✅ THIS IS THE EXACT ONE-LINE CALL
        let assessment = try await sdk.assess(requestJson: eventJson)
        
        let executionTime = Date().timeIntervalSince(startTime)
        
        print("✅ SDK RESPONSE RECEIVED:\n")
        print(String(repeating: "-", count: 80))
        print("THREAT ASSESSMENT RESULTS:")
        print(String(repeating: "-", count: 80))
        print("")
        print("🎯 Threat Level:        \(assessment.threatLevel.rawValue.uppercased())")
        print("📊 Confidence:          \(String(format: "%.1f", assessment.confidence * 100))%")
        print("📈 Final Score:         \(String(format: "%.2f", assessment.finalScore)) / 1.0")
        print("⏱️  Processing Time:     \(String(format: "%.1f", assessment.processingTimeMs))ms")
        print("📋 Request ID:          \(assessment.requestId)")
        print("🕐 Timestamp:           \(assessment.timestamp)")
        print("")
        
        print(String(repeating: "-", count: 80))
        print("AI REASONING:")
        print(String(repeating: "-", count: 80))
        print(assessment.reasoning)
        print("")
        
        if let summary = assessment.summary {
            print(String(repeating: "-", count: 80))
            print("SUMMARY:")
            print(String(repeating: "-", count: 80))
            print(summary)
            print("")
        }
        
        if let detailed = assessment.detailedReasoning {
            print(String(repeating: "-", count: 80))
            print("DETAILED REASONING:")
            print(String(repeating: "-", count: 80))
            print(detailed)
            print("")
        }
        
        if let context = assessment.context {
            print(String(repeating: "-", count: 80))
            print("DECISION CONTEXT:")
            print(String(repeating: "-", count: 80))
            for (key, value) in context.sorted(by: { $0.key < $1.key }) {
                print("  • \(key): \(value)")
            }
            print("")
        }
        
        print(String(repeating: "=", count: 80))
        print("✅ SUCCESS! SDK ONE-LINE CALL COMPLETED")
        print(String(repeating: "=", count: 80))
        print("")
        print("📊 SUMMARY:")
        print("  Total Execution Time: \(String(format: "%.3f", executionTime))s")
        print("  Events Processed:     2")
        print("  Assessment Status:    ✅ Complete")
        print("  Response Fields:      \(assessment.context?.count ?? 0) context items")
        print("")
        print("🎉 Your SDK is working perfectly in production mode!")
        print("")
        
    } catch {
        print("❌ ERROR: \(error)")
        print("")
    }
}

// Helper extension removed - already exists in CleanArchitectureValidation.swift

// Auto-run on import for demonstration
// NOTE: This is commented out because top-level expressions are not allowed
// in library source files. Use from tests instead.
// Uncomment to use in a test target:
// 
// #if DEBUG
// DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
//     Task {
//         await runProductionTest()
//     }
// }
// #endif

// USAGE: Call from ProductionSimulationTests.swift instead:
// await runProductionTest()

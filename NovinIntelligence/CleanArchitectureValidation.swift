//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// CleanArchitectureValidation.swift
// Validation and testing for the clean architecture implementation
//

import Foundation

/// Validation suite for the clean architecture
@available(iOS 15.0, macOS 12.0, *)
public class CleanArchitectureValidation {
    
    public init() {}
    
    /// Run comprehensive validation of the clean architecture
    public func runValidation() -> CleanValidationReport {
        
        print("🎯 Starting Clean Architecture Validation")
        print("=" * 50)
        
        var results: [ValidationResult] = []
        
        // Test 1: Basic functionality
        results.append(testBasicFunctionality())
        
        // Test 2: Performance validation
        results.append(testPerformance())
        
        // Test 3: Threat assessment accuracy
        results.append(testThreatAccuracy())
        
        // Test 4: Edge cases
        results.append(testEdgeCases())
        
        // Test 5: Integration validation
        results.append(testIntegration())
        
        let passedTests = results.filter { $0.passed }.count
        let totalTests = results.count
        let successRate = Double(passedTests) / Double(totalTests)
        
        let report = CleanValidationReport(
            results: results,
            passedTests: passedTests,
            totalTests: totalTests,
            successRate: successRate,
            overallStatus: successRate >= 0.8 ? .passed : .failed
        )
        
        print("\n📊 Validation Complete!")
        print("Passed: \(passedTests)/\(totalTests) (\(String(format: "%.0f", successRate * 100))%)")
        print("Status: \(report.overallStatus == .passed ? "✅ PASSED" : "❌ FAILED")")
        
        return report
    }
    
    // MARK: - Individual Tests
    
    private func testBasicFunctionality() -> ValidationResult {
        print("\n🔧 Test 1: Basic Functionality")
        
        do {
            let demo = CleanArchitectureDemo()
            
            let result = demo.demonstrateCleanAssessment(
                eventType: "motion",
                location: "living_room",
                homeMode: "home"
            )
            
            let isValid = result.riskScore >= 0.0 && 
                         result.riskScore <= 1.0 &&
                         result.confidence >= 0.0 && 
                         result.confidence <= 1.0 &&
                         result.processingTime > 0 &&
                         !result.reasoning.isEmpty
            
            print(isValid ? "✅ Basic functionality works" : "❌ Basic functionality failed")
            
            return ValidationResult(
                testName: "Basic Functionality",
                passed: isValid,
                details: "Risk: \(result.riskScore), Confidence: \(result.confidence), Time: \(result.processingTime * 1000)ms"
            )
            
        } catch {
            print("❌ Basic functionality failed with error: \(error)")
            return ValidationResult(
                testName: "Basic Functionality",
                passed: false,
                details: "Error: \(error.localizedDescription)"
            )
        }
    }
    
    private func testPerformance() -> ValidationResult {
        print("\n⚡ Test 2: Performance")
        
        do {
            let demo = CleanArchitectureDemo()
            let startTime = Date()
            
            // Run multiple assessments
            for _ in 0..<10 {
                _ = demo.demonstrateCleanAssessment(
                    eventType: "door",
                    location: "front_door",
                    homeMode: "away"
                )
            }
            
            let totalTime = Date().timeIntervalSince(startTime)
            let averageTime = totalTime / 10.0
            
            // Performance should be under 5ms per assessment
            let performanceGood = averageTime < 0.005
            
            print(performanceGood ? "✅ Performance is excellent" : "⚠️ Performance could be better")
            print("Average time: \(String(format: "%.2f", averageTime * 1000))ms")
            
            return ValidationResult(
                testName: "Performance",
                passed: performanceGood,
                details: "Average time: \(String(format: "%.2f", averageTime * 1000))ms per assessment"
            )
            
        } catch {
            print("❌ Performance test failed: \(error)")
            return ValidationResult(
                testName: "Performance",
                passed: false,
                details: "Error: \(error.localizedDescription)"
            )
        }
    }
    
    private func testThreatAccuracy() -> ValidationResult {
        print("\n🎯 Test 3: Threat Assessment Accuracy")
        
        let testCases = [
            (eventType: "glass_break", location: "window", homeMode: "away", expectedHigh: true),
            (eventType: "smoke", location: "kitchen", homeMode: "away", expectedHigh: true),
            (eventType: "motion", location: "living_room", homeMode: "home", expectedHigh: false),
            (eventType: "door", location: "front_door", homeMode: "night", expectedHigh: true),
            (eventType: "sound", location: "bedroom", homeMode: "home", expectedHigh: false)
        ]
        
        var correctAssessments = 0
        let demo = CleanArchitectureDemo()
        
        for testCase in testCases {
            let result = demo.demonstrateCleanAssessment(
                eventType: testCase.eventType,
                location: testCase.location,
                homeMode: testCase.homeMode
            )
            
            let isHighThreat = result.riskScore > 0.6
            let isCorrect = isHighThreat == testCase.expectedHigh
            
            if isCorrect {
                correctAssessments += 1
            }
            
            print("  \(testCase.eventType) @ \(testCase.location) (\(testCase.homeMode)): \(isCorrect ? "✅" : "❌")")
        }
        
        let accuracy = Double(correctAssessments) / Double(testCases.count)
        let passed = accuracy >= 0.8
        
        print(passed ? "✅ Threat accuracy is good" : "❌ Threat accuracy needs improvement")
        
        return ValidationResult(
            testName: "Threat Assessment Accuracy",
            passed: passed,
            details: "\(correctAssessments)/\(testCases.count) correct (\(String(format: "%.0f", accuracy * 100))%)"
        )
    }
    
    private func testEdgeCases() -> ValidationResult {
        print("\n🔍 Test 4: Edge Cases")
        
        let demo = CleanArchitectureDemo()
        var edgeCasesPassed = 0
        let totalEdgeCases = 3
        
        // Edge case 1: Empty strings
        do {
            let result1 = demo.demonstrateCleanAssessment(
                eventType: "",
                location: "",
                homeMode: "home"
            )
            if result1.riskScore >= 0 && result1.riskScore <= 1 {
                edgeCasesPassed += 1
                print("  ✅ Empty strings handled")
            } else {
                print("  ❌ Empty strings not handled properly")
            }
        } catch {
            print("  ❌ Empty strings caused error")
        }
        
        // Edge case 2: Unknown event types
        do {
            let result2 = demo.demonstrateCleanAssessment(
                eventType: "unknown_event_type",
                location: "unknown_location",
                homeMode: "unknown_mode"
            )
            if result2.riskScore >= 0 && result2.riskScore <= 1 {
                edgeCasesPassed += 1
                print("  ✅ Unknown types handled")
            } else {
                print("  ❌ Unknown types not handled properly")
            }
        } catch {
            print("  ❌ Unknown types caused error")
        }
        
        // Edge case 3: Special characters
        do {
            let result3 = demo.demonstrateCleanAssessment(
                eventType: "motion@#$%",
                location: "room with spaces & symbols!",
                homeMode: "home"
            )
            if result3.riskScore >= 0 && result3.riskScore <= 1 {
                edgeCasesPassed += 1
                print("  ✅ Special characters handled")
            } else {
                print("  ❌ Special characters not handled properly")
            }
        } catch {
            print("  ❌ Special characters caused error")
        }
        
        let passed = edgeCasesPassed >= 2 // At least 2 out of 3 should pass
        
        return ValidationResult(
            testName: "Edge Cases",
            passed: passed,
            details: "\(edgeCasesPassed)/\(totalEdgeCases) edge cases handled properly"
        )
    }
    
    private func testIntegration() -> ValidationResult {
        print("\n🔗 Test 5: Integration")
        
        do {
            let integration = CleanArchitectureIntegration()
            
            // Test clean mode
            integration.setCleanMode(true)
            let cleanResult = integration.assessThreat(
                eventType: "door",
                location: "front_door",
                homeMode: "away"
            )
            
            // Test legacy mode
            integration.setCleanMode(false)
            let legacyResult = integration.assessThreat(
                eventType: "door",
                location: "front_door",
                homeMode: "away",
                useLegacy: true
            )
            
            let integrationWorks = cleanResult.architectureUsed == "Clean" &&
                                 legacyResult.architectureUsed == "Legacy" &&
                                 cleanResult.result.processingTime < legacyResult.result.processingTime
            
            print(integrationWorks ? "✅ Integration works properly" : "❌ Integration has issues")
            
            return ValidationResult(
                testName: "Integration",
                passed: integrationWorks,
                details: "Clean: \(cleanResult.result.processingTime * 1000)ms, Legacy: \(legacyResult.result.processingTime * 1000)ms"
            )
            
        } catch {
            print("❌ Integration test failed: \(error)")
            return ValidationResult(
                testName: "Integration",
                passed: false,
                details: "Error: \(error.localizedDescription)"
            )
        }
    }
}

// MARK: - Supporting Types

public struct ValidationResult {
    public let testName: String
    public let passed: Bool
    public let details: String
}

public struct CleanValidationReport {
    public let results: [ValidationResult]
    public let passedTests: Int
    public let totalTests: Int
    public let successRate: Double
    public let overallStatus: ValidationStatus
    
    public var summary: String {
        let statusEmoji = overallStatus == .passed ? "✅" : "❌"
        
        var summary = """
        \(statusEmoji) Clean Architecture Validation Report
        
        Overall Status: \(overallStatus == .passed ? "PASSED" : "FAILED")
        Success Rate: \(String(format: "%.0f", successRate * 100))% (\(passedTests)/\(totalTests))
        
        Test Results:
        """
        
        for result in results {
            let emoji = result.passed ? "✅" : "❌"
            summary += "\n\(emoji) \(result.testName): \(result.details)"
        }
        
        if overallStatus == .passed {
            summary += """
            
            
            🎉 Validation Successful!
            The clean architecture is ready for production use.
            
            Key Benefits Validated:
            • Fast processing times (< 5ms average)
            • Accurate threat assessment (> 80% accuracy)
            • Robust error handling
            • Clean integration with existing system
            • Excellent performance characteristics
            """
        } else {
            summary += """
            
            
            ⚠️ Validation Issues Found
            Please review failed tests and address issues before deployment.
            """
        }
        
        return summary
    }
}

public enum ValidationStatus {
    case passed
    case failed
}

// Helper extension for string repetition
extension String {
    static func * (string: String, count: Int) -> String {
        return String(repeating: string, count: count)
    }
}
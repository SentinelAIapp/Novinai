//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// ComponentRunners.swift
// Encapsulates the execution of each AI component with error handling
// for graceful degradation.

import Foundation
import os.log

@available(iOS 15.0, macOS 12.0, *)
extension NovinIntelligence {
    
    // MARK: - Safe Execution Wrappers
    
    /// Generic wrapper to run a throwing function and return a default value on failure.
    internal func safelyRun<T>(defaultValue: T, block: () throws -> T) -> T {
        do {
            return try block()
        } catch {
            HealthMonitor.shared.recordError()
            Logger(subsystem: "com.novinintelligence.sdk", category: "degradation").error("Component \(T.self) failed: \(error.localizedDescription). Degrading gracefully.")
            return defaultValue
        }
    }
    
    /// Wrapper for optional-returning functions.
    internal func safelyRun<T>(block: () throws -> T?) -> T? {
        do {
            return try block()
        } catch {
            HealthMonitor.shared.recordError()
            Logger(subsystem: "com.novinintelligence.sdk", category: "degradation").error("Component \(T.self)? failed: \(error.localizedDescription). Degrading gracefully.")
            return nil
        }
    }
    
    // MARK: - AI Component Runners
    
    internal func runHypothesisEngine(request: SanitizedRequest) -> EvidentialHypothesis.Result? {
        guard self.currentMode.isFeatureAvailable(.hypothesisGeneration) else { return nil }
        return safelyRun {
            try self.evidentialHypothesis.evaluate(request: request, recentEvents: self.eventChainAnalyzer.getRecentEvents())
        }
    }

    internal func runFeatureExtractor(request: SanitizedRequest) -> (named: [String: Double], vector: [Double]) {
        let defaultValue = (named: ["error": 1.0], vector: Array(repeating: 0.0, count: 10))
        return safelyRun(defaultValue: defaultValue) {
            let payload = NovinIntelligence.makeRequestDictionary(from: request)
            let named = self.featureExtractor.extractNamedFeatures(from: payload)
            let vector = self.featureExtractor.extract(from: payload).map { Double($0) } // Convert [Float] to [Double]
            // If extraction somehow returns empty, use default to prevent downstream crashes
            return (named.isEmpty ? defaultValue.named : named, vector.isEmpty ? defaultValue.vector : vector)
        }
    }

    internal func runReasoningEngine(features: [String: Double], request: SanitizedRequest) -> ReasoningSwift.Result {
        let defaultValue = ReasoningSwift.Result(assessment: "STANDARD", confidence: 0.5, chain: ["Reasoning engine failed"], factors: [], recommendations: [], riskScore: 0.5)
        return safelyRun(defaultValue: defaultValue) {
            #if DEBUG
            let payload = NovinIntelligence.makeRequestDictionary(from: request)
            Logger(subsystem: "com.novinintelligence", category: "reasoning").debug("Reasoning input keys: \(Array(payload.keys))")
            if let typeValue = payload["type"] ?? payload["event_type"] ?? payload["eventType"] {
                Logger(subsystem: "com.novinintelligence", category: "reasoning").debug("Reasoning event type raw value: \(String(describing: typeValue))")
            }
            #endif
            var engine = self.reasoningEngine
            let result = engine.reason(request: NovinIntelligence.makeRequestDictionary(from: request), features: features)
            // Note: ReasoningSwift is a struct, so we don't need to re-assign `self.reasoningEngine` here.
            return result
        }
    }

    internal func computePresenceTruth(request: SanitizedRequest) -> PresenceTruth.Result {
        return PresenceTruth.evaluate(request: NovinIntelligence.makeRequestDictionary(from: request))
    }

    internal func runFusionEngine(features: [String: Double], rules: ReasoningSwift.Result, request: SanitizedRequest, hypotheses: EvidentialHypothesis.Result?) -> IntelligentFusion.FusionResult {
        let defaultValue = IntelligentFusion.FusionResult(finalScore: 0.5, confidence: 0.5, explanation: [], bayesianContribution: 0.5, ruleContribution: 0.5, decision: nil)
        return safelyRun(defaultValue: defaultValue) {
            return self.fusionEngine.fuse(features: features, rules: rules, request: request, hypotheses: hypotheses)
        }
    }

    private static func isNight(timestamp: Date?) -> Bool {
        guard let timestamp else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let hour = calendar.component(.hour, from: timestamp)
        return hour >= 22 || hour < 6
    }

    private static func isWeekday(timestamp: Date?) -> Bool {
        guard let timestamp else { return true }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let weekday = calendar.component(.weekday, from: timestamp)
        return weekday != 1 && weekday != 7
    }
}

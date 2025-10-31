//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// SimpleNovinIntelligence.swift
// Clean, simple main interface for threat assessment
//

import Foundation

// Type aliases for compatibility

/// Protocol for external context providers
public protocol ExternalContextProvider {
    func provide(from metadata: [String: Any], events: [SimpleSecurityEvent]) -> [String: Any]
}

/// Protocol for SIEM exporters
public protocol SIEMExporter {
    func export(trail: AuditTrail)
}

/// Simple, clean main interface for NovinIntelligence
@available(iOS 15.0, macOS 12.0, *)
public final class SimpleNovinIntelligence: @unchecked Sendable {
    
    /// Shared singleton instance
    public static let shared = SimpleNovinIntelligence()
    
    // MARK: - Core Components
    private let threatEngine = ThreatAssessmentEngine()
    private let eventParser = EventParser()
    private let learningEngine = LearningEngine()
    private var externalProviders: [ExternalContextProvider] = []
    private var siemExporters: [SIEMExporter] = []
    
    // MARK: - State
    private var isInitialized = false
    private let processingQueue = DispatchQueue(label: "com.novinintelligence.simple", qos: .userInitiated)
    
    private init() {}

    /// Register external context provider
    public func registerExternalContextProvider(_ provider: ExternalContextProvider) {
        externalProviders.append(provider)
    }

    /// Register SIEM exporter
    public func registerSIEMExporter(_ exporter: SIEMExporter) {
        siemExporters.append(exporter)
    }
    
    // MARK: - Public API
    
    /// Initialize the intelligence engine
    public func initialize() async throws {
        guard !isInitialized else { return }
        
        // Simple initialization - no complex setup needed
        await learningEngine.loadUserPatterns()
        isInitialized = true
    }

    public func assessStructured(requestJson: String) async throws -> [String: Any] {
        guard isInitialized else {
            throw NovinIntelligenceError.initializationFailed("SimpleNovinIntelligence not initialized")
        }
        return try await withCheckedThrowingContinuation { continuation in
            processingQueue.async {
                do {
                    let request = try self.eventParser.parseRequest(json: requestJson)
                    let context = self.createContext(from: request)
                    let t0 = CFAbsoluteTimeGetCurrent()
                    let assessment = self.threatEngine.assess(events: request.events, context: context)
                    let processingTimeMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
                    self.learningEngine.recordAssessment(assessment, for: request.events)
                    self.recordAuditTrail(request: request, context: context, assessment: assessment, processingTimeMs: processingTimeMs)
                    var payload: [String: Any] = [:]
                    payload["threat_level"] = assessment.threatLevel.rawValue
                    payload["confidence"] = assessment.confidence
                    payload["reasoning"] = assessment.reasoning
                    payload["alert_tier"] = assessment.alertTier.rawValue
                    payload["supporting_events"] = assessment.supportingEvents
                    payload["confidence_breakdown"] = assessment.confidenceBreakdown
                    payload["labels"] = assessment.labels
                    payload["fired_rules"] = assessment.firedRules
                    payload["timestamp"] = assessment.timestamp.timeIntervalSince1970
                    payload["event_id"] = assessment.eventId
                    continuation.resume(returning: payload)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
    
    /// Main assessment method - simple JSON input/output
    public func assess(requestJson: String) async throws -> LegacySecurityAssessment {
        guard isInitialized else {
            throw NovinIntelligenceError.initializationFailed("SimpleNovinIntelligence not initialized")
        }
        
        return try await withCheckedThrowingContinuation { continuation in
            processingQueue.async {
                do {
                    // Parse the request
                    let request = try self.eventParser.parseRequest(json: requestJson)
                    
                    // Create context
                    let context = self.createContext(from: request)
                    
                    // Assess threat
                    let t0 = CFAbsoluteTimeGetCurrent()
                    let assessment = self.threatEngine.assess(events: request.events, context: context)
                    let processingTimeMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
                    
                    // Learn from this assessment
                    self.learningEngine.recordAssessment(assessment, for: request.events)
                    
                    self.recordAuditTrail(request: request, context: context, assessment: assessment, processingTimeMs: processingTimeMs)
                    
                    // Convert to legacy format for compatibility
                    let legacyAssessment = self.convertToLegacyFormat(assessment)
                    
                    continuation.resume(returning: legacyAssessment)
                    
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
    
    /// Provide user feedback for learning
    public func provideFeedback(
        eventId: String,
        wasCorrect: Bool,
        actualThreatLevel: ThreatLevel? = nil
    ) {
        learningEngine.recordFeedback(
            eventId: eventId,
            wasCorrect: wasCorrect,
            actualThreatLevel: actualThreatLevel
        )
    }
    
    /// Get system status
    public func getSystemStatus() -> SystemStatus {
        return SystemStatus(
            isInitialized: isInitialized,
            version: "3.0.0-simplified",
            assessmentsProcessed: learningEngine.getAssessmentCount(),
            accuracy: learningEngine.getAccuracy()
        )
    }
    
    // MARK: - Private Methods
    
    private func createContext(from request: ParsedRequest) -> AssessmentContext {
        let now = Date()
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: now)
        
        var learnedDampening = learningEngine.computeZoneDampening(events: request.events)
        let providedDampening = extractZoneDampening(from: request.metadata)
        for (k, v) in providedDampening { learnedDampening[k] = v }
        return AssessmentContext(
            homeMode: AssessmentContext.HomeMode(rawValue: request.homeMode) ?? .away,
            timeOfDay: AssessmentContext.TimeOfDay(hour: hour),
            dayOfWeek: AssessmentContext.DayOfWeek(date: now),
            recentEvents: request.events,
            sensorHealth: computeSensorHealth(from: request.events),
            externalContext: extractExternalContext(from: request.metadata, events: request.events),
            zoneDampening: learnedDampening,
            quietHours: extractQuietHours(from: request.metadata),
            thresholds: computeAdaptiveThresholds(from: request.metadata)
        )
    }
    
    private func convertToLegacyFormat(_ assessment: ThreatAssessment) -> LegacySecurityAssessment {
        var metadata: [String: Any] = [:]
        metadata["alert_tier"] = assessment.alertTier.rawValue
        metadata["supporting_events"] = assessment.supportingEvents
        metadata["confidence_breakdown"] = assessment.confidenceBreakdown
        metadata["labels"] = assessment.labels
        metadata["fired_rules"] = assessment.firedRules
        metadata["sequence_score"] = assessment.confidenceBreakdown["sequence"] ?? 0
        metadata["fusion_score"] = assessment.confidenceBreakdown["fusion"] ?? 0
        metadata["threat_taxonomy"] = computeThreatTaxonomy(labels: assessment.labels)
        return LegacySecurityAssessment(
            threatLevel: convertThreatLevel(assessment.threatLevel),
            confidence: assessment.confidence,
            summary: assessment.reasoning,
            reasoning: assessment.reasoning,
            timestamp: assessment.timestamp,
            eventId: assessment.eventId,
            metadata: metadata
        )
    }
    
    private func convertThreatLevel(_ level: ThreatLevel) -> LegacySecurityAssessment.ThreatLevel {
        switch level {
        case .low: return .low
        case .standard: return .standard
        case .elevated: return .elevated
        case .critical: return .critical
        }
    }

    private func computeSensorHealth(from events: [SimpleSecurityEvent]) -> [String: Double] {
        let now = Date()
        var lastSeen: [String: Date] = [:]
        var explicitReliability: [String: Double] = [:]
        for e in events {
            let t = e.type.lowercased()
            if lastSeen[t] == nil || (lastSeen[t] ?? .distantPast) < e.timestamp { lastSeen[t] = e.timestamp }
            if let r = e.metadata["sensor_reliability"] as? Double { explicitReliability[t] = r }
        }
        let types: Set<String> = Set(["person","motion","door","window","sound","camera"]).union(lastSeen.keys)
        var health: [String: Double] = [:]
        for t in types {
            let base = explicitReliability[t] ?? 1.0
            let seconds = (now.timeIntervalSince(lastSeen[t] ?? now))
            let decay = exp(-max(0.0, seconds) / 600.0)
            health[t] = max(0.0, min(1.0, base * decay))
        }
        if health["camera"] == nil, let p = health["person"] { health["camera"] = p }
        return health
    }

    private func extractExternalContext(from meta: [String: Any], events: [SimpleSecurityEvent]) -> [String: Any] {
        var ctx: [String: Any] = [:]
        if let crime = (meta["crime_context"] as? [String: Any])?["crime_rate_24h"] as? Double { ctx["crime_rate_24h"] = crime }
        if let idx = (meta["crime_context"] as? [String: Any])?["crime_index"] as? Double { ctx["crime_index"] = idx }
        if let weather = (meta["weather_alert"] as? [String: Any])?["level"] as? Double { ctx["weather_alert_level"] = weather }
        for provider in externalProviders {
            let extra = provider.provide(from: meta, events: events)
            for (k, v) in extra { ctx[k] = v }
        }
        return ctx
    }
    
    private func extractZoneDampening(from meta: [String: Any]) -> [String: Double] {
        guard let zones = meta["zone_dampening"] as? [String: Any] else { return [:] }
        var out: [String: Double] = [:]
        for (k, v) in zones { if let d = v as? Double { out[k.lowercased()] = max(0.0, min(1.0, d)) } }
        return out
    }
    
    private func extractQuietHours(from meta: [String: Any]) -> (start: Int, end: Int)? {
        guard let q = meta["quiet_hours"] as? [String: Any] else { return nil }
        if let s = q["start"] as? Int, let e = q["end"] as? Int { return (max(0, min(23, s)), max(0, min(23, e))) }
        return nil
    }
    
    private func recordAuditTrail(request: ParsedRequest, context: AssessmentContext, assessment: ThreatAssessment, processingTimeMs: Double) {
        let inputHash = AuditTrail.hashInput(request.metadata)
        let eventType = request.events.first?.type
        let eventLocation = request.events.first?.location
        let base = assessment.confidenceBreakdown["base"] ?? 0
        let pattern = assessment.confidenceBreakdown["pattern"] ?? 0
        let contextDelta = assessment.confidenceBreakdown["context"] ?? 0
        let fusion = AuditTrail.FusionBreakdown(
            bayesianScore: base,
            ruleBasedScore: pattern,
            mentalModelAdjustment: 0.0,
            temporalDampening: (context.timeOfDay == .morning || context.timeOfDay == .afternoon) ? -0.2 : (context.timeOfDay == .night ? 0.2 : 0.0),
            chainPatternAdjustment: 0.0,
            finalScore: min(1.0, base + pattern + contextDelta)
        )
        let trail = AuditTrail(
            requestId: UUID(),
            timestamp: Date(),
            inputHash: inputHash,
            configVersion: "3.0.0-simplified",
            sdkMode: "simple",
            eventType: eventType,
            eventLocation: eventLocation,
            intermediateScores: assessment.confidenceBreakdown,
            rulesTriggered: assessment.firedRules,
            chainPattern: assessment.labels.contains("persistent_presence") ? "repeated" : nil,
            motionAnalysis: "sequence=\(assessment.confidenceBreakdown["sequence"] ?? 0), fusion=\(assessment.confidenceBreakdown["fusion"] ?? 0)",
            zoneRiskScore: nil,
            finalThreatLevel: String(describing: assessment.threatLevel),
            finalScore: fusion.finalScore,
            confidence: assessment.confidence,
            processingTimeMs: processingTimeMs,
            fusionBreakdown: fusion,
            temporalFactors: [
                "homeMode": context.homeMode.rawValue,
                "timeOfDay": context.timeOfDay.rawValue
            ]
        )
        AuditTrailManager.shared.record(trail)
        for exporter in siemExporters { exporter.export(trail: trail) }
    }

    private func computeAdaptiveThresholds(from meta: [String: Any]) -> (Double, Double, Double)? {
        let userId = (meta["user_id"] as? String) ?? (meta["account_id"] as? String) ?? (meta["profile"] as? [String: Any])?["user_id"] as? String
        guard let uid = userId else { return nil }
        let cfg = AdaptiveConfigManager.shared.getConfig(for: uid)
        return (cfg.standardThreshold, cfg.elevatedThreshold, cfg.criticalThreshold)
    }

    private func computeThreatTaxonomy(labels: [String]) -> [String: Any] {
        var intent: String = "unknown"
        if labels.contains("entry_attempt") { intent = "entry_attempt" }
        else if labels.contains("recon") { intent = "recon" }
        else if labels.contains("persistent_presence") { intent = "persistent_presence" }
        var stage: String = "single_event"
        if labels.contains("persistent_presence") { stage = "multi_event" }
        if labels.contains("life_safety") { stage = "life_safety" }
        return [
            "intent": intent,
            "stage": stage
        ]
    }
}

// MARK: - Supporting Classes

/// Simple event parser
class EventParser {
    
    func parseRequest(json: String) throws -> ParsedRequest {
        guard let data = json.data(using: .utf8),
              let jsonObject = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NovinIntelligenceError.invalidInput("Invalid JSON format")
        }
        
        // Parse events
        guard let eventsArray = jsonObject["events"] as? [[String: Any]] else {
            throw NovinIntelligenceError.invalidInput("Missing events array")
        }
        
        let events = try eventsArray.map { eventDict in
            try parseEvent(from: eventDict)
        }
        
        // Parse home mode
        let homeMode = jsonObject["home_mode"] as? String ?? "away"
        
        return ParsedRequest(events: events, homeMode: homeMode, metadata: jsonObject)
    }
    
    private func parseEvent(from dict: [String: Any]) throws -> SimpleSecurityEvent {
        guard let type = dict["type"] as? String else {
            throw NovinIntelligenceError.invalidInput("Missing event type")
        }
        
        let timestamp: Date
        if let timestampValue = dict["timestamp"] as? TimeInterval {
            timestamp = Date(timeIntervalSince1970: timestampValue)
        } else {
            timestamp = Date()
        }
        
        let location = dict["location"] as? String
        let confidence = dict["confidence"] as? Double ?? 1.0
        let metadata = dict["metadata"] as? [String: Any] ?? [:]
        
        return SimpleSecurityEvent(
            type: type,
            timestamp: timestamp,
            location: location,
            confidence: confidence,
            metadata: metadata
        )
    }
}

/// Simple learning engine
class LearningEngine {
    
    private var assessmentCount = 0
    private var correctAssessments = 0
    private var userPatterns: [String: UserPattern] = [:]
    
    func loadUserPatterns() async {
        // Simple pattern loading - could be from UserDefaults or file
        // For now, start with empty patterns
    }
    
    func recordAssessment(_ assessment: ThreatAssessment, for events: [SimpleSecurityEvent]) {
        assessmentCount += 1
        
        // Learn patterns from this assessment
        for event in events {
            let loc = event.location ?? "unknown"
            let key = "\(event.type)_\(loc)"
            if userPatterns[key] == nil {
                userPatterns[key] = UserPattern()
            }
            userPatterns[key]?.recordAssessment(assessment.threatLevel)
        }
    }
    
    func recordFeedback(eventId: String, wasCorrect: Bool, actualThreatLevel: ThreatLevel?) {
        if wasCorrect {
            correctAssessments += 1
        }
        
        // Could implement more sophisticated learning here
    }
    
    func getAssessmentCount() -> Int {
        return assessmentCount
    }
    
    func getAccuracy() -> Double {
        guard assessmentCount > 0 else { return 0.0 }
        return Double(correctAssessments) / Double(assessmentCount)
    }

    func computeZoneDampening(events: [SimpleSecurityEvent]) -> [String: Double] {
        var locations: Set<String> = []
        for e in events { if let loc = e.location { locations.insert(loc.lowercased()) } }
        guard !locations.isEmpty else { return [:] }
        var scores: [String: [Double]] = [:]
        for (k, pattern) in userPatterns {
            guard let idx = k.lastIndex(of: "_") else { continue }
            let loc = String(k[k.index(after: idx)...]).lowercased()
            if !locations.contains(loc) { continue }
            let avg = pattern.getAverageThreatLevel()
            scores[loc, default: []].append(avg)
        }
        var damp: [String: Double] = [:]
        for (loc, arr) in scores {
            let avg = arr.reduce(0.0, +) / Double(arr.count)
            let d = max(0.0, min(0.3, (0.4 - avg) * 0.5))
            if d > 0 { damp[loc] = d }
        }
        return damp
    }
}

// MARK: - Supporting Types

struct ParsedRequest {
    let events: [SimpleSecurityEvent]
    let homeMode: String
    let metadata: [String: Any]
}

struct UserPattern {
    private var assessments: [ThreatLevel] = []
    
    mutating func recordAssessment(_ level: ThreatLevel) {
        assessments.append(level)
        
        // Keep only recent assessments
        if assessments.count > 100 {
            assessments.removeFirst()
        }
    }
    
    func getAverageThreatLevel() -> Double {
        guard !assessments.isEmpty else { return 0.5 }

        let sum = assessments.reduce(into: 0.0) { total, assessment in
            let value: Double
            switch assessment {
            case .low: value = 0.0
            case .standard: value = 1.0
            case .elevated: value = 2.0
            case .critical: value = 3.0
            }
            total += value
        }
        return sum / Double(assessments.count) / 3.0 // Normalize to 0-1
    }
}

public struct SystemStatus {
    public let isInitialized: Bool
    public let version: String
    public let assessmentsProcessed: Int
    public let accuracy: Double
}

// MARK: - Legacy Compatibility

/// Legacy SecurityAssessment for backward compatibility
public struct LegacySecurityAssessment {
    public let threatLevel: ThreatLevel
    public let confidence: Double
    public let summary: String
    public let reasoning: String
    public let timestamp: Date
    public let eventId: String
    public let metadata: [String: Any]
    
    public enum ThreatLevel: String, CaseIterable {
        case low = "low"
        case standard = "standard"
        case elevated = "elevated"
        case critical = "critical"
    }
}

/// Simple error types
// Removed local NovinIntelligenceError to avoid duplicate type declarations. Using canonical definition from ConsolidatedUtilities.swift.
// Using canonical NovinIntelligenceError from ConsolidatedUtilities.swift to avoid duplicate declarations.
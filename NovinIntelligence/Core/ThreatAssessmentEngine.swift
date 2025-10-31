//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// ThreatAssessmentEngine.swift
// Clean, simple threat assessment engine
//

import Foundation

/// Use canonical ThreatLevel from SecurityAssessment.swift
// Removed local ThreatLevel to avoid type duplication and ambiguity.

/// Clean event representation
public struct SimpleSecurityEvent {
    let type: String
    let timestamp: Date
    let location: String?
    let confidence: Double
    let metadata: [String: Any]
    
    init(type: String, timestamp: Date = Date(), location: String? = nil, confidence: Double = 1.0, metadata: [String: Any] = [:]) {
        self.type = type
        self.timestamp = timestamp
        self.location = location
        self.confidence = confidence
        self.metadata = metadata
    }
}

private struct AttentiveSequenceEncoder {
    func score(events: [SimpleSecurityEvent]) -> (score: Double, attentionPeak: Double) {
        guard events.count > 1 else { return (0.0, 0.0) }
        let sorted = events.sorted { $0.timestamp < $1.timestamp }
        let embed: (String) -> [Double] = { t in
            switch t.lowercased() {
            case "motion": return [0.3, 0.1, 0.0]
            case "door", "door_open": return [0.6, 0.2, 0.1]
            case "window", "window_open": return [0.6, 0.25, 0.1]
            case "person": return [0.7, 0.6, 0.2]
            case "glass_break": return [0.95, 0.8, 0.4]
            case "smoke", "fire": return [1.0, 0.9, 0.5]
            case "sound": return [0.4, 0.3, 0.1]
            default: return [0.5, 0.3, 0.1]
            }
        }
        let vecs = sorted.map { embed($0.type) }
        let last = vecs.last!
        let scale = 1.0 / sqrt(3.0)
        var logits: [Double] = []
        for v in vecs {
            let dot = v[0]*last[0] + v[1]*last[1] + v[2]*last[2]
            logits.append(dot * scale)
        }
        let maxLogit = logits.max() ?? 0
        let exps = logits.map { exp($0 - maxLogit) }
        let sumExp = exps.reduce(0, +)
        let attn = exps.map { $0 / max(1e-9, sumExp) }
        let peak = attn.max() ?? 0
        let entropy = -attn.reduce(0.0) { $0 + ($1 > 0 ? $1 * log(max($1, 1e-9)) : 0.0) }
        let coherence = max(0.0, 1.0 - min(1.0, entropy))
        let baseline = SequenceEncoder().score(events: events)
        let s = min(1.0, max(0.0, 0.5 * baseline + 0.5 * coherence))
        return (s, peak)
    }
}

fileprivate func buildRuleContext(events: [SimpleSecurityEvent], context: AssessmentContext) -> [String: Any] {
        let hour = Calendar.current.component(.hour, from: Date())
        let type = events.first?.type ?? ""
        let duration: Double = {
            guard let maxT = events.map({ $0.timestamp }).max(), let minT = events.map({ $0.timestamp }).min() else { return 0.0 }
            return max(0.0, maxT.timeIntervalSince(minT))
        }()
        let avgConf = events.reduce(0.0, { $0 + $1.confidence }) / Double(max(1, events.count))
        let zones = Set(events.compactMap { $0.location?.lowercased() }).count
        return [
            "hour": hour,
            "event_type": type,
            "home_mode": context.homeMode.rawValue,
            "duration": duration,
            "confidence": avgConf,
            "zone_count": zones
        ]
    }

private struct SequenceEncoder {
    func score(events: [SimpleSecurityEvent]) -> Double {
        guard events.count > 1 else { return 0.0 }
        let sorted = events.sorted { $0.timestamp < $1.timestamp }
        let span = sorted.last!.timestamp.timeIntervalSince(sorted.first!.timestamp)
        let tight = max(0.0, 1.0 - min(1.0, span / 300.0))
        func level(_ t: String) -> Int {
            switch t.lowercased() {
            case "motion": return 1
            case "door", "window": return 2
            case "person": return 3
            case "glass_break": return 4
            case "smoke", "fire": return 5
            default: return 2
            }
        }
        let levels = sorted.map { level($0.type) }
        let escalating = zip(levels, levels.dropFirst()).allSatisfy { $0 <= $1 } ? 1.0 : 0.0
        let zones = Set(sorted.compactMap { $0.location?.lowercased() }).count
        let multiZone = zones >= 2 ? 1.0 : 0.0
        let countFactor = min(1.0, Double(sorted.count) / 5.0)
        let s = (0.4 * tight + 0.4 * escalating + 0.2 * multiZone) * countFactor
        return max(0.0, min(1.0, s))
    }
}

private struct EventFusion {
    func score(events: [SimpleSecurityEvent], context: AssessmentContext) -> Double {
        guard !events.isEmpty else { return 0.0 }
        let tNow = Date()
        let window: TimeInterval = 60.0
        let recent = events.filter { abs(tNow.timeIntervalSince($0.timestamp)) <= window }
        if recent.isEmpty { return 0.0 }
        let types = recent.map { $0.type.lowercased() }
        let hasMotion = types.contains("motion")
        let hasDoor = types.contains { ["door","door_open","window","window_open"].contains($0) }
        let hasPerson = types.contains("person")
        let hasSound = types.contains("sound") || types.contains("glass_break")
        var likelihood = 0.0
        if hasMotion && hasDoor { likelihood += 0.4 }
        if hasMotion && hasPerson { likelihood += 0.3 }
        if hasDoor && hasPerson { likelihood += 0.4 }
        if hasSound { likelihood += 0.2 }
        let zones = Set(recent.compactMap { $0.location?.lowercased() }).count
        if zones >= 2 { likelihood += 0.2 }
        let camRel = context.sensorHealth["person"] ?? 1.0
        if hasMotion && !hasPerson && camRel < 0.5 { likelihood += 0.2 }
        return max(0.0, min(1.0, likelihood))
    }
}

/// Simple assessment result
public struct ThreatAssessment {
    let threatLevel: ThreatLevel
    let confidence: Double
    let reasoning: String
    let timestamp: Date
    let eventId: String
    enum AlertTier: String {
        case info
        case caution
        case critical
    }
    let alertTier: AlertTier
    let supportingEvents: [String]
    let confidenceBreakdown: [String: Double]
    let labels: [String]
    let ruleScore: Double
    let sequenceScore: Double
    let firedRules: [String]
    
    init(threatLevel: ThreatLevel, confidence: Double, reasoning: String, eventId: String = UUID().uuidString, alertTier: AlertTier = .caution, supportingEvents: [String] = [], confidenceBreakdown: [String: Double] = [:], labels: [String] = [], ruleScore: Double = 0.0, sequenceScore: Double = 0.0, firedRules: [String] = []) {
        self.threatLevel = threatLevel
        self.confidence = confidence
        self.reasoning = reasoning
        self.timestamp = Date()
        self.eventId = eventId
        self.alertTier = alertTier
        self.supportingEvents = supportingEvents
        self.confidenceBreakdown = confidenceBreakdown
        self.labels = labels
        self.ruleScore = ruleScore
        self.sequenceScore = sequenceScore
        self.firedRules = firedRules
    }
}

/// Context for threat assessment
public struct AssessmentContext {
    let homeMode: HomeMode
    let timeOfDay: TimeOfDay
    let dayOfWeek: DayOfWeek
    let recentEvents: [SimpleSecurityEvent]
    let sensorHealth: [String: Double]
    let externalContext: [String: Any]
    let zoneDampening: [String: Double]
    let quietHours: (start: Int, end: Int)?
    let thresholds: (standard: Double, elevated: Double, critical: Double)?
    
    enum HomeMode: String {
        case home, away, vacation
    }
    
    enum TimeOfDay: String {
        case morning, afternoon, evening, night
        
        init(hour: Int) {
            switch hour {
            case 6..<12: self = .morning
            case 12..<17: self = .afternoon
            case 17..<22: self = .evening
            default: self = .night
            }
        }
    }
    
    enum DayOfWeek: String {
        case weekday, weekend
        
        init(date: Date) {
            let calendar = Calendar.current
            let weekday = calendar.component(.weekday, from: date)
            self = (weekday == 1 || weekday == 7) ? .weekend : .weekday
        }
    }
}

/// Main threat assessment engine - clean and simple
public class ThreatAssessmentEngine {
    
    private let riskCalculator = RiskCalculator()
    private let patternDetector = PatternDetector()
    private let contextAnalyzer = ContextAnalyzer()
    
    public init() {}
    
    /// Main assessment method - single point of entry
    public func assess(events: [SimpleSecurityEvent], context: AssessmentContext) -> ThreatAssessment {
        
        // Step 1: Calculate base risk for each event
        let eventRisks = events.map { event in
            riskCalculator.calculateRisk(for: event, context: context)
        }
        
        // Step 2: Detect patterns across events
        let patterns = patternDetector.detectPatterns(in: events, context: context)
        
        // Step 3: Apply contextual adjustments
        let contextualRisk = contextAnalyzer.adjustForContext(
            baseRisks: eventRisks,
            patterns: patterns,
            context: context
        )
        
        let ruleCtx = buildRuleContext(events: events, context: context)
        let ruleResult = BayesianRuleEngine.shared.evaluateRules(context: ruleCtx, features: [:])
        let ruleContribution = max(0.0, min(1.0, ruleResult.score)) * 0.15
        let seqRes = AttentiveSequenceEncoder().score(events: events)
        let sequenceScore = seqRes.score
        let sequenceContribution = sequenceScore * 0.15
        let fusionScore = EventFusion().score(events: events, context: context)
        let fusionContribution = fusionScore * 0.15
        var totalRisk = contextualRisk.totalRisk + ruleContribution + sequenceContribution + fusionContribution
        totalRisk = min(1.0, max(0.0, totalRisk))
        let threatLevel = determineThreatLevel(risk: totalRisk, thresholds: context.thresholds)
        
        // Step 5: Generate clear reasoning
        let reasoning = generateReasoning(
            events: events,
            patterns: patterns,
            contextualRisk: contextualRisk,
            context: context
        )
        
        let baseAvg = eventRisks.reduce(0.0) { $0 + $1.risk } / Double(max(1, eventRisks.count))
        let patternAdd = patterns.reduce(0.0) { $0 + ($1.confidence * 0.2) }
        let preContext = min(baseAvg + patternAdd, 1.0)
        let contextDelta = max(0.0, contextualRisk.totalRisk - preContext)
        let types = Array(Set(events.map { $0.type }))
        let labels = computeLabels(events: events, patterns: patterns, context: context, risk: contextualRisk.totalRisk)
        return ThreatAssessment(
            threatLevel: threatLevel,
            confidence: contextualRisk.confidence,
            reasoning: reasoning,
            alertTier: mapAlertTier(threatLevel),
            supportingEvents: types,
            confidenceBreakdown: [
                "base": baseAvg,
                "pattern": patternAdd,
                "context": contextDelta,
                "rules": ruleContribution,
                "sequence": sequenceContribution,
                "seq_attn": seqRes.attentionPeak,
                "fusion": fusionContribution
            ],
            labels: labels,
            ruleScore: ruleResult.score,
            sequenceScore: sequenceScore,
            firedRules: ruleResult.firedRules
        )
    }
    
    private func determineThreatLevel(risk: Double, thresholds: (standard: Double, elevated: Double, critical: Double)? = nil) -> ThreatLevel {
        let t = thresholds ?? (0.25, 0.5, 0.75)
        if risk < t.standard { return .low }
        if risk < t.elevated { return .standard }
        if risk < t.critical { return .elevated }
        return .critical
    }
    
    private func mapAlertTier(_ level: ThreatLevel) -> ThreatAssessment.AlertTier {
        switch level {
        case .low: return .info
        case .standard: return .caution
        case .elevated: return .caution
        case .critical: return .critical
        }
    }
    
    private func generateReasoning(
        events: [SimpleSecurityEvent],
        patterns: [DetectedPattern],
        contextualRisk: ContextualRisk,
        context: AssessmentContext
    ) -> String {
        
        var reasons: [String] = []
        
        // Event-based reasoning
        if events.count == 1 {
            let event = events[0]
            reasons.append("\(event.type.capitalized) detected at \(event.location ?? "unknown location")")
        } else {
            reasons.append("\(events.count) events detected in sequence")
        }
        
        // Pattern-based reasoning
        for pattern in patterns {
            switch pattern.type {
            case .repeated:
                reasons.append("Repeated activity pattern detected")
            case .escalating:
                reasons.append("Escalating threat pattern")
            case .suspicious:
                reasons.append("Suspicious behavior pattern")
            }
        }
        
        // Context-based reasoning
        if context.homeMode == .away && contextualRisk.totalRisk > 0.3 {
            reasons.append("Activity while away from home")
        }
        
        if context.timeOfDay == .night && contextualRisk.totalRisk > 0.4 {
            reasons.append("Unusual nighttime activity")
        }
        
        // Quiet hours
        if let window = context.quietHours {
            let hour = Calendar.current.component(.hour, from: Date())
            let inQuiet = (window.start <= window.end) ? (hour >= window.start && hour < window.end) : (hour >= window.start || hour < window.end)
            if inQuiet { reasons.append("Quiet-hours policy applied") }
        }
        return reasons.joined(separator: ". ")
    }
}

// MARK: - Supporting Classes

/// Simple risk calculation
class RiskCalculator {
    
    func calculateRisk(for event: SimpleSecurityEvent, context: AssessmentContext) -> EventRisk {
        
        var baseRisk: Double = 0.0
        
        // Base risk by event type
        switch event.type.lowercased() {
        case "motion":
            baseRisk = 0.2
        case "door", "window":
            baseRisk = 0.4
        case "glass_break":
            baseRisk = 0.8
        case "person":
            baseRisk = 0.5
        case "smoke", "fire":
            baseRisk = 0.9
        default:
            baseRisk = 0.3
        }
        
        // Adjust for confidence
        baseRisk *= event.confidence
        
        // Adjust for context
        if context.homeMode == .away {
            baseRisk *= 1.5
        }
        
        if context.timeOfDay == .night {
            baseRisk *= 1.3
        }
        
        if event.type.lowercased() == "motion" {
            let isEntry = (event.metadata["is_entry_point"] as? Bool) ?? false
            let timePeriod = (event.metadata["time_period"] as? String) ?? ""
            if !isEntry && (timePeriod == "afternoon" || timePeriod == "morning") && context.homeMode == .home {
                baseRisk *= 0.6
            }
            if let count = event.metadata["aggregated_count"] as? Int, count == 1 {
                baseRisk *= 0.85
            }
        }
        
        return EventRisk(risk: min(baseRisk, 1.0), confidence: event.confidence)
    }
}

/// Pattern detection
class PatternDetector {
    
    func detectPatterns(in events: [SimpleSecurityEvent], context: AssessmentContext) -> [DetectedPattern] {
        var patterns: [DetectedPattern] = []
        
        // Repeated events
        if events.count >= 3 {
            let types = events.map { $0.type }
            if Set(types).count == 1 {
                patterns.append(DetectedPattern(type: .repeated, confidence: 0.8))
            }
        }
        
        // Escalating pattern (different event types in sequence)
        if events.count >= 2 {
            let riskLevels = events.map { getRiskLevel(for: $0.type) }
            if riskLevels.sorted() == riskLevels {
                patterns.append(DetectedPattern(type: .escalating, confidence: 0.7))
            }
        }
        
        let motionCount = events.filter { $0.type.lowercased() == "motion" }.count
        let hasPerson = events.contains { $0.type.lowercased() == "person" }
        let camReliability = context.sensorHealth["person"] ?? 1.0
        if motionCount >= 2 && !hasPerson && camReliability < 0.5 {
            patterns.append(DetectedPattern(type: .suspicious, confidence: 0.8))
        }
        
        return patterns
    }
    
    private func getRiskLevel(for eventType: String) -> Int {
        switch eventType.lowercased() {
        case "motion": return 1
        case "door", "window": return 2
        case "person": return 3
        case "glass_break": return 4
        default: return 2
        }
    }
}

/// Context analysis
class ContextAnalyzer {
    
    func adjustForContext(
        baseRisks: [EventRisk],
        patterns: [DetectedPattern],
        context: AssessmentContext
    ) -> ContextualRisk {
        
        let totalBaseRisk = baseRisks.reduce(0.0) { $0 + $1.risk } / Double(baseRisks.count)
        let patternRisk = patterns.reduce(0.0) { $0 + ($1.confidence * 0.2) }
        
        var adjustedRisk = totalBaseRisk + patternRisk
        
        let motionCount = context.recentEvents.filter { $0.type.lowercased() == "motion" }.count
        let doorCount = context.recentEvents.filter { ["door", "window"].contains($0.type.lowercased()) }.count
        let personReliability = context.sensorHealth["person"] ?? 1.0
        if (motionCount >= 2 || doorCount >= 1) && personReliability < 0.5 {
            adjustedRisk *= 1.2
        }
        
        // Sensor-blind fallback (handled above) and zone dampening
        if let loc = context.recentEvents.first?.location {
            let key = loc.lowercased()
            if let damp = context.zoneDampening[key] { adjustedRisk *= max(0.0, min(1.0, 1.0 - damp)) }
        }
        
        // External context
        if let crime = (context.externalContext["crime_rate_24h"] as? Double) ?? (context.externalContext["crime_index"] as? Double) {
            adjustedRisk *= (1.0 + min(0.5, max(0.0, crime)))
        }
        if let weather = context.externalContext["weather_alert_level"] as? Double, weather > 0.7 {
            adjustedRisk *= 1.05
        }
        
        // Quiet hours dampening unless high-severity type
        if let window = context.quietHours {
            let hour = Calendar.current.component(.hour, from: Date())
            let inQuiet = (window.start <= window.end) ? (hour >= window.start && hour < window.end) : (hour >= window.start || hour < window.end)
            if inQuiet {
                let hasCriticalType = context.recentEvents.contains { ["glass_break","fire","smoke"].contains($0.type.lowercased()) }
                if !hasCriticalType { adjustedRisk *= 0.8 }
            }
        }
        
        // Time-based adjustments
        switch context.timeOfDay {
        case .night:
            adjustedRisk *= 1.2
        case .morning, .afternoon:
            adjustedRisk *= 0.8
        case .evening:
            adjustedRisk *= 1.0
        }
        
        // Mode-based adjustments
        switch context.homeMode {
        case .away:
            adjustedRisk *= 1.3
        case .vacation:
            adjustedRisk *= 1.5
        case .home:
            adjustedRisk *= 0.9
        }
        
        let confidence = baseRisks.reduce(0.0) { $0 + $1.confidence } / Double(baseRisks.count)
        
        return ContextualRisk(
            totalRisk: min(adjustedRisk, 1.0),
            confidence: confidence
        )
    }
}

// MARK: - Labeling

private extension ThreatAssessmentEngine {
    func computeLabels(events: [SimpleSecurityEvent], patterns: [DetectedPattern], context: AssessmentContext, risk: Double) -> [String] {
        var labels: Set<String> = []
        let types = events.map { $0.type.lowercased() }
        let hasDoorOrWindow = types.contains { ["door","window","door_open","window_open"].contains($0) }
        let motionCount = types.filter { $0 == "motion" }.count
        let hasPerson = types.contains("person")
        
        // Intent markers
        if motionCount >= 3 && !hasPerson { labels.insert("recon") }
        if hasDoorOrWindow && context.homeMode != .home { labels.insert("entry_attempt") }
        if patterns.contains(where: { $0.type == .repeated }) { labels.insert("persistent_presence") }
        if types.contains("glass_break") || types.contains("fire") || types.contains("smoke") { labels.insert("life_safety") }
        
        // Confidence/risk qualifiers
        if risk >= 0.75 { labels.insert("high_risk") }
        if (context.sensorHealth["person"] ?? 1.0) < 0.5 { labels.insert("camera_degraded") }
        
        return Array(labels)
    }
}

// MARK: - Supporting Types

struct EventRisk {
    let risk: Double
    let confidence: Double
}

struct ContextualRisk {
    let totalRisk: Double
    let confidence: Double
}

struct DetectedPattern {
    let type: PatternType
    let confidence: Double
    
    enum PatternType {
        case repeated
        case escalating
        case suspicious
    }
}
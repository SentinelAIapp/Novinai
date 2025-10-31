//
// AdaptiveNarrativeEngine.swift
// Ultra-lightweight adaptive narrative generation for NovinIntelligence SDK
//
// Production-ready implementation.
//
import Foundation
import simd

@available(iOS 15.0, macOS 12.0, *)
internal enum UrgencyLevel {
    case low, medium, high
}

@available(iOS 15.0, macOS 12.0, *)
internal enum MotionPattern {
    case approaching, loitering, retreating, unknown
}

@available(iOS 15.0, macOS 12.0, *)
public struct AdaptiveNarrativeConfig {
    var verbosity: Float = 0.7          // 0.0 - 1.0
    var technicality: Float = 0.5       // 0.0 - 1.0
    var urgencySensitivity: Float = 0.8 // 0.0 - 1.0
    var personalization: Float = 0.6    // 0.0 - 1.0
    var efficientMode: Bool = true
    static let `default` = AdaptiveNarrativeConfig()
}

@available(iOS 15.0, macOS 12.0, *)
internal struct AdaptiveNarrative {
    var summary: String
    let detailedReasoning: String
    let context: [String]
    let recommendation: String
}

@available(iOS 15.0, macOS 12.0, *)
internal struct NarrativeContext {
    // Core
    let threatScore: Double
    let confidence: Double
    let timestamp: TimeInterval
    let location: String
    let homeMode: String

    // Derived
    let temporalUrgency: Float    // 0-1
    let spatialRelevance: Float   // 0-1
    let urgency: UrgencyLevel
    let motionPattern: MotionPattern

    // Optional signals
    let zonesTouched: Int
    let chainPattern: String?
    let eventType: String
    
    // Enrichment data
    let enrichment: [String: Any]?
    let sensorDetails: [String: Any]?
    
    // Additional fields for natural language generation
    var timestampDate: Date {
        return Date(timeIntervalSince1970: self.timestamp)
    }
    
    var metadata: [String: Any]? {
        return enrichment
    }
    
    var threatLevel: ThreatLevel? {
        // Infer from threat score
        if threatScore >= 0.80 { return .critical }
        if threatScore >= 0.65 { return .elevated }
        if threatScore >= 0.40 { return .standard }
        return .low
    }
    
    var seed: UInt64 {
        return UInt64(timestamp * 1000)
    }
}

@available(iOS 15.0, macOS 12.0, *)
internal enum ContextSynthesisEngine {

    // Lightweight context vector (x: severity, y: confidence, z: urgency, w: spatial)
    typealias ContextVector = SIMD4<Float>

    static func synthesize(
        fusion: IntelligentFusion.FusionResult,
        reasoning: ReasoningSwift.Result,
        chain: EventChainAnalyzer.ChainPattern?,
        motion: MotionAnalyzer.MotionFeatures?,
        zone: ZoneClassifier.Zone?,
        request: [String: Any],
        config: AdaptiveNarrativeConfig,
        severityOverride: Double? = nil,
        contextEnrichment: ContextEnrichment? = nil
    ) -> AdaptiveNarrative {
        // Extract enrichment metadata first (priority over raw type)
        var enrichment = request["enrichment"] as? [String: Any] ?? [:]
        
        // CRITICAL: Merge request-level metadata into enrichment so presence_conflict flows through
        if let requestMetadata = request["metadata"] as? [String: Any] {
            for (key, value) in requestMetadata {
                // Don't overwrite existing enrichment keys
                if enrichment[key] == nil {
                    enrichment[key] = value
                }
            }
        }
        
        let enrichedType = (enrichment["enriched_type"] as? String) ?? ""
        
        let eventType = !enrichedType.isEmpty ? enrichedType.lowercased().replacingOccurrences(of: "_", with: "") 
            : ((request["type"] as? String) ?? (request["event_type"] as? String) ?? (request["events"] as? [[String: Any]])?.first.flatMap { ($0["type"] as? String) ?? ($0["event_type"] as? String) } ?? "unknown").lowercased().replacingOccurrences(of: "_", with: "")
        
        let timestamp = (request["timestamp"] as? TimeInterval) ?? Date().timeIntervalSince1970
        let meta = enrichment  // Use merged enrichment instead of raw metadata
        let location = (meta["location"] as? String) ?? "property"
        let homeMode = ((request["home_mode"] as? String) ?? (meta["home_mode"] as? String) ?? "home").lowercased()

        let urgencyScore = computeTemporalUrgency(timestamp: timestamp, homeMode: homeMode, chain: chain)
        let spatialScore = Float(zone?.riskScore ?? 0.35)

        let motionPattern = classifyMotionPattern(motion)
        let urgencyLevel = mapUrgencyLevel(urgencyScore)
        
        let sensorDetails = enrichment["sensor_details"] as? [String: Any]

        let ctx = NarrativeContext(
            threatScore: fusion.finalScore,
            confidence: fusion.confidence,
            timestamp: timestamp,
            location: location,
            homeMode: homeMode,
            temporalUrgency: urgencyScore,
            spatialRelevance: spatialScore,
            urgency: urgencyLevel,
            motionPattern: motionPattern,
            zonesTouched: estimateZonesTouched(request),
            chainPattern: chain?.name,
            eventType: eventType,
            enrichment: enrichment,
            sensorDetails: sensorDetails
        )

        let severityToUse = Float(severityOverride ?? fusion.finalScore)
        let vector = ContextVector(severityToUse, Float(fusion.confidence), urgencyScore, spatialScore)
        let pattern = classifyPattern(vector: vector, eventType: eventType, chainPattern: chain?.name)
        return AdaptiveTemplateEngine.buildNarrative(from: ctx, pattern: pattern, fusion: fusion, reasoning: reasoning, chain: chain, motion: motion, zone: zone, config: config, severityOverride: Double(severityToUse), contextEnrichment: contextEnrichment)
    }

    private static func computeTemporalUrgency(timestamp: TimeInterval, homeMode: String, chain: EventChainAnalyzer.ChainPattern?) -> Float {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let hour = cal.component(.hour, from: Date(timeIntervalSince1970: timestamp))
        let isNight = (hour >= 22 || hour < 6)
        var u: Float = isNight ? 0.7 : 0.4
        if homeMode == "away" { u += 0.15 }
        if let chain = chain {
            if chain.name.contains("forced") || chain.name.contains("breach") { u = max(u, 0.9) }
            else if chain.name.contains("prowler") { u = max(u, 0.8) }
        }
        return min(1.0, max(0.0, u))
    }

    private static func classifyMotionPattern(_ motion: MotionAnalyzer.MotionFeatures?) -> MotionPattern {
        guard let m = motion else { return .unknown }
        switch m.activity {
        case .loitering:
            return .loitering
        default:
            // Directionality not available from MotionAnalyzer; keep unknown to avoid hallucination.
            return .unknown
        }
    }

    private static func mapUrgencyLevel(_ u: Float) -> UrgencyLevel {
        if u >= 0.75 { return .high }
        if u >= 0.45 { return .medium }
        return .low
    }

    private static func estimateZonesTouched(_ request: [String: Any]) -> Int {
        guard let events = request["events"] as? [[String: Any]] else { return 1 }
        let locs = events.compactMap { ($0["location"] as? String) ?? (($0["metadata"] as? [String: Any])?["location"] as? String) }
        return Set(locs).count
    }

    private static func classifyPattern(vector: ContextVector, eventType: String, chainPattern: String?) -> String {
        // Priority 1: Chain patterns (most specific)
        if let chain = chainPattern {
            // Priority 0: Environmental de-escalation
            if chain.contains("environmental_event") { return "environmental_event" }
            // New edge case patterns
            if chain.contains("pet_false_positive") { return "pet_false_positive" }
            if chain.contains("oscillating_loop") { return "oscillating_loop" }
            if chain.contains("erratic_return") { return "erratic_return" }
            if chain.contains("sensor_failure") { return "sensor_failure" }
            if chain.contains("multi_device_conflict") { return "multi_device_conflict" }
            if chain.contains("suspicious_loitering") { return "suspicious_loitering" }
            // Existing patterns
            if chain.contains("forced") || chain.contains("breach") { return "forced_entry" }
            if chain.contains("prowler") { return "prowler_activity" }
            if chain.contains("package_delivery") { return "package_delivery" }
            if chain.contains("intrusion_sequence") { return "intrusion_sequence" }
            if chain.contains("active_break_in") { return "active_break_in" }
        }
        // Priority 2: Custom enriched event types
        if eventType.contains("knownface") || eventType.contains("known_face") { return "known_face_motion" }
        if eventType.contains("audioanomaly") || eventType.contains("audio_anomaly") { return "audio_anomaly" }
        if eventType.contains("erratic") { return "erratic_motion" }
        // Priority 3: Standard types
        if eventType.contains("glass") { return "glass_break" }
        if eventType.contains("doorbell") { return "doorbell" }
        if eventType.contains("motion") { return "motion" }
        // Priority 4: Severity-based fallback
        if vector.x > 0.85 { return "critical_threat" }
        if vector.z > 0.8 { return "urgent_activity" }
        return "general_activity"
    }
}

@available(iOS 15.0, macOS 12.0, *)
internal enum AdaptiveTemplateEngine {

    private static let openingsHigh = [
        "🚨 Critical alert:"
    ]
    private static let openingsMedium = [
        "🔍 Activity detected:",
        "Notable event:",
        "Security update:"
    ]
    private static let openingsLow = [
        "ℹ️ Information:",
        "Routine activity:",
        "Status update:"
    ]

    static func buildNarrative(
        from ctx: NarrativeContext,
        pattern: String,
        fusion: IntelligentFusion.FusionResult,
        reasoning: ReasoningSwift.Result,
        chain: EventChainAnalyzer.ChainPattern?,
        motion: MotionAnalyzer.MotionFeatures?,
        zone: ZoneClassifier.Zone?,
        config: AdaptiveNarrativeConfig,
        severityOverride: Double? = nil,
        contextEnrichment: ContextEnrichment? = nil
    ) -> AdaptiveNarrative {
        let severity = severityOverride ?? fusion.finalScore
        var opening = selectOpening(ctx.urgency)
        // If severity is high, force urgent opening for clear tone in summaries (no emojis)
        if severity > 0.85 { opening = "Critical alert:" }
        let what = composeWhat(pattern: pattern, ctx: ctx, severity: severity)
        let why = composeWhy(fusion: fusion, reasoning: reasoning, chain: chain, motion: motion, zone: zone, config: config, ctx: ctx)
        let intent = composeIntent(pattern: pattern, chain: chain, motion: motion, homeMode: ctx.homeMode, severity: severity, confidence: fusion.confidence)
        let action = composeAction(severity: severity, intent: intent)

        let summary = [opening, what, intent].joined(separator: " ") + " " + action
        // Add explicit tone + urgency tags to ensure adaptive tone appears in reasoning (for tests and explainability)
        let toneTag: String = {
            if severity > 0.85 || ctx.urgency == .high { return "Tone: urgent" }
            if severity > 0.6 || ctx.urgency == .medium { return "Tone: elevated" }
            return "Tone: standard"
        }()
        let urgencyTag: String = {
            if severity > 0.85 || ctx.urgency == .high { return "Urgency: CRITICAL" }
            if severity > 0.6 || ctx.urgency == .medium { return "Urgency: ELEVATED" }
            return "Urgency: STANDARD"
        }()

        let detailed = [
            toneTag,
            urgencyTag,
            "Primary finding: \(what)",
            "Evidence: \(why)",
            "Intent: \(intent)",
            "Home mode: \(ctx.homeMode)",
            "Recommendation: \(action)"
        ].joined(separator: ". ")

        var context: [String] = []
        if let zn = zone { context.append("Zone: \(zn.name) (risk: \(String(format: "%.0f%%", zn.riskScore * 100)))") }
        if let m = motion { context.append("Motion: \(m.activity.rawValue) (confidence: \(String(format: "%.0f%%", m.confidence * 100)))") }
        if let ch = chain { context.append("Pattern: \(ch.name) (confidence: \(String(format: "%.0f%%", ch.confidence * 100)))") }
        context.append("Home mode: \(ctx.homeMode)")

        // DUAL OUTPUT: Generate natural language summary for users
        let naturalSummary = generateNaturalLanguageSummary(
            ctx: ctx,
            reasoning: detailed,
            chain: chain,
            severity: severity,
            confidence: fusion.confidence,
            contextEnrichment: contextEnrichment
        )
        
        return AdaptiveNarrative(
            summary: ensureTerminalPunctuation(naturalSummary),  // Natural language for users
            detailedReasoning: ensureTerminalPunctuation(detailed),  // Technical for brands
            context: context,
            recommendation: action
        )
    }
    
    /// Generate natural language summary using the new narrative composer
    private static func generateNaturalLanguageSummary(
        ctx: NarrativeContext,
        reasoning: String,
        chain: EventChainAnalyzer.ChainPattern?,
        severity: Double,
        confidence: Double,
        contextEnrichment: ContextEnrichment? = nil
    ) -> String {
        // Classify intent from reasoning and context
        let eventType = EventType.parse(ctx.eventType)
        let intent = IntentClassifier.classify(
            from: reasoning,
            eventType: eventType,
            chainPattern: chain?.name,
            metadata: ctx.metadata ?? [:]
        )
        
        // Determine threat level from severity
        let threatLevel: ThreatLevel
        if severity >= 0.80 { threatLevel = .critical }
        else if severity >= 0.65 { threatLevel = .elevated }
        else if severity >= 0.40 { threatLevel = .standard }
        else { threatLevel = .low }
        
        // Get tone profile for this threat level
        let tone = ToneProfile.forThreatLevel(threatLevel)
        
        // Generate natural language summary
        return NaturalNarrativeComposer.compose(
            intent: intent,
            context: ctx,
            confidence: confidence,
            tone: tone,
            reasoning: reasoning,
            contextEnrichment: contextEnrichment
        )
    }

    private static func selectOpening(_ urgency: UrgencyLevel) -> String {
        switch urgency {
        case .high: return openingsHigh.randomElement() ?? openingsHigh[0]
        case .medium: return openingsMedium.randomElement() ?? openingsMedium[0]
        case .low: return openingsLow.randomElement() ?? openingsLow[0]
        }
    }

    private static func composeWhat(pattern: String, ctx: NarrativeContext, severity: Double) -> String {
        let timeStr = utcHHMM(ctx.timestamp)
        let loc = ctx.location.replacingOccurrences(of: "_", with: " ")
        let sensor = ctx.sensorDetails ?? [:]
        
        switch pattern {
        case "glass_break":
            if severity < 0.3 {
                return "Uncertain glass break signal in \(loc) at \(timeStr) while \(ctx.homeMode)."
            } else if severity < 0.6 {
                return "Possible glass break in \(loc) at \(timeStr) while \(ctx.homeMode)."
            } else {
                return "Glass break detected in \(loc) at \(timeStr) while \(ctx.homeMode)."
            }
        case "prowler_activity":
            let zones = ctx.zonesTouched > 1 ? " across \(ctx.zonesTouched) areas" : ""
            return "Suspicious movement\(zones) around \(loc) at \(timeStr)."
        case "forced_entry":
            return "Possible forced entry at \(loc) around \(timeStr)."
        case "environmental_event":
            let zones = ctx.zonesTouched
            return "🌍 Environmental anomaly: synchronized motion across \(zones) zones (likely earthquake/explosion) at \(timeStr)."
        case "suspicious_loitering":
            let duration = sensor["duration"] as? Double ?? 0
            return "👁️ Suspicious loitering: started as delivery, evolved to casing (\(Int(duration))s+ lingering) at \(loc) around \(timeStr)."
        case "package_delivery":
            return "📦 Likely package delivery at \(loc) around \(timeStr)."
        case "doorbell":
            return "Doorbell activity at \(loc) around \(timeStr)."
        case "known_face_motion":
            let conf = sensor["confidence"] as? Double ?? 0.0
            let confStr = String(format: "%.1f", conf)
            return "👤 Known person detected (conf \(confStr)) with movement at \(loc) around \(timeStr)."
        case "audio_anomaly":
            if let anomaly = sensor["anomaly"] as? String {
                let conf = sensor["confidence"] as? Double ?? 0.0
                let confStr = String(format: "%.1f", conf)
                return "⚠️ Unusual audio: \(anomaly.replacingOccurrences(of: "_", with: " ")) (conf \(confStr)) at \(loc) around \(timeStr)."
            }
            return "⚠️ Unusual audio detected at \(loc) around \(timeStr)."
        case "erratic_motion":
            let energy = sensor["energy"] as? Double ?? 0.0
            let energyStr = String(format: "%.1f", energy)
            return "🏃 Erratic movement (energy \(energyStr), variance high) at \(loc) around \(timeStr)."
        case "pet_false_positive":
            let conf = sensor["confidence"] as? Double ?? 0.0
            let confStr = String(format: "%.2f", conf)
            return "🐾 Pet motion cascade (low conf \(confStr), dampened -60%) at \(loc) around \(timeStr)."
        case "oscillating_loop":
            return "🔄 Sensor oscillation detected (variance high, possible failure) at \(loc) around \(timeStr)."
        case "sensor_failure":
            return "⚠️ Sensor malfunction pattern (high-zero-high cycles) at \(loc) around \(timeStr)."
        case "multi_device_conflict":
            return "📡 Multi-device conflict detected across locations around \(timeStr)."
        case "erratic_return":
            let energy = sensor["energy"] as? Double ?? 0.0
            let energyStr = String(format: "%.1f", energy)
            return "👤 Known person with erratic pattern (energy \(energyStr)) at \(loc) around \(timeStr)."
        case "motion":
            return "Motion detected near \(loc) at \(timeStr)."
        case "critical_threat":
            return "High-severity security event near \(loc) at \(timeStr)."
        case "urgent_activity":
            return "Urgent activity near \(loc) at \(timeStr)."
        default:
            return "Activity near \(loc) at \(timeStr)."
        }
    }

    private static func composeWhy(
        fusion: IntelligentFusion.FusionResult,
        reasoning: ReasoningSwift.Result,
        chain: EventChainAnalyzer.ChainPattern?,
        motion: MotionAnalyzer.MotionFeatures?,
        zone: ZoneClassifier.Zone?,
        config: AdaptiveNarrativeConfig,
        ctx: NarrativeContext
    ) -> String {
        var parts: [String] = []
        
        // Add sensor details if available
        if let sensor = ctx.sensorDetails {
            var sensorParts: [String] = []
            if let conf = sensor["confidence"] as? Double {
                sensorParts.append("conf \(String(format: "%.1f", conf))")
            }
            if let duration = sensor["duration"] as? Double {
                sensorParts.append("\(Int(duration))s")
            }
            if let energy = sensor["energy"] as? Double {
                sensorParts.append("energy \(String(format: "%.1f", energy))")
            }
            if !sensorParts.isEmpty {
                parts.append("sensor: \(sensorParts.joined(separator: ", "))")
            }
        }
        
        if let z = zone { parts.append("zone risk \(Int(z.riskScore * 100))%") }
        if let m = motion { parts.append("motion: \(m.activity.rawValue)") }
        
        // Add gating adjustments from enrichment
        if let enrichment = ctx.enrichment,
           let gating = enrichment["gating_adjustments"] as? [String: String] {
            var gatingParts: [String] = []
            if let night = gating["night_boost"] { gatingParts.append("night \(night)") }
            if let home = gating["home_mode"] { gatingParts.append("home mode \(home)") }
            if let away = gating["away_mode"] { gatingParts.append("away \(away)") }
            if let pet = gating["pet_dampening"] { gatingParts.append("pet \(pet)") }
            if let chainAdj = gating["chain_pattern"] { gatingParts.append("chain \(chainAdj)") }
            if !gatingParts.isEmpty {
                parts.append(gatingParts.joined(separator: ", "))
            }
        }
        
        // Add chain pattern with reasoning
        if let ch = chain { 
            parts.append("Chain: \(ch.name) (conf \(Int(ch.confidence * 100))%, delta \(String(format: "%+.0f%%", ch.threatDelta * 100)))")
        }
        
        // Add triggered rules with weights from enrichment
        if let enrichment = ctx.enrichment,
           let rules = enrichment["triggered_rules"] as? [[String: Any]] {
            let ruleStrings = rules.prefix(2).compactMap { rule -> String? in
                guard let name = rule["name"] as? String,
                      let weight = rule["weight"] as? Double else { return nil }
                return "\(name.replacingOccurrences(of: "_", with: " ")) (weight \(String(format: "%.1f", weight)))"
            }
            if !ruleStrings.isEmpty {
                parts.append("Rules: \(ruleStrings.joined(separator: ", "))")
            }
        }
        
        // Add presence conflict detection from metadata (critical for reasoning transparency)
        if let meta = ctx.metadata {
            let presenceConflict = (meta["presence_conflict"] as? Bool) ?? false
            let geoMode = (meta["geolocation_mode"] as? String) ?? "unknown"
            if presenceConflict {
                parts.append("presence_conflict (geo: \(geoMode), mode: \(ctx.homeMode))")
            }
            
            // Add multi-zone simultaneity if present
            if let simult = meta["multi_zone_simultaneity"] as? Double, simult > 0.5 {
                parts.append("multi_zone_simultaneity (\(String(format: "%.0f%%", simult * 100)))")
            }
        }

        let confPct = Int(round(fusion.confidence * 100))
        parts.append("confidence \(confPct)%")
        return parts.joined(separator: ", ")
    }

    private static func composeIntent(
        pattern: String,
        chain: EventChainAnalyzer.ChainPattern?,
        motion: MotionAnalyzer.MotionFeatures?,
        homeMode: String,
        severity: Double,
        confidence: Double
    ) -> String {
        if pattern == "glass_break" || pattern == "forced_entry" {
            if severity > 0.6 {
                return "likely intruder or active break-in"
            } else {
                return "possible breakage, confidence low"
            }
        }
        if let ch = chain, ch.name.contains("prowler") {
            return severity > 0.6 ? "possible prowler recon" : "possible prowler recon (low severity)"
        }
        if homeMode == "away" && pattern == "motion" {
            return severity > 0.5 ? "potential interior intrusion" : "inconclusive interior motion"
        }
        return "inconclusive intent"
    }

    private static func composeAction(severity: Double, intent: String) -> String {
        // Reassuring default for low/ambiguous cases
        if severity <= 0.4 && intent.lowercased().contains("inconclusive") {
            return "No action needed at this time."
        }
        if severity > 0.85 {
            return "Recommend contacting authorities immediately and checking live cameras."
        } else if severity > 0.6 {
            return "Recommend reviewing the live feed now."
        } else if severity > 0.3 {
            return "Consider reviewing clips when convenient."
        } else {
            return "No action needed at this time."
        }
    }

    private static func utcHHMM(_ ts: TimeInterval) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let d = Date(timeIntervalSince1970: ts)
        let hour = cal.component(.hour, from: d)
        let minute = cal.component(.minute, from: d)
        return String(format: "%02d:%02d UTC", hour, minute)
    }

    private static func ensureTerminalPunctuation(_ s: String) -> String {
        guard let last = s.trimmingCharacters(in: .whitespacesAndNewlines).last else { return s }
        if [".", "!", "?"].contains(String(last)) { return s }
        return s + "."
    }
}

//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation
import os.log

@available(iOS 15.0, macOS 12.0, *)
public struct ReasoningSwift {
    public struct Result {
        public let assessment: String
        public var confidence: Double
        public let chain: [String]
        public let factors: [String]
        public let recommendations: [String]
        public var riskScore: Double
        public var cotDominant: Bool
        public var cotConfidenceHigh: Bool
        public var rawLogOdds: Double?
        public var fusionNotes: [String]?

        public init(assessment: String, confidence: Double, chain: [String], factors: [String], recommendations: [String], riskScore: Double, cotDominant: Bool = false, cotConfidenceHigh: Bool = false, rawLogOdds: Double? = nil, fusionNotes: [String]? = nil) {
            self.assessment = assessment
            self.confidence = confidence
            self.chain = chain
            self.factors = factors
            self.recommendations = recommendations
            self.riskScore = riskScore
            self.cotDominant = cotDominant
            self.cotConfidenceHigh = cotConfidenceHigh
            self.rawLogOdds = rawLogOdds
            self.fusionNotes = fusionNotes
        }
    }

    private var rules: [Rule] = []

    // MARK: - Public API
    @discardableResult
    public mutating func loadRules() -> Int {
        // For direct compilation, we rely on the fallback rules.
        // The Bundle.module logic is for SPM builds.
        self.rules = [
            Rule(name: "night_motion_suspicious", conditions: ["time_night", "event_motion"], weight: 1.5, score: 0.75, description: nil),
            Rule(name: "door_open_away", conditions: ["away_mode", "event_door"], weight: 2.0, score: 0.9, description: nil)
        ]
        let fallbackCount = self.rules.count
        Logger(subsystem: "com.novinintelligence", category: "rules").info("Using fallback rules for smoke test (\(fallbackCount)).")
        return rules.count
    }

    func reason(request: [String: Any], features: [String: Double]? = nil) -> Result {
        let ruleResult = reasonTraditional(request: request, features: features)
        var cotResult  = cotReasoning(request: request, features: features)

        // 1) If CoT is confident AND far from mid, TRUST IT (no dilution)
        if cotResult.cotConfidenceHigh && cotResult.cotDominant {
            cotResult.fusionNotes = ["CoT-dominant (no blending)"]
            cotResult.confidence = max(cotResult.confidence, 0.9)
            return cotResult
        }

        // 2) Else: reliability-weighted blend (light touch, no 50/50 default)
        let cotW  = 0.75
        let ruleW = 0.25
        let fused = cotResult.riskScore * cotW + ruleResult.riskScore * ruleW
        let conf  = min(0.95, 0.7 * cotResult.confidence + 0.3 * ruleResult.confidence)

        cotResult.riskScore = fused
        cotResult.confidence = conf
        cotResult.fusionNotes = ["Light blend (CoT-led)"]
        return cotResult
    }
    
    // MARK: - Traditional Rule-Based Reasoning (Original)
    private func reasonTraditional(request: [String: Any], features: [String: Double]? = nil) -> Result {
        let matches = applyRules(request: request, features: features)
        let (score, details) = calculateRiskScore(from: matches)
        let assessment = assessmentFor(score: score)
        let recs = recommendationsFor(score: score, matches: matches)
        let chain = buildChain(matches: matches, score: score)
        let overallConfidence = calculateOverallConfidence(matches: matches, features: features)
        return Result(assessment: assessment, confidence: overallConfidence, chain: chain, factors: details, recommendations: recs, riskScore: score)
    }

    // MARK: - Rule evaluation
    private func applyRules(request: [String: Any], features: [String: Double]?) -> [RuleMatch] {
        var results: [RuleMatch] = []
        for r in rules {
            if evaluate(rule: r, request: request, features: features) {
                let conf = calculateRuleConfidence(rule: r, request: request, features: features)
                results.append(RuleMatch(name: r.name, weight: r.weight, score: r.score, confidence: conf))
            }
        }
        return results
    }

    private func evaluate(rule: Rule, request: [String: Any], features: [String: Double]?) -> Bool {
        var matched = 0
        for cond in rule.conditions {
            if evaluateCondition(cond, features: features, request: request) { matched += 1 }
        }
        let ratio = Double(matched) / Double(max(1, rule.conditions.count))
        return ratio >= 0.7
    }

    private func evaluateCondition(_ condition: String, features: [String: Double]?, request: [String: Any]) -> Bool {
        // Temporal
        if condition == "time_night" { return (features?["hour_cos"] ?? 0.0) < -0.5 }
        if condition == "time_day" { return (features?["hour_cos"] ?? 0.0) >= -0.5 }
        if condition == "recent_event" { return (features?["hours_since_last_event"] ?? 1.0) < 0.1 }
        if condition == "unusual_hour" {
            let c = features?["hour_cos"] ?? 0.0
            let s = features?["hour_sin"] ?? 0.0
            let usual = (c > -0.7 && s > -0.7)
            return !usual
        }
        // Event
        if condition.hasPrefix("event_") { return (features?[condition] ?? 0.0) > 0.5 }
        // Spatial
        if condition == "high_crime" { return (features?["crime_rate_24h"] ?? 0.0) > 0.2 }
        if condition == "low_crime" { return (features?["crime_rate_24h"] ?? 0.0) < 0.05 }
        // Behavioral
        if condition == "away_mode" { return (request["home_mode"] as? String) == "away" }
        if condition == "high_risk_user" { return (features?["user_risk_score"] ?? 0.0) > 0.6 }
        if condition == "unusual_activity" { return (features?["activity_consistency"] ?? 0.5) < 0.3 }
        // Sensor
        if condition == "multiple_sensors" { return (features?["sensor_count"] ?? 0.0) > 0.5 }
        if condition == "high_confidence" { return (features?["event_confidence"] ?? 0.0) > 0.7 }
        return true
    }

    // MARK: - Scoring
    private func calculateRiskScore(from matches: [RuleMatch]) -> (score: Double, details: [String]) {
        guard !matches.isEmpty else { return (0.5, ["No rules matched"]) }
        var totalWeight = 0.0
        var weighted = 0.0
        var details: [String] = []
        for m in matches {
            let eScore = m.score * m.confidence
            let eWeight = m.weight * m.confidence
            totalWeight += eWeight
            weighted += eWeight * eScore
            details.append("\(m.name) (conf: \(String(format: "%.0f", m.confidence*100))%)")
        }
        let s = totalWeight > 0 ? (weighted / totalWeight) : 0.5
        return (s, details)
    }

    private func calculateRuleConfidence(rule: Rule, request: [String: Any], features: [String: Double]?) -> Double {
        var c = 0.7
        if let f = features {
            if (f["crime_rate_24h"] ?? 0.0) > 0.3 { c += 0.1 }
            if (f["sensor_count"] ?? 0.0) > 0.7 { c += 0.1 }
            if (f["event_confidence"] ?? 0.0) > 0.8 { c += 0.1 }
            if (request["home_mode"] as? String) == "away" { c += 0.05 }
        }
        return min(1.0, max(0.3, c))
    }

    private func calculateOverallConfidence(matches: [RuleMatch], features: [String: Double]?) -> Double {
        guard !matches.isEmpty else { return 0.5 }
        let avgRuleConf = matches.reduce(0.0) { $0 + $1.confidence } / Double(matches.count)
        let evidenceQuality: Double
        if let f = features, !f.isEmpty {
            let rel = f.filter { $0.key.hasPrefix("event_") || $0.key.hasPrefix("crime_") || $0.key.contains("confidence") }
            if rel.isEmpty { evidenceQuality = 0.5 }
            else {
                let vals = Array(rel.values)
                let mean = vals.reduce(0.0, +) / Double(vals.count)
                let varc = vals.reduce(0.0) { $0 + pow($1 - mean, 2) } / Double(vals.count)
                evidenceQuality = min(1.0, sqrt(max(0, varc)) * 2.0)
            }
        } else { evidenceQuality = 0.5 }
        return min(1.0, (avgRuleConf * 0.6) + (evidenceQuality * 0.4))
    }

    private func assessmentFor(score: Double) -> String {
        switch score {
        case 0.9...1.0: return "CRITICAL"
        case 0.7..<0.9: return "ELEVATED"
        case 0.4..<0.7: return "STANDARD"
        default: return "LOW"
        }
    }

    private func recommendationsFor(score: Double, matches: [RuleMatch]) -> [String] {
        var recs: [String] = []
        switch score {
        case 0.9...1.0:
            recs += ["IMMEDIATE ACTION REQUIRED","Send emergency alert","Activate all cameras"]
        case 0.7..<0.9:
            recs += ["HIGH PRIORITY ALERT","Notify homeowner","Review camera footage"]
        case 0.4..<0.7:
            recs += ["MONITORING ACTIVE","Continue surveillance"]
        default:
            recs += ["Normal operation","Baseline monitoring"]
        }
        return recs
    }

    private func buildChain(matches: [RuleMatch], score: Double) -> [String] {
        var chain: [String] = []
        chain.append("Rule Engine Analysis:")
        chain.append("• Evaluated \(rules.count) rules")
        chain.append("• \(matches.count) rules activated")
        chain.append("Risk calculation: weighted average = \(String(format: "%.3f", score))")
        chain.append("Assessment: \(assessmentFor(score: score))")
        return chain
    }

    // MARK: - Evidence Term for Log-Odds
    private struct EvidenceTerm { 
        let name: String
        let lo: Double
        let note: String 
    }
    
    @inline(__always) private func logit(_ p: Double) -> Double {
        let e = 1e-6
        let c = min(max(p, e), 1 - e)
        return log(c/(1-c))
    }
    
    @inline(__always) private func sigmoid(_ x: Double) -> Double { 
        1.0 / (1.0 + exp(-x)) 
    }
    
    private func isNight(_ hour: Int) -> Bool { 
        hour >= 22 || hour < 6 
    }
    
    private func isDeliveryWindow(_ hour: Int, start: Int = 12, end: Int = 17) -> Bool {
        (start <= end) ? (hour >= start && hour < end) : (hour >= start || hour < end)
    }
    
    // MARK: - CoT Reasoning (log-odds + presence + delivery window + reliability)
    private func cotReasoning(request: [String: Any], features: [String: Double]?) -> Result {
        // 1) Inputs
        let hour = Int(features?["hour"] ?? 12.0)
        let metadata = request["metadata"] as? [String: Any] ?? [:]
        let mode = ((request["home_mode"] as? String) ?? (metadata["home_mode"] as? String) ?? "home").lowercased()

        var eventType = (
            (request["type"] as? String) ??
            (request["event_type"] as? String) ??
            (request["eventType"] as? String) ??
            (metadata["type"] as? String) ??
            (metadata["event_type"] as? String) ??
            "unknown"
        ).lowercased()

        // Fallback: infer event type from feature flags if not explicitly provided
        if eventType == "unknown", let feats = features {
            let featureToEvent: [(String, String)] = [
                ("event_glassbreak", "glassbreak"),
                ("event_door", "contactopen"),
                ("event_window", "contactopen"),
                ("event_motion", "motion"),
                ("event_face", "face"),
                ("event_pet", "pet"),
                ("event_doorbell", "doorbell"),
                ("event_sound", "sound")
            ]
            if let match = featureToEvent.first(where: { feats[$0.0, default: 0.0] > 0.5 }) {
                eventType = match.1
            }
        }

        let dwell = features?["event_duration"] ?? 0.0
        let occl  = features?["occlusion_ratio"] ?? 0.0
        let personaReliability = max(0.5, min(2.0, (features?["personaReliability"] ?? 1.0)))
        let knownCourier = (request["isKnownCourier"] as? Bool) ?? (metadata["isKnownCourier"] as? Bool) ?? false
        
        #if DEBUG
        Logger(subsystem: "com.novinintelligence", category: "cot").debug("CoT: hour=\(hour), mode=\(mode), eventType=\(eventType)")
        #endif

        // 2) Prior (low) + presence adjustment + small night bump
        var priorP = 0.12
        switch mode {
        case "home": priorP = 0.08
        case "away": priorP = 0.16
        case "sleep": priorP = 0.18
        case "vacation": priorP = 0.22
        default: break
        }
        var lo = logit(priorP)
        var terms: [EvidenceTerm] = [EvidenceTerm(name: "prior", lo: lo, note: "Baseline prior \(String(format:"%.2f",priorP))")]

        if isNight(hour) {
            let bump = logit(0.15) - logit(priorP)
            lo += bump
            terms.append(EvidenceTerm(name: "night", lo: bump, note: "Nighttime context"))
        }

        // 3) Evidence by event type (using likelihood ratios)
        func add(_ name: String, _ threatProb: Double, _ safeProb: Double, _ note: String) {
            let lr = log(threatProb / max(0.01, safeProb))  // log likelihood ratio
            terms.append(EvidenceTerm(name: name, lo: lr, note: note))
            lo += lr
        }

        switch eventType {
        case "glassbreak":
            add("glassbreak", 0.95, 0.05, "Glassbreak: strong forced-entry indicator")
        case "doorbell", "doorbell_chime":
            if isDeliveryWindow(hour) || knownCourier {
                add("doorbell_delivery", 0.07, 0.93, "Doorbell in delivery window lowers risk")
            } else {
                add("doorbell_offwindow", 0.14, 0.86, "Doorbell outside delivery window: slight raise")
            }
        case "motion":
            let threatP = dwell > 20 ? 0.18 : 0.13
            add("motion", threatP, 1.0 - threatP, "Motion; dwell \(Int(dwell))s")
        case "contactopen", "door", "window":
            let threatP = (isNight(hour) || mode != "home") ? 0.35 : 0.20
            add("contactOpen", threatP, 1.0 - threatP, "Contact open; mode/time sensitive")
        case "contactclose":
            add("contactClose", 0.10, 0.90, "Close often benign")
        case "pet":
            add("pet", 0.10, 0.90, "Pet motion: false positive filter")
        default:
            add("unknown", 0.13, 0.87, "Unclassified event")
        }

        // 4) Sequence oddity (linger, occlusion)
        if dwell > 30 || occl > 0.5 {
            add("sequence_oddity", 0.28, 0.72, "Linger/occlusion unusual")
        }

        // 4b) Event sequence reasoning (uses full events if provided)
        if let rawEvents = request["events"] as? [[String: Any]], !rawEvents.isEmpty {
            // Sort by timestamp and extract simple tuples (name, ts, location)
            let events: [(name: String, ts: Double, loc: String)] = rawEvents.compactMap { e in
                let ts = (e["timestamp"] as? Double) ?? 0
                let name = ((e["type"] as? String) ?? (e["event_type"] as? String) ?? (e["eventType"] as? String) ?? "").lowercased()
                let loc = ((e["location"] as? String) ?? ((e["metadata"] as? [String: Any])?["location"] as? String) ?? "").lowercased()
                return (name: name, ts: ts, loc: loc)
            }.sorted { $0.ts < $1.ts }

            // Distinct zones for prowler detection
            let distinctZones = Set(events.map { $0.loc }.filter { !$0.isEmpty }).count

            // Forced-entry pattern: repeated door/window/contact events in quick succession (<=10s gaps)
            var lastDoorTs: Double? = nil
            var rapidDoorCount = 0
            for e in events {
                let name = e.name
                let isDoorish = name.contains("door") || name.contains("window") || name.contains("contact")
                if isDoorish {
                    if let last = lastDoorTs, (e.ts - last) <= 10 { rapidDoorCount += 1 } else { rapidDoorCount = max(rapidDoorCount, 1) }
                    lastDoorTs = e.ts
                }
            }
            if rapidDoorCount >= 3 {
                add("forced_entry_sequence", 0.75, 0.25, "Repeated door/window in short interval (possible forced entry)")
            }

            // Entry sequence: Motion → Door → Motion within ~2 minutes
            var startTs: Double? = nil
            var sawMotion = false
            var sawDoor = false
            for e in events {
                if startTs == nil, e.name.contains("motion") {
                    startTs = e.ts; sawMotion = true; continue
                }
                if let st = startTs, e.ts - st <= 120 {
                    if e.name.contains("door") || e.name.contains("window") || e.name.contains("contact") { sawDoor = true; continue }
                    if e.name.contains("motion") && sawMotion && sawDoor {
                        add("entry_sequence_mdm", 0.65, 0.35, "Motion→Door→Motion sequence detected")
                        break
                    }
                }
            }

            // Prowler: activity across 3+ zones (night or away increases weight)
            if distinctZones >= 3 {
                let baseThreat = (mode != "home" || isNight(hour)) ? 0.70 : 0.60
                add("prowler_multizone", baseThreat, 1.0 - baseThreat, "Activity across \(distinctZones) zones")
            }

            // Interior breach while away: interior location + door/window/contact
            if mode == "away" {
                let interiorKeywords = ["living", "hall", "kitchen", "bed", "office"]
                let interiorDoor = events.contains { e in
                    let isDoorish = e.name.contains("door") || e.name.contains("window") || e.name.contains("contact")
                    return isDoorish && interiorKeywords.contains(where: { e.loc.contains($0) })
                }
                if interiorDoor { add("interior_breach_away", 0.80, 0.20, "Interior door/window while away") }
            }
        }

        // 5) Reliability scaling on *post-prior* terms only
        let priorSum = terms.filter { $0.name == "prior" || $0.name == "night" }.map(\.lo).reduce(0,+)
        let postPrior = lo - priorSum
        lo = priorSum + postPrior * personaReliability

        // 6) Output
        let p = sigmoid(lo)
        let top = terms.sorted { abs($0.lo) > abs($1.lo) }.prefix(3).map { "• \($0.note)" }
        let level: String
        switch p {
        case ..<0.12: level = "CALM"
        case ..<0.25: level = "UNEASE"
        case ..<0.45: level = "CONCERN"
        case ..<0.70: level = "SUSPICION"
        default:      level = "URGENCY"
        }
        
        let cotConf = (eventType == "glassbreak" ? 0.95 : 0.80)
        let isDominant = (p > 0.70 || p < 0.20)  // Lowered from 0.80 to catch glassbreak
        let isConfident = (eventType == "glassbreak") || p > 0.70

        return Result(
            assessment: level,
            confidence: max(0.5, min(0.99, cotConf)),
            chain: top,
            factors: [],
            recommendations: recommendationsFor(score: p, matches: []),
            riskScore: p,
            cotDominant: isDominant,
            cotConfidenceHigh: isConfident,
            rawLogOdds: lo
        )
    }
    
    // MARK: - Types
    private struct Rule { let name: String; let conditions: [String]; let weight: Double; let score: Double; let description: String? }
    private struct RuleMatch { let name: String; let weight: Double; let score: Double; let confidence: Double }
    private struct ThoughtStep {
        let observation: String
        let inference: String
        let confidence: Double
        let nextQuery: String?
    }
}

// Legacy pattern types removed in math+rules refactor

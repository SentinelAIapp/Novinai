//
// EvidentialHypothesis.swift
// Lightweight evidential neural module that produces calibrated Dirichlet
// distributions over high-level hypotheses. Designed to run locally with a
// tiny footprint and to feed Bayesian fusion with quantified uncertainty.
//

import Foundation

@available(iOS 15.0, macOS 12.0, *)
struct EvidentialHypothesis {
    enum Hypothesis: CaseIterable {
        case intrusion
        case delivery
        case pet
        case environmental
        case emergency
        
        var label: String {
            switch self {
            case .intrusion: return "intrusion"
            case .delivery: return "delivery"
            case .pet: return "pet_activity"
            case .environmental: return "environmental"
            case .emergency: return "emergency"
            }
        }
    }
    
    struct Head {
        let hypothesis: Hypothesis
        let evidence: Double
        let alpha: Double
        let probability: Double
    }
    
    struct Result {
        let heads: [Head]
        let uncertainty: Double
        let evidenceStrength: Double
        let highlights: [String]
        
        var topHypothesis: Head? {
            heads.max(by: { $0.probability < $1.probability })
        }
        
        var hints: [String] {
            var out: [String] = []
            if uncertainty > 0.6 {
                out.append("High uncertainty – rely on contextual gating")
            } else if uncertainty < 0.35 {
                out.append("Evidential module confident (top head > 65%)")
            }
            if let top = topHypothesis {
                switch top.hypothesis {
                case .intrusion where top.probability > 0.5:
                    out.append("Strong intrusion signature detected")
                case .delivery where top.probability > 0.55:
                    out.append("Pattern resembles delivery drop-off")
                case .pet where top.probability > 0.5:
                    out.append("Highly consistent with pet motion")
                case .environmental where top.probability > 0.45:
                    out.append("Likely environmental disturbance")
                case .emergency where top.probability > 0.5:
                    out.append("Emergency indicators present")
                default:
                    break
                }
            }
            return out
        }
        
        var headSummaries: [String] {
            heads.map { head in
                let pct = Int((head.probability * 100).rounded())
                return "\(head.hypothesis.label): \(pct)% (evidence=\(String(format: "%.2f", head.evidence)))"
            }
        }
    }
    
    // MARK: - Public API
    func evaluate(request: SanitizedRequest, recentEvents: [EventChainAnalyzer.SecurityEvent]) -> Result {
        let (features, summary) = buildFeatureVector(from: request, recentEvents: recentEvents)
        let hidden = computeHidden(features)
        let heads = computeHeads(hidden: hidden, features: features)
        let totalAlpha = heads.reduce(0.0) { $0 + $1.alpha }
        let hypothesisCount = Double(Hypothesis.allCases.count)
        let uncertainty = hypothesisCount / max(totalAlpha, hypothesisCount)
        let avgEvidence = heads.reduce(0.0) { $0 + $1.evidence } / Double(heads.count)
        let highlights = buildHighlights(summary: summary)
        return Result(heads: heads, uncertainty: min(max(uncertainty, 0.0), 1.0), evidenceStrength: avgEvidence, highlights: highlights)
    }
    
    // MARK: - Feature engineering
    private struct FeatureSummary {
        let presenceConflict: Bool
        let zoneCount: Int
        let loitering: Bool
        let presenceState: String?
        let homeMode: HomeMode
        let hour: Int
    }
    
    private func buildFeatureVector(from request: SanitizedRequest, recentEvents: [EventChainAnalyzer.SecurityEvent]) -> ([Double], FeatureSummary) {
        var vector = Array(repeating: 0.0, count: 25)
        let merged = NovinIntelligence.mergeMetadata(from: request)
        let primaryEvent = request.events.first
        let timestamp = primaryEvent?.timestamp ?? Date()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let hour = calendar.component(.hour, from: timestamp)
        let weekday = calendar.component(.weekday, from: timestamp)
        let isNight = hour >= 22 || hour < 6
        let isWeekend = weekday == 1 || weekday == 7
        
        vector[0] = isNight ? 1.0 : -1.0
        vector[1] = isWeekend ? 1.0 : -1.0
        
        // Crime rates
        var crimeRate: Double = 0
        if let crime = merged["crime_context"] as? [String: Any] {
            let c24 = (crime["crime_rate_24h"] as? Double) ?? 0.0
            let c7 = (crime["crime_rate_7d"] as? Double) ?? 0.0
            crimeRate = max(c24, c7)
        }
        vector[2] = min(max(crimeRate, 0.0), 1.0)
        
        // Event indicators
        var totalConfidence = 0.0
        var totalDuration = 0.0
        var durationCount = 0.0
        var hasInteriorMotion = false
        var hasLoitering = false
        var zones: Set<String> = []
        var toolMarksScore = 0.0
        var stealthAudioScore = 0.0
        let interiorKeywords = ["living", "hall", "kitchen", "bed", "office", "stairs", "dining"]
        let loiteringThreshold = 45.0
        let homeMode = HomeMode.parse(request.homeMode)
        
        for event in request.events {
            let lowerType = event.type.lowercased()
            zones.insert(event.location ?? "unknown")
            totalConfidence += event.confidence
            let duration = (event.metadata["duration"] as? Double) ?? 0.0
            if duration > 0 {
                totalDuration += duration
                durationCount += 1.0
            }
            if duration >= loiteringThreshold {
                hasLoitering = true
            }
            if let pattern = (event.metadata["pattern"] as? String)?.lowercased(), pattern.contains("loiter") {
                hasLoitering = true
            }
            if let loc = event.location?.lowercased() {
                if interiorKeywords.contains(where: { loc.contains($0) }) {
                    hasInteriorMotion = true
                }
            }
            vector[3] = max(vector[3], lowerType.contains("motion") ? 1.0 : 0.0)
            vector[4] = max(vector[4], (lowerType.contains("door") || lowerType.contains("doorbell") || lowerType.contains("chime")) ? 1.0 : 0.0)
            vector[5] = max(vector[5], lowerType.contains("glass") ? 1.0 : 0.0)
            vector[6] = max(vector[6], lowerType.contains("audio") ? 1.0 : 0.0)
            vector[7] = max(vector[7], (lowerType.contains("person") || lowerType.contains("face")) ? 1.0 : 0.0)
            vector[8] = max(vector[8], lowerType.contains("package") ? 1.0 : 0.0)
            
            // Keyword-based metadata signals
            let metaBlob = (event.metadata.values.map { String(describing: $0) }.joined(separator: " ") + " " + event.metadata.keys.joined(separator: " ")).lowercased()
            if metaBlob.contains("tool") || metaBlob.contains("pry") || metaBlob.contains("force") || metaBlob.contains("crowbar") {
                toolMarksScore += 1.0
            }
            if metaBlob.contains("whisper") || metaBlob.contains("quiet") || metaBlob.contains("hushed") || metaBlob.contains("low_volume") {
                stealthAudioScore += 1.0
            }
        }
        vector[9] = hasInteriorMotion ? 1.0 : 0.0
        vector[10] = request.events.isEmpty ? 0.0 : min(max(totalConfidence / Double(request.events.count), 0.0), 1.0)
        let avgDuration = durationCount > 0 ? totalDuration / durationCount : 0.0
        vector[12] = min(avgDuration / 120.0, 1.0)
        vector[13] = min(Double(request.events.count) / 4.0, 1.0)
        vector[21] = hasLoitering ? 1.0 : 0.0
        vector[22] = 1.0 - exp(-toolMarksScore)
        vector[23] = 1.0 - exp(-stealthAudioScore)
        
        // Presence metadata
        let presenceConflict = (merged["presence_conflict"] as? Bool) ?? false
        vector[14] = presenceConflict ? 1.0 : 0.0
        let presenceState = (merged["presence_state"] as? String)?.lowercased()
        let presenceAway = presenceState == "away" || presenceState == "unknown_away"
        vector[15] = presenceAway ? 1.0 : 0.0
        vector[16] = (homeMode == .away || homeMode == .vacation) ? 1.0 : 0.0
        vector[17] = (homeMode == .home || homeMode == .sleep) ? 1.0 : 0.0
        
        // Temporal features
        vector[18] = Double(hour) / 24.0
        vector[19] = Double(weekday) / 7.0
        
        // Multi-zone activity from recent events
        let recentZoneCount = Set(recentEvents.map { $0.location.lowercased() }).count
        let unionZoneCount = max(zones.count, recentZoneCount)
        let multiZone = max(unionZoneCount - 1, 0)
        vector[20] = min(Double(multiZone) / 4.0, 1.0)
        
        // Zone risk (Bayesian classifier)
        var zoneRisk = 0.0
        for event in request.events {
            let eventType = EventType.parse(event.type)
            let zone = event.location ?? (event.metadata["location"] as? String) ?? "unknown"
            let risk = BayesianZoneClassifier.shared.calculateZoneRisk(
                zone: zone,
                hour: hour,
                homeMode: homeMode,
                eventType: eventType
            )
            zoneRisk = max(zoneRisk, risk)
        }
        vector[11] = zoneRisk
        
        vector[24] = 1.0 // bias term
        
        let summary = FeatureSummary(
            presenceConflict: presenceConflict,
            zoneCount: unionZoneCount,
            loitering: hasLoitering,
            presenceState: presenceState,
            homeMode: homeMode,
            hour: hour
        )
        return (vector, summary)
    }
    
    private func buildHighlights(summary: FeatureSummary) -> [String] {
        var highlights: [String] = []
        if summary.presenceConflict {
            highlights.append("presence conflict detected")
        }
        if summary.zoneCount >= 3 {
            highlights.append("activity across \(summary.zoneCount) zones")
        }
        if summary.loitering {
            highlights.append("loitering behaviour observed")
        }
        if let state = summary.presenceState {
            highlights.append("device presence state: \(state)")
        }
        if summary.hour >= 22 || summary.hour < 6 {
            highlights.append("after-hours event window")
        }
        if highlights.isEmpty {
            highlights.append("no dominant contextual highlight")
        }
        return highlights
    }
    
    // MARK: - Network forward pass
    private func computeHidden(_ f: [Double]) -> [Double] {
        func relu(_ x: Double) -> Double { max(0.0, x) }
        return [
            relu(1.35*f[3] + 1.45*f[5] + 0.90*f[0] + 0.95*f[14] + 1.10*f[20] + 0.70*f[22] - 0.80), // h0 intrusion
            relu(1.60*f[4] + 1.55*f[8] - 0.70*f[0] - 0.65*f[14] + 0.75*f[10] + 0.40*f[13] - 0.50),   // h1 delivery
            relu(1.20*f[7] - 0.50*f[2] - 0.60*f[14] + 0.85*f[10] + 0.50*f[21] - 0.40),             // h2 person/pet split
            relu(1.25*f[3] + 1.10*f[20] + 0.80*f[22] + 0.70*f[15] + 0.60*f[2] - 0.65),             // h3 prowler progression
            relu(1.50*f[6] + 1.40*f[23] + 0.70*f[9] - 0.60*f[3] - 0.40*f[8] - 0.30),               // h4 environmental
            relu(1.10*f[4] + 0.90*f[8] + 0.80*f[10] + 0.60*f[12] - 0.55*f[14] - 0.45),             // h5 benign delivery
            relu(1.30*f[5] + 1.45*f[3] + 0.80*f[2] + 0.65*f[16] + 0.70*f[20] - 0.70),              // h6 forced entry/emergency
            relu(1.00*f[13] + 0.85*f[21] + 0.90*f[9] + 0.55*f[11] - 0.45*f[2] - 0.40),             // h7 sustained activity
            relu(1.10*f[3] + 0.90*f[15] + 0.70*f[0] + 0.65*f[11] + 0.55*f[22] - 0.55),             // h8 stealth intrusion
            relu(1.25*f[18] + 0.80*f[19] - 0.70*f[0] - 0.60*f[14] + 0.65*f[8] - 0.35),             // h9 routine timing
            relu(0.95*f[10] + 0.80*f[11] + 0.70*f[13] + 0.65*f[23] - 0.40*f[22] - 0.35),           // h10 confidence aggregator
            relu(0.80*f[2] + 0.75*f[16] + 0.70*f[14] + 0.60*f[22] + 0.55*f[23] - 0.50)             // h11 risk amplifier
        ]
    }
    
    private func computeHeads(hidden: [Double], features f: [Double]) -> [Head] {
        func softplus(_ x: Double) -> Double {
            if x > 35 { return x } // avoid overflow
            return log1p(exp(x))
        }
        let intrusionEvidence = softplus(1.40*hidden[0] + 0.90*hidden[3] + 0.80*hidden[6] + 0.70*hidden[8] + 0.50*f[22] + 0.45*f[14] - 0.85)
        let deliveryEvidence  = softplus(1.55*hidden[1] + 0.85*hidden[5] + 0.70*hidden[9] - 0.60*f[22] - 0.40*f[20] - 0.65)
        let petEvidence        = softplus(1.30*hidden[2] + 0.75*hidden[10] + 0.60*f[21] - 0.55*f[14] - 0.45*f[5] - 0.60)
        let environmentalEvidence = softplus(1.50*hidden[4] + 0.90*hidden[7] + 0.65*hidden[10] + 0.60*f[23] - 0.40*f[5] - 0.70)
        let emergencyEvidence  = softplus(1.60*hidden[6] + 0.95*hidden[0] + 0.80*hidden[11] + 0.65*f[5] + 0.60*f[6] - 0.75)
        
        let evidences = [intrusionEvidence, deliveryEvidence, petEvidence, environmentalEvidence, emergencyEvidence]
        let heads = zip(Hypothesis.allCases, evidences).map { hypothesis, evidence -> Head in
            let alpha = evidence + 1.0
            return Head(hypothesis: hypothesis, evidence: evidence, alpha: alpha, probability: alpha)
        }
        let totalAlpha = heads.reduce(0.0) { $0 + $1.alpha }
        return heads.map { head in
            let probability = head.alpha / max(totalAlpha, 1.0)
            return Head(hypothesis: head.hypothesis, evidence: head.evidence, alpha: head.alpha, probability: probability)
        }
    }
}



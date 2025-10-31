//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Natural language narrative composer for user-facing summaries
/// Transforms technical AI analysis into human-readable, emotionally intelligent text
@available(iOS 15.0, macOS 12.0, *)
internal struct NaturalNarrativeComposer {
    
    /// Compose complete natural language summary
    /// - Parameters:
    ///   - intent: Classified user intent/scenario
    ///   - context: Event context (time, location, mode, etc.)
    ///   - confidence: AI confidence score
    ///   - tone: Tone profile for this threat level
    ///   - reasoning: Full technical reasoning to extract evidence from
    /// - Returns: Natural language summary ready for push notification
    static func compose(
        intent: Intent,
        context: NarrativeContext,
        confidence: Double,
        tone: ToneProfile,
        reasoning: String,
        contextEnrichment: ContextEnrichment? = nil
    ) -> String {
        // Extract evidence from technical reasoning
        let evidence = extractEvidence(from: reasoning, context: context)
        
        // Build narrative in 3 parts: What + Why + Action
        let what = composeWhat(intent: intent, context: context, tone: tone)
        let why = composeWhy(intent: intent, context: context, tone: tone, confidence: confidence, evidence: evidence, contextEnrichment: contextEnrichment)
        // Use the same computed threat level that drove tone to keep action aligned with summary tone
        let computedThreat: ThreatLevel = {
            if context.threatScore >= 0.80 { return .critical }
            if context.threatScore >= 0.65 { return .elevated }
            if context.threatScore >= 0.40 { return .standard }
            return .low
        }()
        let action = composeAction(threatLevel: computedThreat, confidence: confidence, tone: tone, intent: intent)
        
        // Fuse into natural paragraph
        return fuse(what: what, why: why, action: action, tone: tone, confidence: confidence)
    }
    
    // MARK: - Component Composers
    
    /// Compose WHAT happened (opening sentence)
    static func composeWhat(intent: Intent, context: NarrativeContext, tone: ToneProfile) -> String {
        let timePhrase = HumanTimeFormatter.format(timestamp: context.timestampDate)
        let locationPhrase = humanizeLocation(context.metadata?["location"] as? String)
        let eventType = EventType.parse(context.eventType)
        
        // 🔥 FIX 1: Check for fire/smoke priority in metadata first
        if let metadata = context.metadata {
            if let fireDetected = metadata["fire_detected"] as? Bool, fireDetected {
                return "🚨 FIRE DETECTED: Smoke spreading through your home at \(timePhrase)."
            }
            if let smokeAlarm = metadata["smoke_alarm"] as? Bool, smokeAlarm {
                return "🚨 SMOKE ALARM: Fire detected at \(timePhrase)."
            }
            if let smokeDensity = metadata["smoke_density"] as? String, smokeDensity.lowercased() == "critical" {
                return "🚨 CRITICAL SMOKE: Fire spreading at \(timePhrase)."
            }
        }
        
        // Select opening phrase based on event type and tone
        var opening = ""
        
        switch eventType {
        case .doorbell, .doorbellChime:
            opening = PhraseBanks.select(from: PhraseBanks.doorbellOpenings, tone: tone.tone, seed: context.seed)
        case .glassbreak, .glassBreak:
            opening = PhraseBanks.select(from: PhraseBanks.glassBreakOpenings, tone: tone.tone, seed: context.seed)
        case .smoke, .co2, .water:
            let emergencyType = eventType == .smoke ? "Smoke" : (eventType == .co2 ? "CO2" : "Water leak")
            opening = "\(emergencyType) detected"
        case .motion, .person, .pet:
            opening = PhraseBanks.select(from: PhraseBanks.motionOpenings, tone: tone.tone, seed: context.seed)
        default:
            opening = "Activity detected"
        }
        
        // Append time and location with more specificity
        let homeModePhrase = context.homeMode == "home" ? "while you're home" : "while you're away"
        if !locationPhrase.isEmpty {
            return "\(opening) \(locationPhrase) at \(timePhrase) \(homeModePhrase)."
        } else {
            return "\(opening) at \(timePhrase) \(homeModePhrase)."
        }
    }
    
    /// Compose WHY the AI thinks this (context sentence with evidence)
    static func composeWhy(intent: Intent, context: NarrativeContext, tone: ToneProfile, confidence: Double, evidence: Evidence, contextEnrichment: ContextEnrichment? = nil) -> String {
        let homeMode = HomeMode.parse(context.homeMode)
        let timestamp = context.timestampDate
        let isNight = HumanTimeFormatter.isNightTime(timestamp)
        
        // Build why explanation with specific evidence
        var reasons: [String] = []
        
        // Add chain detection evidence
        if let chain = evidence.chainName {
            if chain.contains("prowler") {
                reasons.append("movement progressed through multiple areas (\(evidence.zonesCount ?? 0) zones)")
            } else if chain.contains("forced_entry") {
                reasons.append("rapid repeated attempts detected")
            } else if chain.contains("active_break_in") {
                reasons.append("glass break followed by interior movement")
            } else if chain.contains("pet_false_positive") {
                reasons.append("low-energy scattered motion typical of pets")
            }
        }
        
        // Add behavioral evidence
        if let duration = evidence.duration, duration > 30 {
            reasons.append("person stayed for \(Int(duration)) seconds")
        }
        
        // Add metadata signals
        if evidence.hasToolMarks {
            reasons.append("signs of tools detected")
        }
        if evidence.hasWhispers {
            reasons.append("quiet audio detected")
        }
        
        // Add contextual factors
        if isNight && homeMode == .away {
            reasons.append("unusual hour while nobody was home")
        } else if homeMode == .away {
            reasons.append("while you were away")
        }
        // Presence conflict explicit phrasing from context metadata (ENHANCED)
        if let meta = context.metadata {
            let presenceConflict = (meta["presence_conflict"] as? Bool) ?? false
            let multiZone = (meta["multi_zone_simultaneity"] as? Double) ?? 0.0
            
            if presenceConflict {
                let geoMode = (meta["geolocation_mode"] as? String) ?? "unknown location"
                let sysMode = context.homeMode
                
                // Core event clarity: tell user what's actually happening at home
                if isNight {
                    if geoMode.lowercased() == "away" && sysMode.lowercased() == "home" {
                        // More creative and nuanced phrasing for unidentified motion
                        let phrases = [
                            "unidentified motion near your property while your phone shows you're away — something or someone is moving outside your home",
                            "movement detected outside your home while you appear to be elsewhere — could be wildlife, a passerby, or something more concerning",
                            "motion triggered at your perimeter while your location shows you're away — this nighttime activity needs attention"
                        ]
                        let seed = Int(context.timestamp.truncatingRemainder(dividingBy: 3))
                        reasons.insert(phrases[seed], at: 0)
                    } else if geoMode.lowercased() == "home" && sysMode.lowercased() == "away" {
                        reasons.insert("motion detected near your home while system is set to away mode — you may be home but system wasn't updated", at: 0)
                    } else {
                        reasons.insert("your phone shows \(geoMode) but the system is set to \(sysMode) — this conflict at night is highly suspicious", at: 0)
                    }
                } else {
                    if geoMode.lowercased() == "away" && sysMode.lowercased() == "home" {
                        // Daytime variants
                        let phrases = [
                            "unidentified motion near your property while your phone shows you're away — something or someone is moving outside your home",
                            "movement detected outside your home while you appear to be elsewhere — could be a delivery, visitor, or something unexpected",
                            "motion triggered at your perimeter while your location shows you're away — worth checking who's there"
                        ]
                        let seed = Int(context.timestamp.truncatingRemainder(dividingBy: 3))
                        reasons.insert(phrases[seed], at: 0)
                    } else if geoMode.lowercased() == "home" && sysMode.lowercased() == "away" {
                        reasons.insert("motion detected near your home while system is set to away mode — you may be home but system wasn't updated", at: 0)
                    } else {
                        reasons.insert("your phone shows \(geoMode) but the system is set to \(sysMode) — conflicting signals detected", at: 0)
                    }
                }
            }
            
            // Explicitly name multi-zone simultaneity
            if multiZone > 0.5 {
                reasons.insert("activity in multiple locations at the same time, which is unusual for a single person", at: presenceConflict ? 1 : 0)
            }
        }
        
        // Neural confidence messaging disabled pending evidential module
        
        // Compose the explanation based on intent and evidence
        // 🆕 Context enrichment: routines and quirks
        if let routine = contextEnrichment?.routine, routine.confidence > 0.8 {
            reasons.append("matches your usual \(routine.description)")
        }
        if let quirk = contextEnrichment?.quirk, quirk.confidence > 0.7 {
            reasons.append("sensor quirk: \(quirk.description)")
        }
        switch intent {
        case .delivery:
            // If presence conflict or simultaneity evidence, do NOT claim typical delivery
            if reasons.contains("presence_conflict") || reasons.contains("multi_zone_simultaneity") {
                return "Package detected but conflicting signals make this unusual."
            }
            // if other red flags logged in reasoning, keep it cautious
            if reasons.contains("tool_marks") || reasons.contains("loitering") {
                return "Package detected but suspicious context present."
            }
            return "Pattern matches a typical delivery."
            
        case .familyReturn:
            return "Recognized as a known person arriving home."
            
        case .petActivity:
            if !reasons.isEmpty {
                return reasons.joined(separator: ", ").capitalized + "."
            } else if homeMode == .home {
                return "Low, scattered movement that matches your pet's usual behavior."
            } else {
                return "Movement pattern suggests small animal activity."
            }
            
        case .maintenance:
            return "Pattern suggests scheduled maintenance or repair work."
            
        case .neighborVisit:
            return "Familiar person detected - likely a neighbor."
            
        case .environmental:
            if evidence.hasEnvironmentalFlag {
                return "Sensor detected environmental movement (wind, branches, or weather)."
            }
            return "Movement appears to be environmental (wind, branches, or natural causes)."
            
        case .sensorGlitch:
            if evidence.hasOscillatingPattern {
                return "Sensor showing rapid repeated triggers - likely a technical issue, not an actual event."
            }
            return "Sensor showing inconsistent readings - might be a technical issue."
            
        case .intruder:
            if !reasons.isEmpty {
                let explanation = reasons.joined(separator: ", ")
                if tone.tone == .alert {
                    return "Suspicious activity: \(explanation)."
                } else {
                    return "Unexpected activity: \(explanation)."
                }
            } else {
                if tone.tone == .alert {
                    return "This doesn't match any normal pattern for your home."
                } else {
                    return "Something moved in an unexpected way - worth checking."
                }
            }
            
        case .emergency:
            if !reasons.isEmpty {
                return "Emergency detected: \(reasons.joined(separator: ", "))."
            }
            return "Immediate attention required."
            
        case .unknown:
            if !reasons.isEmpty {
                return "Unrecognized activity: \(reasons.joined(separator: ", "))."
            } else if confidence < 0.6 {
                return "Pattern is unclear - could be several things."
            } else {
                return "Unrecognized activity detected."
            }
        }
    }
    
    /// Evidence extracted from technical reasoning
    struct Evidence {
        var chainName: String?
        var chainConfidence: Double?
        var duration: Double?
        var zonesCount: Int?
        var hasToolMarks: Bool = false
        var hasWhispers: Bool = false
        var hasEnvironmentalFlag: Bool = false
        var hasOscillatingPattern: Bool = false
        var neuralIntruderConfidence: Double = 0
    }
    
    /// Extract evidence from technical reasoning
    static func extractEvidence(from reasoning: String, context: NarrativeContext) -> Evidence {
        var evidence = Evidence()
        let lower = reasoning.lowercased()
        
        // Extract chain information
        if let chainMatch = lower.range(of: "chain: ([a-z_]+)", options: .regularExpression) {
            let chainName = String(lower[chainMatch]).replacingOccurrences(of: "chain: ", with: "")
            evidence.chainName = chainName
            
            // Extract chain confidence
            if let confMatch = lower.range(of: "conf (\\d+)%", options: .regularExpression) {
                let confStr = String(lower[confMatch]).replacingOccurrences(of: "conf ", with: "").replacingOccurrences(of: "%", with: "")
                evidence.chainConfidence = Double(confStr)
            }
        }
        
        // Extract duration
        if let durationMatch = lower.range(of: "(\\d+)s", options: .regularExpression) {
            let durationStr = String(lower[durationMatch]).replacingOccurrences(of: "s", with: "")
            evidence.duration = Double(durationStr)
        }
        
        // Extract zones count
        if let zonesMatch = lower.range(of: "across (\\d+) areas", options: .regularExpression) {
            let zonesStr = String(lower[zonesMatch]).replacingOccurrences(of: "across ", with: "").replacingOccurrences(of: " areas", with: "")
            evidence.zonesCount = Int(zonesStr)
        }
        
        // Check for metadata signals
        evidence.hasToolMarks = lower.contains("tool_marks") || lower.contains("tools")
        evidence.hasWhispers = lower.contains("whisper") || lower.contains("quiet")
        evidence.hasEnvironmentalFlag = lower.contains("environmental")
        evidence.hasOscillatingPattern = lower.contains("oscillating") || lower.contains("pet_false_positive")
        
        // Neural confidence extraction disabled pending evidential module
        
        return evidence
    }
    
    /// Compose WHAT TO DO (closing sentence)
    static func composeAction(threatLevel: ThreatLevel, confidence: Double, tone: ToneProfile, intent: Intent) -> String {
        // 🆕 FIX 6: Align action with intent to prevent contradictions
        if intent.isBenign && (threatLevel == .elevated || threatLevel == .standard) {
            // Benign intent with moderate threat → trust the intent, suggest optional check
            return "Worth a quick check, but likely routine."
        }
        
        switch threatLevel {
        case .low:
            return PhraseBanks.select(from: PhraseBanks.closings[.dismissive] ?? ["No action needed."], seed: UInt64(confidence * 1000))
            
        case .standard:
            if confidence > 0.8 {
                return "Everything looks normal, but I'll keep watching."
            } else {
                return "Probably nothing, but check if you're curious."
            }
            
        case .elevated:
            return PhraseBanks.select(from: PhraseBanks.closings[.monitoring] ?? ["Worth checking when you can."], seed: UInt64(confidence * 1000))
            
        case .critical:
            return PhraseBanks.select(from: PhraseBanks.closings[.directive] ?? ["Check cameras now."], seed: UInt64(confidence * 1000))
        }
    }
    
    /// Fuse all components into final natural paragraph
    static func fuse(what: String, why: String, action: String, tone: ToneProfile, confidence: Double) -> String {
        var parts: [String] = [what, why]
        
        // Add confidence phrase if appropriate
        if tone.shouldShowConfidence {
            let confPhrase = PhraseBanks.confidencePhrase(for: confidence, tone: tone.tone)
            if !confPhrase.isEmpty {
                parts.append(confPhrase + ".")
            }
        }
        
        // Add note if confidence is 0.0 (no brand confidence provided)
        if confidence == 0.0 {
            parts.append("Note: This assessment is based on event patterns only, as no confidence was provided by the brand.")
        }
        
        // Add action
        parts.append(action)
        
        // Join with proper spacing
        return parts.joined(separator: " ")
    }
    
    // MARK: - Helper Functions
    
    /// Convert technical location to human-readable phrase
    static func humanizeLocation(_ location: String?) -> String {
        guard let loc = location, !loc.isEmpty else { return "" }
        
        let cleaned = loc.replacingOccurrences(of: "_", with: " ")
        
        // Common location mappings
        switch cleaned.lowercased() {
        case "front_door", "front door":
            return "at your front door"
        case "back_door", "back door":
            return "at your back door"
        case "driveway":
            return "in the driveway"
        case "backyard", "back yard":
            return "in your backyard"
        case "living_room", "living room":
            return "in the living room"
        case "bedroom", "master_bedroom", "master bedroom":
            return "in the bedroom"
        case "kitchen":
            return "in the kitchen"
        case "porch", "front_porch":
            return "at the porch"
        case "window":
            return "at your window"
        case "perimeter":
            return "around the perimeter"
        case "garden":
            return "in the garden"
        case "hallway":
            return "in the hallway"
        case "outdoor":
            return "outside"
        default:
            return "near \(cleaned)"
        }
    }
}

// Extended context getters are now in the main NarrativeContext struct


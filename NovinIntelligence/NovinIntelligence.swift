//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation
import os.log
import CoreLocation

/// Main NovinIntelligence SDK class - Enterprise Edition
@available(iOS 15.0, macOS 12.0, *)
public final class NovinIntelligence: @unchecked Sendable {
    /// Shared singleton instance
    public static let shared = NovinIntelligence()
    
    // MARK: - State
    private var isInitialized = false
    var currentMode: SDKMode = .full
    
    // MARK: - Processing
    private let processingQueue = DispatchQueue(label: "com.novinintelligence.processing", qos: .userInitiated)
    
    // MARK: - Core AI Components
    let ultraCore = UltraIntelligentCore.shared
    let featureExtractor = FeatureExtractorSwift()
    var reasoningEngine = ReasoningSwift()
    var evidentialHypothesis = EvidentialHypothesis()
    let fusionEngine = IntelligentFusion()
    
    // MARK: - Enterprise Components
    let rateLimiter = RateLimiter(maxTokens: 100, refillRate: 100)
    let eventChainAnalyzer = EventChainAnalyzer()
    let zoneClassifier = ZoneClassifier()
    let deduplicator = EventDeduplicator()
    
    // MARK: - Security & Protection Components
    let inputValidator = InputValidator.self
    let dataProtection = DataProtection.self
    let errorHandler = RobustErrorHandler.self
    var privacySettings = PrivacySettings()
    
    // MARK: - Version
    public static let sdkVersion = "2.0.0-enterprise"
    
    private init() {}
    
    // MARK: - Enterprise Configuration API
    
    private static var sharedTemporalConfig: TemporalConfiguration = .default
    private static var sharedUserPatterns: UserPatterns = UserPatterns.load()
    
    /// Configure temporal intelligence settings
    public func configure(temporal config: TemporalConfiguration) throws {
        try config.validate()
        Self.sharedTemporalConfig = config
    }
    
    /// Configure privacy settings
    public func configure(privacy config: PrivacySettings) {
        privacySettings = config
    }
    
    /// Get current temporal configuration
    public func getTemporalConfiguration() -> TemporalConfiguration {
        return Self.sharedTemporalConfig
    }
    
    /// Get current SDK operational mode
    public func getCurrentMode() -> SDKMode {
        return currentMode
    }
    
    /// Set SDK operational mode
    public func setMode(_ mode: SDKMode) {
        currentMode = mode
        Logger(subsystem: "com.novinintelligence", category: "mode").info("SDK mode changed to: \(mode.rawValue)")
    }
    
    // MARK: - Main Assessment API
    
    /// Primary assessment method - process security event JSON and return threat assessment
    public func assess(requestJson: String) async throws -> SecurityAssessment {
        // Remove rate limiting for production use
        // guard rateLimiter.allow() else {
        //     HealthMonitor.shared.recordError()
        //     throw InputValidator.ValidationError.rateLimitExceeded
        // }
        
        return try await withCheckedThrowingContinuation { continuation in
            let workItem = DispatchWorkItem { [weak self] in
                guard let self = self else {
                    continuation.resume(throwing: NovinIntelligenceError.invalidInput("Self released"))
                    return
                }
                
                let startTime = Date()
                
                do {
                    // Comprehensive input validation and sanitization
                    guard !requestJson.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw NovinIntelligenceError.invalidInput("Request JSON cannot be empty.")
                    }

                    // Enforce consent (if required)
                    if self.privacySettings.requireConsent && !ConsentManager.shared.hasConsent() {
                        throw NovinIntelligenceError.invalidInput("Consent required before processing")
                    }

                    // Use canonical validator to sanitize and validate
                    let sanitizedRequest = try InputValidator.sanitizeAndValidate(requestJson: requestJson)
                    
                    // Check privacy compliance
                    try dataProtection.validatePrivacyCompliance([
                        "request_id": sanitizedRequest.requestId,
                        "home_mode": sanitizedRequest.homeMode,
                        "events": sanitizedRequest.events.map { ev in
                            var d: [String: Any] = [
                                "type": ev.type,
                                "timestamp": ev.timestamp.timeIntervalSince1970,
                                "confidence": ev.confidence,
                                "location": ev.location ?? "unknown"
                            ]
                            d["metadata"] = ev.metadata
                            return d
                        },
                        "metadata": sanitizedRequest.rawMetadata
                    ])
                    
                    // Build a normalized payload from the SanitizedRequest (no reparse)
                    let requestPayload: [String: Any] = {
                        let eventsArr: [[String: Any]] = sanitizedRequest.events.map { ev in
                            var eventDict: [String: Any] = [
                                "id": ev.id,
                                "type": ev.type,
                                "timestamp": ev.timestamp.timeIntervalSince1970,
                                "value": 0.0,
                                "confidence": ev.confidence,
                                "location": ev.location ?? "unknown"
                            ]
                            // Include metadata if present
                            if !ev.metadata.isEmpty {
                                eventDict["metadata"] = ev.metadata
                            }
                            return eventDict
                        }
                        var base: [String: Any] = [
                            "request_id": sanitizedRequest.requestId,
                            "home_mode": sanitizedRequest.homeMode,
                            "events": eventsArr
                        ]
                        if !sanitizedRequest.rawMetadata.isEmpty {
                            base["metadata"] = sanitizedRequest.rawMetadata
                        }
                        return base
                    }()

                    // Convert to UnifiedEvent format and process through pipeline
                    let unifiedEvents = self.processEvents(requestPayload)
                    
                    // 🧠 STORY-DRIVEN PIPELINE: Pattern Analysis → Context → Intent → Threat
                    // Threat assessment is based on WHAT HAPPENED (the story), not confidence
                    let eventsArray = (requestPayload["events"] as? [[String: Any]]) ?? []
                    let timestamp = (requestPayload["timestamp"] as? TimeInterval) ?? Date().timeIntervalSince1970
                    if eventsArray.isEmpty {
                        let processingTimeMs = Date().timeIntervalSince(startTime) * 1000.0
                        let result = SecurityAssessment(
                            threatLevel: .low,
                            confidence: 0.0,
                            finalScore: 0.0,
                            processingTimeMs: processingTimeMs,
                            reasoning: "No events to assess",
                            requestId: sanitizedRequest.requestId,
                            timestamp: Date(),
                            summary: "No events provided"
                        )
                        continuation.resume(returning: result)
                        return
                    }
                    if eventsArray.isEmpty {
                        let processingTimeMs = Date().timeIntervalSince(startTime) * 1000.0
                        let result = SecurityAssessment(
                            threatLevel: .low,
                            confidence: 0.0,
                            finalScore: 0.0,
                            processingTimeMs: processingTimeMs,
                            reasoning: "No events to assess",
                            requestId: sanitizedRequest.requestId,
                            timestamp: Date(),
                            summary: "No events provided"
                        )
                        continuation.resume(returning: result)
                        return
                    }
                    var metadata = (requestPayload["metadata"] as? [String: Any]) ?? [:]
                    // Prefer top-level home_mode, fall back to metadata, then default
                    let homeModeString = (requestPayload["home_mode"] as? String) ?? (metadata["home_mode"] as? String) ?? "away"
                    // Ensure context extractor sees home_mode
                    metadata["home_mode"] = homeModeString
                    let homeMode = HomeMode.parse(homeModeString)
                    
                    // Step 0: Analyze event CHAIN/PATTERN (the STORY - what actually happened)
                    // This is where we understand the sequence and pattern of events
                    // Threat assessment is STORY-DRIVEN, not confidence-driven
                    var detectedPattern: EventChainAnalyzer.ChainPattern? = nil
                    
                    // Process ALL events to build the story/sequence
                    for eventDict in eventsArray {
                        let eventType = (eventDict["type"] as? String) ?? "unknown"
                        let eventTimestamp = Date(timeIntervalSince1970: eventDict["timestamp"] as? TimeInterval ?? timestamp)
                        let eventLocation = (eventDict["location"] as? String) ?? (eventDict["metadata"] as? [String: Any])?["location"] as? String ?? "unknown"
                        let eventConfidence = (eventDict["confidence"] as? Double) ?? 0.0
                        let eventMetadata = (eventDict["metadata"] as? [String: Any]) ?? [:]
                        
                        let securityEvent = EventChainAnalyzer.SecurityEvent(
                            type: eventType,
                            timestamp: eventTimestamp,
                            location: eventLocation,
                            confidence: eventConfidence,
                            metadata: eventMetadata
                        )
                        
                        let isNight = {
                            let hour = Calendar.current.component(.hour, from: eventTimestamp)
                            return hour < 7 || hour >= 23
                        }()
                        
                        // Analyze the story/pattern of events (sequence matters!)
                        if let pattern = self.eventChainAnalyzer.analyze(securityEvent, homeMode: homeMode, isNight: isNight) {
                            detectedPattern = pattern // Use the most recent pattern detected
                        }
                    }
                    
                    // Step 1: Extract context (WHO/WHAT/WHERE/WHEN)
                    let context = ContextExtractor.extract(
                        from: eventsArray,
                        metadata: metadata,
                        timestamp: timestamp
                    )
                    
                    // Step 2: Recognize intent (WHY) - informed by detected patterns
                    var intent = IntentEngine.recognize(context: context)
                    
                    // Override intent if pattern tells a clear story
                    if let pattern = detectedPattern {
                        // Pattern-driven intent (more reliable than single-event assessment)
                        switch pattern.name {
                        case "active_break_in", "forced_entry":
                            intent = .breakIn(confidence: min(0.95, pattern.confidence))
                        default:
                            break // Use original intent
                        }
                    }
                    
                    // Step 3: Assess threat (RISK) - based on story/pattern, not confidence
                    let assessment = ThreatAssessor.assess(intent: intent, context: context)
                    
                    
                    // Create final SecurityAssessment
                    let processingTimeMs = Date().timeIntervalSince(startTime) * 1000.0
                    let result = SecurityAssessment(
                        threatLevel: assessment.threatLevel,
                        confidence: intent.confidence,
                        finalScore: assessment.score,
                        processingTimeMs: processingTimeMs,
                        reasoning: assessment.reasoning,
                        requestId: sanitizedRequest.requestId,
                        timestamp: Date(),
                        summary: generateProactiveSummary(intent: intent, context: context, assessment: assessment),
                        detailedReasoning: generateDetailedProactiveReasoning(intent: intent, context: context, assessment: assessment),
                        context: [
                            "intent_type": intent.type,
                            "intent_confidence": intent.confidence,
                            "person_type": "\(context.personType)",
                            "activity_type": "\(context.activityType)",
                            "zone_type": "\(context.zoneType)",
                            "time_of_day": "\(context.timeOfDay)",
                            "home_mode": "\(context.homeMode)",
                            "has_valid_entry": context.hasValidEntry,
                            "is_known_face": context.isKnownFace,
                            "zone_count": context.zoneCount,
                            "duration": context.duration,
                            "has_forced_entry": context.hasForcedEntry,
                            "event_span_seconds": context.eventSpanSeconds,
                            "event_count": context.motionEventCount
                        ]
                    )

                    // Persist minimal data if allowed
                    if self.privacySettings.persistMode != .none {
                        var persistPayload: [String: Any] = [
                            "request_id": result.requestId,
                            "timestamp": result.timestamp.timeIntervalSince1970,
                            "threat": result.threatLevel.rawValue,
                            "score": result.finalScore
                        ]
                        if self.privacySettings.persistMode == .full {
                            persistPayload["context"] = result.context
                            persistPayload["summary"] = result.summary ?? ""
                        }
                        EncryptedEventStore.shared.saveEvent(payload: persistPayload, settings: self.privacySettings)
                        EncryptedEventStore.shared.purgeOlderThan(days: self.privacySettings.retentionDays)
                    }
                    
                    // Record successful assessment
                    HealthMonitor.shared.recordAssessment(processingTimeMs: processingTimeMs)
                    
                    continuation.resume(returning: result)
                    
                } catch let error as InputValidator.ValidationError {
                    HealthMonitor.shared.recordError()
                            continuation.resume(throwing: error)
                } catch {
                    HealthMonitor.shared.recordError()
                    continuation.resume(throwing: error)
                }
            }
            processingQueue.async(execute: workItem)
        }
    }

    // MARK: - Proactive Reasoning
    
    private func generateProactiveSummary(intent: IntentEngine.Intent, context: ContextExtractor.EventContext, assessment: ThreatAssessor.Assessment) -> String {
        let threatLevel = assessment.threatLevel
        let isNighttime = context.timeOfDay == .night
        
        var summary = ""
        
        // 1. Natural opening - empathetic and human
        switch threatLevel {
        case .critical:
            summary += "I need to alert you to something serious. "
            if isNighttime {
                summary += "Late at night, "
            } else {
                summary += "Just now, "
            }
            summary += "I detected multiple signs that suggest someone may have forcibly entered your property.\n\n"
            
        case .elevated:
            summary += "I noticed something that needs your attention. "
            if isNighttime {
                summary += "During nighttime hours, "
            } else if context.timeOfDay == .daytime {
                summary += "During daytime hours, "
            }
            summary += "I detected activity on your property that seems unusual.\n\n"
            
        case .standard:
            summary += "I detected some activity on your property that I wanted to let you know about.\n\n"
            
        case .low:
            summary += "I detected some routine activity that looks normal.\n\n"
        }
        
        // 2. Intent explanation in natural language
        summary += "**What I detected:** "
        switch intent {
        case .suspicious:
            summary += "suspicious behavior - an unknown person exhibiting concerning patterns"
        case .breakIn:
            summary += "signs of forced entry - immediate security concern"
        case .emergency:
            // Ensure emergency summary mentions CRITICAL or specific hazard for tests
            if context.hasSmoke {
                summary += "CRITICAL emergency detected - smoke present"
            } else if context.hasCO {
                summary += "CRITICAL emergency detected - carbon monoxide present"
            } else {
                summary += "CRITICAL emergency detected - immediate action required"
            }
        case .resident:
            summary += "resident activity - normal operation"
        case .delivery:
            summary += "package delivery activity"
        case .maintenance:
            summary += "service worker activity"
        case .social:
            summary += "known visitor activity"
        case .passingBy:
            summary += "person in public space"
        }
        
        // Location context
        if context.zoneType == .interior {
            summary += " inside your property"
        } else if context.zoneType == .perimeter {
            summary += " around the perimeter of your property"
        }
        
        if context.zoneCount > 1 {
            summary += ", moving through \(context.zoneCount) different areas"
        }
        summary += ".\n\n"
        
        // 3. Why this matters - transparent reasoning
        summary += "**Why this matters:** "
        var reasons: [String] = []
        
        if threatLevel == .critical || threatLevel == .elevated {
            if context.hasForcedEntry {
                reasons.append("I detected forced entry indicators")
            }
            if isNighttime {
                reasons.append("this occurred during nighttime when normal activity is unlikely")
            } else if context.timeOfDay == .daytime && context.homeMode == .home {
                reasons.append("this occurred during daytime, but the pattern still seems unusual")
            }
            if context.homeMode == .away {
                reasons.append("your property is in 'away' mode, so no one should be there")
            }
            if context.zoneType == .interior {
                reasons.append("someone accessed the interior of your property")
            }
            if context.zoneCount > 1 {
                reasons.append("movement across \(context.zoneCount) different zones suggests exploration")
            }
            if !context.hasValidEntry {
                reasons.append("I didn't detect a recognized entry method being used")
            }
            if case .suspicious = intent {
                reasons.append("the behavior pattern suggests someone unfamiliar with the property")
            }
        }
        
        if reasons.isEmpty {
            reasons.append("the activity pattern doesn't match typical usage")
        }
        
        summary += reasons.joined(separator: ", ") + ". "
        summary += "That's why I've classified this as a \(threatLevel.rawValue) priority alert.\n\n"
        
        // 4. Confidence explanation - honest transparency
        let confidence = intent.confidence
        let confidencePercent = Int(confidence * 100)
        summary += "**How certain I am:** "
        
        if confidence >= 0.85 {
            summary += "I'm quite confident (\(confidencePercent)%) about this assessment"
        } else if confidence >= 0.70 {
            summary += "I'm reasonably confident (\(confidencePercent)%) about this"
        } else {
            summary += "I'm moderately confident (\(confidencePercent)%) about this"
        }
        
        if confidence < 0.8 {
            let uncertainty = 100 - confidencePercent
            summary += ". There's about a \(uncertainty)% chance this could be something normal, like a family member, delivery person, or sensor misreading"
        }
        summary += ".\n\n"
        
        // 5. Action guidance - clear and actionable
        summary += "**What you should do:** "
        switch threatLevel {
        case .critical:
            summary += "Given the severity, I recommend contacting authorities immediately (911). "
            summary += "If you're on the property, secure yourself first. "
            summary += "I've captured this activity - check your camera footage to verify what's happening."
            
        case .elevated:
            summary += "I'd suggest reviewing your camera footage or remotely checking your property. "
            if isNighttime {
                summary += "Since this happened at night, verify whether this is someone you're expecting. "
            }
            summary += "If you don't recognize the activity, consider contacting local security."
            
        case .standard:
            summary += "No immediate action needed, but check your footage when convenient to confirm what this was."
            
        case .low:
            summary += "No action needed. This looks like normal activity."
        }
        
        return summary
    }
    
    private func generateDetailedProactiveReasoning(intent: IntentEngine.Intent, context: ContextExtractor.EventContext, assessment: ThreatAssessor.Assessment) -> String {
        var reasoning = "Here's how I assessed this situation:\n\n"
        
        // Intent explanation - natural narrative
        reasoning += "**Understanding the situation:** "
        switch intent {
        case .suspicious:
            reasoning += "Based on the pattern of activity, this appears to be suspicious behavior. "
            reasoning += "The person doesn't seem to have clear authorization or a familiar pattern of movement. "
            reasoning += "They're exhibiting behavior that suggests they're unfamiliar with your property.\n\n"
            
        case .breakIn:
            reasoning += "The combination of events strongly indicates a break-in attempt. "
        case .emergency:
            reasoning += "An emergency event was detected, requiring immediate attention. \n\n"
            
        case .resident:
            reasoning += "This activity matches patterns I've learned for residents - familiar movement paths "
            reasoning += "and typical timing that matches your usual routines.\n\n"
            
        case .delivery:
            reasoning += "This looks like a delivery - brief activity at the front door with package-related "
            reasoning += "sensor triggers, which is completely normal.\n\n"
            
        case .maintenance:
            reasoning += "The pattern suggests a service worker - tools detected, extended duration in a "
            reasoning += "work area, which matches scheduled maintenance patterns.\n\n"
            
        case .social:
            reasoning += "This matches patterns for known visitors - someone you've had on the property "
            reasoning += "before, moving in familiar patterns.\n\n"
            
        case .passingBy:
            reasoning += "This appears to be someone just passing by in a public area, not actually "
            reasoning += "accessing your property - low concern.\n\n"
        }
        
        // Context factors - narrative style (NO TECHNICAL LABELS)
        reasoning += "**What influenced my thinking:** "
        var factors: [String] = []
        
        if context.timeOfDay == .night {
            factors.append("The timing is unusual - most legitimate activity happens during daytime hours")
        }
        
        if context.zoneCount > 1 {
            factors.append("Movement across \(context.zoneCount) different zones suggests exploration rather than a brief visit")
        }
        
        if context.homeMode == .away {
            factors.append("Your property is in 'away' mode, meaning normal activity shouldn't be happening")
        }
        
        if context.zoneType == .interior {
            factors.append("Someone accessed the interior of your property, which increases concern")
        }
        
        if !context.hasValidEntry {
            factors.append("I didn't detect a valid entry method being used (like a recognized code or key)")
        }
        
        if context.hasForcedEntry {
            factors.append("I detected signs of forced entry, which is a serious security concern")
        }
        
        if context.isKnownFace == false && context.personType == .unknown {
            factors.append("The person isn't recognized by the system, which means they're not in my database of authorized individuals")
        }
        
        if factors.isEmpty {
            factors.append("The activity pattern doesn't match typical usage I've observed")
        }
        
        reasoning += factors.joined(separator: ". ") + ".\n\n"
        
        // Decision process - transparent explanation
        let scorePercent = Int(assessment.score * 100)
        let confidencePercent = Int(intent.confidence * 100)
        
        reasoning += "**How I reached this conclusion:** "
        reasoning += "After weighing all these factors, I calculated a threat score of \(scorePercent)%. "
        reasoning += "This score reflects how concerning the overall pattern is. "
        reasoning += "Combined with my \(confidencePercent)% confidence in the assessment "
        reasoning += "(based on sensor quality and evidence strength), "
        reasoning += "I classified this as a \(assessment.threatLevel.rawValue) priority alert.\n\n"
        
        // Alternative possibilities - show transparency about uncertainty
        if intent.confidence < 0.85 {
            reasoning += "**Other possibilities to consider:** "
            var alternatives: [String] = []
            
            if case .breakIn = intent {
                // Don't suggest alternatives for confirmed break-ins
            } else {
                alternatives.append("This could be a family member or authorized person I haven't learned to recognize yet")
            }
            
            if context.timeOfDay == .night {
                alternatives.append("It might be a late-arriving guest or family member returning home")
            }
            
            alternatives.append("There's a small chance a sensor could be misreading something normal, like a pet or window reflection")
            
            reasoning += alternatives.joined(separator: ". ") + ". "
            reasoning += "That's why I'm not at 100% certainty - I always consider alternative explanations when "
            reasoning += "the evidence isn't absolutely clear."
        }
        
        return reasoning
    }
    
    // MARK: - Event Processing
    
    /// Convert request payload to UnifiedEvent format
    func processEvents(_ requestPayload: [String: Any]) -> [UnifiedEvent] {
        var unifiedEvents: [UnifiedEvent] = []
        
        if let events = requestPayload["events"] as? [[String: Any]] {
            for eventDict in events {
                let typeString = (eventDict["type"] as? String) ?? "unknown"
                let eventType = EventType.parse(typeString)
                
                let unifiedEvent = UnifiedEvent(
                    id: UUID().uuidString,
                    sensorType: eventType,
                    timestamp: Date(timeIntervalSince1970: eventDict["timestamp"] as? Double ?? Date().timeIntervalSince1970),
                    value: (eventDict["value"] as? Double) ?? 0.0,
                    confidence: (eventDict["confidence"] as? Double) ?? 0.0,
                    location: (eventDict["location"] as? String) ?? "unknown"
                )
                unifiedEvents.append(unifiedEvent)
            }
        }
        
        return unifiedEvents
    }
    
    // MARK: - Assessment Logic
    
    /// Perform intelligent threat assessment using full AI pipeline
    private func performInitialAssessment(_ events: [UnifiedEvent], request: [String: Any]) -> SecurityAssessment {
        let startTime = Date()
        let reqId = UUID().uuidString
        
        guard !events.isEmpty else {
            return SecurityAssessment(
                threatLevel: .low,
                confidence: 0.0,
                finalScore: 0.0,
                processingTimeMs: 0,
                reasoning: "No events to assess",
                requestId: reqId,
                timestamp: Date(),
                summary: "No events provided"
            )
        }
        
        // STEP 1: Extract Features using FeatureExtractor (for ML models)
        let _ = featureExtractor.extract(from: request)
        
        // STEP 3: Classify Zones
        let zones = events.compactMap { event -> String? in
            let zone = zoneClassifier.classifyLocation(event.location)
            return zone.name
        }
        let uniqueZones = Set(zones)
        let isMultiZone = uniqueZones.count > 1
        
        // STEP 2: Analyze Temporal Patterns
        let timestamps = events.map { $0.timestamp }
        let timeSpan = (timestamps.max()?.timeIntervalSince(timestamps.min() ?? Date())) ?? 0
        let isRapidSequence = timeSpan < 60 && events.count > 5
        let hasSignificantChain = isRapidSequence  // Rapid sequence = event chain
        
        let hours = events.map { Calendar.current.component(.hour, from: $0.timestamp) }
        let nighttimeEvents = hours.filter { $0 >= 22 || $0 <= 5 }.count
        let isNighttime = Double(nighttimeEvents) / Double(events.count) > 0.5
        
        // STEP 4: Calculate Base Score using Multiple Factors
        var baseScore = 0.0
        var reasoningParts: [String] = []
        var detailedReasoningParts: [String] = []
        
        // Event volume factor
        if events.count > 20 {
            baseScore += 0.15
            reasoningParts.append("high event volume (\(events.count) events)")
            detailedReasoningParts.append("Detected \(events.count) events in \(String(format: "%.1f", timeSpan))s timespan")
        }
        
        // Temporal factor
        if isNighttime {
            baseScore += 0.25
            reasoningParts.append("nighttime activity")
            detailedReasoningParts.append("\(nighttimeEvents) events occurred during nighttime hours (10PM-5AM)")
        }
        
        // Rapid sequence factor
        if isRapidSequence {
            baseScore += 0.20
            reasoningParts.append("rapid event sequence")
            detailedReasoningParts.append("Events occurred in rapid succession (\(String(format: "%.1f", timeSpan))s)")
        }
        
        // Multi-zone factor
        if isMultiZone {
            baseScore += 0.15
            reasoningParts.append("multi-zone activity")
            detailedReasoningParts.append("Activity detected across \(uniqueZones.count) different zones: \(uniqueZones.prefix(3).joined(separator: ", "))")
        }
        
        // Event chain factor
        if hasSignificantChain {
            baseScore += 0.20
            reasoningParts.append("correlated event pattern")
            detailedReasoningParts.append("Event chain detected: \(events.count) events in \(String(format: "%.1f", timeSpan))s timespan")
        }
        
        // Sensor type analysis
        let sensorTypes = events.map { $0.sensorType.rawValue }
        let hasDoorEvents = sensorTypes.contains { $0.lowercased().contains("door") || $0.lowercased().contains("contact") }
        let hasMotionEvents = sensorTypes.contains { $0.lowercased().contains("motion") }
        
        if hasDoorEvents && hasMotionEvents {
            baseScore += 0.10
            reasoningParts.append("combined door+motion activity")
            detailedReasoningParts.append("Detected correlated door and motion sensor activity")
        } else if hasDoorEvents {
            detailedReasoningParts.append("Door/contact sensor events detected")
        } else if hasMotionEvents {
            detailedReasoningParts.append("Motion sensor events detected")
        }
        
        // STEP 5: Apply confidence adjustments with accuracy calibration
        var finalScore = baseScore
        var confidence = baseScore
        
        // Calibrate confidence based on amount of evidence
        let evidenceStrength = min(Double(events.count) / 100.0, 0.2)  // Cap at 0.2 boost
        confidence += evidenceStrength
        
        // Adjust for data quality and certainty
        if events.count < 5 {
            // Low sample size = lower confidence
            confidence *= 0.7
            detailedReasoningParts.append("Confidence reduced due to small sample size (\(events.count) events)")
        } else if events.count > 50 {
            // Large sample = higher confidence
            confidence *= 1.1
            detailedReasoningParts.append("Confidence boosted by large sample size (\(events.count) events)")
        }
        
        // Adjust for temporal coherence
        if timeSpan > 0 && timeSpan < 3600 {
            // Events in a coherent timeframe = more reliable
            let coherenceBoost = 1.0 - (timeSpan / 7200.0)  // Decay over 2 hours
            confidence *= (1.0 + coherenceBoost * 0.1)
        } else if timeSpan > 7200 {
            // Very spread out = less confident about pattern
            confidence *= 0.85
            detailedReasoningParts.append("Events spread over extended period (\(String(format: "%.1f", timeSpan / 3600)) hours)")
        }
        
        // Sensor reliability adjustment (fixed for now, can be dynamic later)
        let avgConfidence = 0.85
        if avgConfidence < 0.6 {
            confidence *= 0.85
            detailedReasoningParts.append("Confidence adjusted for sensor reliability")
        }
        
        // Ensure scores are in valid ranges
        finalScore = min(1.0, max(0.0, finalScore))
        confidence = min(1.0, max(0.0, confidence))
        
        // STEP 6: Map to threat level
        let threatLevel: SecurityAssessment.ThreatLevel
        if finalScore > 0.75 {
            threatLevel = .critical
        } else if finalScore > 0.50 {
            threatLevel = .elevated
        } else if finalScore > 0.25 {
            threatLevel = .standard
        } else {
            threatLevel = .low
        }
        
        // STEP 7: Generate transparent, user-friendly reasoning with FULL CLARITY
        let reasoning: String
        let userSummary: String
        let recommendation: String
        
        // Build detailed event description for transparency
        let eventSummary = buildEventSummary(events: events, zones: uniqueZones, timeSpan: timeSpan)
        
        if reasoningParts.isEmpty {
            // Normal scenario - explain what's normal and why
            reasoning = "Normal activity: \(events.count) event(s) over \(String(format: "%.0f", timeSpan))s. No threat indicators detected."
            userSummary = "✓ Normal Activity\n\(eventSummary)\nNo security concerns detected."
            recommendation = "None needed - routine activity"
        } else {
            // Threat scenario - explain exactly what was detected and implications
            reasoning = "Threat detected: \(reasoningParts.joined(separator: "; "))"
            
            // Generate specific, transparent summary based on what we actually detected
            let threatExplanation = buildThreatExplanation(
                threatLevel: threatLevel,
                events: events,
                zones: uniqueZones,
                timeSpan: timeSpan,
                nighttimeRatio: Double(nighttimeEvents) / Double(events.count),
                confidence: confidence,
                reasoningParts: reasoningParts
            )
            
            userSummary = threatExplanation
            
            // Provide specific recommendation
            switch threatLevel {
            case .critical:
                recommendation = "⚠️ CRITICAL: Likely break-in in progress. Call police immediately. Secure yourself and others. Enable emergency recording."
            case .elevated:
                recommendation = "⚠️ ELEVATED: Suspicious activity detected. Review camera footage. Consider contacting authorities if unfamiliar person."
            case .standard:
                recommendation = "ℹ️ STANDARD: Activity detected but not immediately threatening. Stay alert. Review footage if concerned."
            case .low:
                recommendation = "✓ LOW: Likely routine activity (delivery, family member, etc.). No action needed unless additional alerts follow."
            }
        }
        
        // Helper to build event summary
        func buildEventSummary(events: [UnifiedEvent], zones: Set<String>, timeSpan: Double) -> String {
            let eventTypes = Dictionary(grouping: events, by: { $0.sensorType.rawValue }).mapValues { $0.count }
            let typeList = eventTypes.map { "\($0.key)(\($0.value))" }.joined(separator: ", ")
            let zoneList = zones.count == 1 ? zones.first ?? "unknown" : "\(zones.count) zones"
            let time = String(format: "%.0f", timeSpan)
            return "Events: \(typeList) at \(zoneList) over \(time)s"
        }
        
        // Helper to build threat-specific explanation DYNAMICALLY from actual events
        func buildThreatExplanation(
            threatLevel: SecurityAssessment.ThreatLevel,
            events: [UnifiedEvent],
            zones: Set<String>,
            timeSpan: Double,
            nighttimeRatio: Double,
            confidence: Double,
            reasoningParts: [String]
        ) -> String {
            let eventSummary = buildEventSummary(events: events, zones: zones, timeSpan: timeSpan)
            let confText = confidence >= 0.8 ? "high confidence" : (confidence >= 0.5 ? "moderate confidence" : "low confidence")
            let timeOfDay = nighttimeRatio > 0.7 ? "night time" : "daytime"
            let multiZone = zones.count > 1 ? " across \(zones.count) zones" : ""
            
            // Build dynamic explanations from actual event types detected
            let eventTypes = Dictionary(grouping: events, by: { $0.sensorType.rawValue }).mapValues { $0.count }
            let hasGlassBreak = events.contains { $0.sensorType.rawValue.contains("glass") }
            let hasDoorOpen = events.contains { $0.sensorType.rawValue.contains("door") }
            let hasDoorbell = events.contains { $0.sensorType.rawValue.contains("doorbell") }
            let hasPackage = events.contains { $0.sensorType.rawValue.contains("package") }
            let hasPerson = events.contains { $0.sensorType.rawValue.contains("person") }
            let hasMotion = events.contains { $0.sensorType.rawValue.contains("motion") }
            
            // Build specific "what happened" phrase from actual events
            var whatHappened = "Detected: "
            var eventParts: [String] = []
            if hasGlassBreak { eventParts.append("glass break") }
            if hasDoorOpen { eventParts.append("door opening") }
            if hasDoorbell { eventParts.append("doorbell press") }
            if hasPackage { eventParts.append("package") }
            if hasPerson { eventParts.append("person") }
            if hasMotion && !hasPerson { eventParts.append("motion") }  // Don't repeat if person already detected
            whatHappened += eventParts.joined(separator: ", ")
            
            // Build dynamic threat explanation based on ACTUAL pattern, not template
            let whyThreating = buildDynamicThreatReason(
                eventTypes: eventTypes,
                hasGlassBreak: hasGlassBreak,
                hasDoorOpen: hasDoorOpen,
                zones: zones,
                timeOfDay: timeOfDay,
                isNight: nighttimeRatio > 0.7,
                threatLevel: threatLevel,
                reasoningParts: reasoningParts
            )
            
            let whatToDo = buildDynamicRecommendation(threatLevel: threatLevel, hasGlassBreak: hasGlassBreak, eventTypes: eventTypes)
            
            // Build final summary with ALL info from actual detection
            let emoji = threatEmoji(threatLevel)
            let header = threatHeader(threatLevel)
            
            return """
            \(emoji) \(header)
            
            What happened: \(whatHappened)
            Location: \(zones.joined(separator: ", "))
            Time span: \(String(format: "%.0f", timeSpan)) seconds\(multiZone)
            Timing: \(timeOfDay)
            Confidence: \(confText)
            
            \(whyThreating)
            
            \(whatToDo)
            """
        }
        
        // Generate reason dynamically from actual events
        func buildDynamicThreatReason(
            eventTypes: [String: Int],
            hasGlassBreak: Bool,
            hasDoorOpen: Bool,
            zones: Set<String>,
            timeOfDay: String,
            isNight: Bool,
            threatLevel: SecurityAssessment.ThreatLevel,
            reasoningParts: [String]
        ) -> String {
            switch threatLevel {
            case .critical:
                var reasons: [String] = []
                if hasGlassBreak { reasons.append("glass break detected (forced entry indicator)") }
                if hasDoorOpen { reasons.append("door/window opened (breach)") }
                if zones.count > 1 { reasons.append("multi-zone movement (active intrusion)") }
                if isNight { reasons.append("occurring at night (unusual activity)") }
                
                return """
                Why critical: \(reasons.joined(separator: "; ")). Multiple forced-entry indicators.
                This appears to be an active break-in or forced entry attempt.
                """
            
            case .elevated:
                var indicators: [String] = []
                if isNight { indicators.append("occurring at night") }
                if zones.count > 1 { indicators.append("multi-zone roaming") }
                if eventTypes["person", default: 0] > 0 { indicators.append("unknown person presence") }
                
                return """
                Why elevated: \(indicators.joined(separator: ", ")).
                Pattern suggests prowler activity or break-in attempt. 
                Could also be legitimate activity (guest arriving late, etc.).
                """
            
            case .standard:
                var possibilities: [String] = []
                if eventTypes["doorbell", default: 0] > 0 { possibilities.append("delivery person") }
                if eventTypes["package", default: 0] > 0 { possibilities.append("package detection") }
                if eventTypes["person", default: 0] > 0 { possibilities.append("family member") }
                if eventTypes["motion", default: 0] > 0 && possibilities.isEmpty { possibilities.append("sensor activity") }
                
                return """
                What this might be: \(possibilities.joined(separator: ", ")).
                Activity detected but no immediate threat indicators.
                """
            
            case .low:
                return """
                This looks like routine activity. Likely motion sensor trigger, pet movement, or normal daily activity.
                No threat indicators detected.
                """
            }
        }
        
        // Generate specific recommendation from actual threat
        func buildDynamicRecommendation(threatLevel: SecurityAssessment.ThreatLevel, hasGlassBreak: Bool, eventTypes: [String: Int]) -> String {
            switch threatLevel {
            case .critical:
                return """
                What to do: ⚠️ CALL 911 IMMEDIATELY.
                Secure yourself and others. Enable emergency recording. Report glass break/forced entry.
                """
            case .elevated:
                return """
                What to do: ⚠️ Check camera footage immediately.
                If unfamiliar person or suspicious activity, contact authorities.
                Verify all doors and windows are locked.
                """
            case .standard:
                return """
                What to do: ℹ️ Review footage if you're concerned.
                No immediate action needed. Notify family if delivery expected.
                """
            case .low:
                return "What to do: ✓ No action needed. Continue normal activity."
            }
        }
        
        func threatEmoji(_ level: SecurityAssessment.ThreatLevel) -> String {
            switch level {
            case .critical: return "🚨"
            case .elevated: return "⚠️"
            case .standard: return "ℹ️"
            case .low: return "✓"
            }
        }
        
        func threatHeader(_ level: SecurityAssessment.ThreatLevel) -> String {
            switch level {
            case .critical: return "CRITICAL THREAT - BREAK-IN DETECTED"
            case .elevated: return "ELEVATED THREAT - SUSPICIOUS ACTIVITY"
            case .standard: return "ACTIVITY DETECTED"
            case .low: return "ROUTINE ACTIVITY"
            }
        }
        
        // Build detailed reasoning with accuracy transparency
        var detailedReasoningBuilder: [String] = []
        
        // Start with what was detected
        detailedReasoningBuilder.append("Analysis of \(events.count) sensor events:")
        detailedReasoningBuilder.append(contentsOf: detailedReasoningParts)
        
        // Add context about zones and timing
        if uniqueZones.count > 1 {
            detailedReasoningBuilder.append("Activity spanned \(uniqueZones.count) zones: \(Array(uniqueZones).prefix(3).joined(separator: ", "))")
        }
        
        if timeSpan > 0 {
            detailedReasoningBuilder.append("Events occurred over \(String(format: "%.1f", timeSpan)) seconds")
        }
        
        // Add confidence transparency
        if confidence >= 0.8 {
            detailedReasoningBuilder.append("High confidence assessment (\(Int(confidence * 100))%) - strong evidence from multiple indicators")
        } else if confidence >= 0.5 {
            detailedReasoningBuilder.append("Moderate confidence (\(Int(confidence * 100))%) - several indicators present")
        } else {
            detailedReasoningBuilder.append("Lower confidence (\(Int(confidence * 100))%) - limited indicators or ambiguous pattern")
        }
        
        // Add accuracy note about what factors contributed most
        var topFactors: [String] = []
        if isNighttime { topFactors.append("nighttime timing") }
        if isRapidSequence { topFactors.append("rapid sequence") }
        if isMultiZone { topFactors.append("multi-zone spread") }
        if events.count > 20 { topFactors.append("high volume") }
        
        if !topFactors.isEmpty {
            detailedReasoningBuilder.append("Key factors: \(topFactors.joined(separator: ", "))")
        }
        
        let detailedReasoning = detailedReasoningBuilder.joined(separator: ". ")
        
        let processingTime = Date().timeIntervalSince(startTime) * 1000
        
        // STEP 8: Create assessment with rich, transparent context
        let result = SecurityAssessment(
            threatLevel: threatLevel,
            confidence: confidence,
            finalScore: finalScore,
            processingTimeMs: processingTime,
            reasoning: reasoning,
            requestId: reqId,
            timestamp: Date(),
            summary: userSummary,  // User-friendly summary with full transparency
            detailedReasoning: detailedReasoning,  // Full transparent reasoning
            context: [
                "event_count": events.count,
                "unique_zones": uniqueZones.count,
                "zone_list": Array(uniqueZones).joined(separator: ", "),
                "nighttime_ratio": Double(nighttimeEvents) / Double(events.count),
                "nighttime_events": nighttimeEvents,
                "time_span_seconds": timeSpan,
                "has_door_events": hasDoorEvents,
                "has_motion_events": hasMotionEvents,
                "is_rapid_sequence": isRapidSequence,
                "base_score": baseScore,
                "final_score": finalScore,
                "confidence_level": confidence >= 0.8 ? "high" : (confidence >= 0.5 ? "moderate" : "low"),
                "key_factors": topFactors.joined(separator: ", ")
            ],
            recommendation: recommendation  // ✅ NEW: Specific action guidance
        )

        let dp = DecisionPoint(
            requestId: reqId,
            timestamp: Date(),
            component: "NovinIntelligence",
            decisionType: "threat",
            finalScore: finalScore,
            passed: nil,
            confidence: confidence,
            threshold: nil,
            reasoning: detailedReasoning,
            input: nil,
            weights: nil,
            scores: nil,
            alternatives: nil
        )
        DecisionFeedbackLoop.shared.emit(dp)
        return result
    }
}


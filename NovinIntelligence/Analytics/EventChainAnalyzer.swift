//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Enterprise event chain analysis for sequence detection
@available(iOS 15.0, macOS 12.0, *)
public final class EventChainAnalyzer: @unchecked Sendable {
    
    // MARK: - Configuration
    // No fixed buffer window - use exponential decay instead (adaptive temporal analysis)
    private let maxBufferSize: Int = 100
    
    // ✅ ADD: V1.1 Configuration gates (deliveryEvidence, intrusion scoring, theft detection)
    struct AnalyzerConfig {
        var deliveryTauSeconds: TimeInterval = 45.0
        var deliveryThreshold: Double = 0.6
        var deliverySuppressionNoExplicit: Double = 0.50  // ✅ INCREASED from 0.30 to 0.50 for stricter suppression
        var packageTheftGraceSeconds: TimeInterval = 300.0  // 5 minutes
        var crossCamClockSkewSeconds: TimeInterval = 3.0
        var intrusionScoreThresholdHome: Double = 1.0
        var intrusionScoreThresholdAway: Double = 0.8
        var cameraGroupById: [String: String] = [:]  // ✅ FIX #2: Camera grouping for multi-location sessions
        var v1_1_deliveryEvidenceEnabled: Bool = true
        var v1_1_intrusionScoringEnabled: Bool = true
        var v1_1_theftDetectionEnabled: Bool = true
    }
    
    private let config: AnalyzerConfig = {
        var cfg = AnalyzerConfig()
        // ✅ FIX #2: Set up camera grouping - all entry points map to same group for family flows
        cfg.cameraGroupById = [
            // All entry points map to same group for cross-property family flows
            "front_door": "home_entry",
            "driveway": "home_entry",
            "front_yard": "home_entry",
            "side_gate": "home_entry",
            "side_door": "home_entry",
            "backyard": "home_entry",
            "kitchen_door": "home_entry",
            "garage": "home_entry",
            "garage_side": "home_entry"
        ]
        return cfg
    }()
    
    // MARK: - State
    private let queue = DispatchQueue(label: "com.novinintelligence.eventchain")
    private var eventBuffer: [SecurityEvent] = []
    
    // ✅ ADD: Session accumulation state
    private var sessionsByCamera: [String: SessionAccumulator] = [:]
    private let bayesScorer = BayesianChainScorer()
    
    // ✅ NEW: Store classifications emitted during analyze calls to include in flush
    private var pendingClassifications: [ChainPattern] = []
    
    // MARK: - Types
    
    public struct SecurityEvent {
        public let type: String
        public let timestamp: Date
        public let location: String
        public let confidence: Double
        public let metadata: [String: Any]
        
        public init(type: String, timestamp: Date, location: String, confidence: Double, metadata: [String: Any] = [:]) {
            self.type = type
            self.timestamp = timestamp
            self.location = location
            self.confidence = confidence
            self.metadata = metadata
        }
    }
    
    public struct ChainPattern {
        public let name: String
        public let events: [SecurityEvent]
        public let threatDelta: Double
        public let confidence: Double
        public let reasoning: String
    }
    
    // ✅ ADD: Session Accumulator for grouping
    private struct SessionAccumulator {
        var cameraId: String
        var startedAt: Date
        public var lastAt: Date
        var zoneSet: Set<String> = []
        var eventCount: Int = 0
        var sumConfidence: Double = 0.0
        var eventTypes: [String: Int] = [:]  // type name -> count
        
        // ✅ V1.1: Delivery evidence tracking
        var lastDoorbellTime: Date?
        var lastPackageTime: Date?
        var lastUniformTime: Date?
        
        // ✅ V1.1: Intrusion scoring
        var intrusionScore: Double = 0.0
        
        // ✅ V1.1: Package lifecycle tracking
        var hasPackage: Bool = false
        var packageDeliveredAt: Date?
        
        mutating func add(_ e: SecurityEvent) {
            lastAt = max(lastAt, e.timestamp)
            zoneSet.insert(e.location)
            eventCount += 1
            sumConfidence += e.confidence
            eventTypes[e.type, default: 0] += 1
            
            // Track delivery signals
            if e.type == "doorbell" { lastDoorbellTime = e.timestamp }
            if e.type == "package" || e.type == "package_detected" {
                lastPackageTime = e.timestamp
                if !hasPackage { packageDeliveredAt = e.timestamp; hasPackage = true }
            }
            if e.type == "courier_uniform" { lastUniformTime = e.timestamp }
            
            // ✅ FIX #3: Track package removal for theft detection
            if e.type == "package_removed" || e.type == "package_taken" {
                // Theft detection logic will use this in classifySession
            }
        }
        
        var avgConfidence: Double { 
            eventCount > 0 ? (sumConfidence / Double(eventCount)) : 0.5 
        }
        var zoneCount: Int { zoneSet.count }
        var span: Double { lastAt.timeIntervalSince(startedAt) }
    }
    
    // MARK: - Analysis
    
    /// Analyze event chain and detect patterns
    public func analyzeChain(_ newEvent: SecurityEvent) -> ChainPattern? {
        return queue.sync {
            // Add event to buffer
            addToBuffer(newEvent)
            
            // Clean old events outside window using latest event time as reference
            cleanBuffer(reference: newEvent.timestamp)
            
            // Detect patterns
            return detectPatterns()
        }
    }
    
    /// ✅ NEW: Smart routing - tries multi-zone chains FIRST, then sessions (delivery grouping)
    public func analyze(_ newEvent: SecurityEvent, homeMode: HomeMode, isNight: Bool) -> ChainPattern? {
        return queue.sync {
            // Add event to buffer
            addToBuffer(newEvent)
            
            // Clean old events
            cleanBuffer(reference: newEvent.timestamp)
            
            // Priority 1: Try multi-zone chain patterns (security-critical)
            if let chainPattern = detectPatterns() {
                // Multi-zone detected (prowler, intrusion, break-in, etc.)
                return chainPattern
            }
            
            // Priority 2: Try session-based grouping (single-location delivery, etc.)
            return handleEventIntoSessions(newEvent, homeMode: homeMode, isNight: isNight)
        }
    }
    
    /// ✅ NEW: Call this when closing app/sessions to emit any pending classifications
    public func flushPendingSessions(homeMode: HomeMode, isNight: Bool) -> [ChainPattern] {
        return queue.sync {
            return flushOpenSessions(homeMode: homeMode, isNight: isNight)
        }
    }
    
    /// Get recent events in buffer
    public func getRecentEvents() -> [SecurityEvent] {
        return queue.sync { eventBuffer }
    }
    
    /// Clear buffer (for testing)
    public func reset() {
        queue.sync {
            eventBuffer.removeAll()
        }
    }
    
    // MARK: - Private Methods
    
    private func addToBuffer(_ event: SecurityEvent) {
        eventBuffer.append(event)
        
        // Enforce max buffer size
        if eventBuffer.count > maxBufferSize {
            eventBuffer.removeFirst(eventBuffer.count - maxBufferSize)
        }
    }
    
    private func cleanBuffer(reference: Date) {
        // Use adaptive cutoff based on TemporalPhysics max event age
        let cutoff = reference.addingTimeInterval(-TemporalPhysics.maxEventAge)
        eventBuffer.removeAll { $0.timestamp < cutoff }
    }
    
    private func detectPatterns() -> ChainPattern? {
        // Priority 0: Environmental anomalies (de-escalate natural events before threat patterns)
        // Pattern 0: Synchronized whole-house motion = Environmental Event (earthquake, explosion)
        if let environmentalPattern = detectEnvironmentalAnomalyPattern() {
            return environmentalPattern
        }
        
        // Priority 1: Critical patterns (highest threat)
        // Pattern 1: Glass Break → Motion = Active Break-In
        if let breakInPattern = detectBreakInPattern() {
            return breakInPattern
        }
        
        // Pattern 2: Multiple Failed Door Attempts = Forced Entry Attempt
        if let forcedEntryPattern = detectForcedEntryPattern() {
            return forcedEntryPattern
        }
        
        // Pattern 2b: Motion (approach) → Door/Window → Interior roam (multiple zones)
        if let intrusionRoam = detectIntrusionRoamPattern() {
            return intrusionRoam
        }
        
        // Pattern 3: Repeated Motion in Multiple Zones = Prowler
        if let prowlerPattern = detectProwlerPattern() {
            return prowlerPattern
        }
        
        // Pattern 4: Motion → Door → Motion = Potential Intrusion
        if let intrusionPattern = detectIntrusionPattern() {
            return intrusionPattern
        }
        
        // Priority 2: Edge case patterns (diagnostics)
        // Pattern 5: Sensor oscillation/failure
        if let sensorFailurePattern = detectSensorFailurePattern() {
            return sensorFailurePattern
        }
        
        // Pattern 6: Oscillating signals
        if let oscillatingPattern = detectOscillatingSignalPattern() {
            return oscillatingPattern
        }
        
        // Pattern 7: Multi-device conflict
        if let conflictPattern = detectMultiDeviceConflictPattern() {
            return conflictPattern
        }
        
        // Priority 3: De-escalation patterns (false positives)
        // Pattern 8: Pet false positive
        if let petPattern = detectPetFalsePositivePattern() {
            return petPattern
        }
        
        // Pattern 9: Doorbell → Motion → Silence = Package Delivery
        if let deliveryPattern = detectDeliveryPattern() {
            return deliveryPattern
        }
        // Pattern 9a: Package → Person → Person(leaving) = Delivery Rhythm
        if let deliveryRhythm = detectDeliveryRhythm() {
            return deliveryRhythm
        }
        
        // Pattern 9b: Multi-zone simultaneity
        if let simult = detectMultiZoneSimultaneity() {
            return simult
        }

        // Priority 4: Contextual patterns
        // Pattern 10: Erratic return (known face + unusual behavior)
        if let erraticPattern = detectErraticReturnPattern() {
            return erraticPattern
        }
        
        return nil
    }
    
    // MARK: - Pattern Detection
    
    // MARK: - Priority 0: Environmental Anomalies
    
    /// Detect: Synchronized whole-house motion = Environmental Event (earthquake, explosion, etc.)
    private func detectEnvironmentalAnomalyPattern() -> ChainPattern? {
        guard eventBuffer.count >= 3 else { return nil }
        
        let reference = eventBuffer.last?.timestamp ?? Date()
        let last10Seconds = reference.addingTimeInterval(-10)
        let recentEvents = eventBuffer.filter { $0.timestamp >= last10Seconds }
        
        guard recentEvents.count >= 3 else { return nil }
        
        // Check for synchronized motion across multiple zones (include seismic/environmental types)
        let relevantEvents = recentEvents.filter { event in
            event.type.contains("motion") || event.type.contains("seismic") || event.type.contains("vibration")
        }
        guard relevantEvents.count >= 3 else { return nil }
        
        let uniqueZones = Set(relevantEvents.map { $0.location })
        
        // Check for environmental signatures first (more flexible)
        let hasSynchronizedShaking = relevantEvents.contains { event in
            if let pattern = event.metadata["pattern"] as? String {
                if pattern.contains("synchronized") || pattern.contains("shaking") || pattern.contains("vibrat") {
                    return true
                }
            }
            // Also check event type itself
            if event.type.contains("seismic") {
                return true
            }
            return false
        }
        
        let hasSubsonicAudio = recentEvents.contains { event in
            if event.type.contains("audio") || event.type.contains("seismic") {
                if let freq = event.metadata["frequency"] as? String, (freq.contains("subsonic") || freq.contains("low")) {
                    return true
                }
                if let rumble = event.metadata["rumble"] as? Bool, rumble {
                    return true
                }
            }
            return false
        }
        
        let hasRattlingDoors = recentEvents.contains { event in
            if event.type.contains("door") || event.type.contains("window") {
                if let rattling = event.metadata["rattling"] as? Bool, rattling {
                    return true
                }
                if let notOpened = event.metadata["not_opened"] as? Bool, notOpened {
                    return true
                }
            }
            return false
        }
        
        // If environmental signatures found, lower zone threshold to 3 (more sensitive)
        let minZones = (hasSynchronizedShaking || hasSubsonicAudio || hasRattlingDoors) ? 3 : 4
        
        // Environmental pattern: 3-4+ zones with motion at similar times (within 10 seconds for seismic delays)
        if uniqueZones.count >= minZones {
            // Check if events are synchronized (within 10 second window for seismic wave propagation)
            let timestamps = relevantEvents.map { $0.timestamp }
            guard let earliest = timestamps.min(), let latest = timestamps.max() else { return nil }
            let timespan = latest.timeIntervalSince(earliest)
            
            if timespan <= 10.0 {
                if hasSynchronizedShaking || hasSubsonicAudio || hasRattlingDoors {
                    return ChainPattern(
                        name: "environmental_event",
                        events: recentEvents,
                        threatDelta: -0.8,  // Major de-escalation
                        confidence: 0.90,
                        reasoning: "Synchronized motion across \(uniqueZones.count) zones in \(String(format: "%.1f", timespan))s + environmental signatures = earthquake/explosion, not intrusion"
                    )
                }
            }
        }
        
        return nil
    }
    
    /// Detect: Doorbell → Motion → Silence (10-30s) = Package Delivery
    private func detectDeliveryPattern() -> ChainPattern? {
        guard eventBuffer.count >= 2 else { return nil }
        
        // Look for doorbell followed by motion, then silence
        for i in 0..<(eventBuffer.count - 1) {
            let event1 = eventBuffer[i]
            let event2 = eventBuffer[i + 1]
            
            // Doorbell → Motion at same location
            if (event1.type.contains("doorbell") || event1.type.contains("chime")) &&
               event2.type.contains("motion") &&
               event1.location == event2.location {
                
                let timeDiff = event2.timestamp.timeIntervalSince(event1.timestamp)
                
                // 2-30 second gap is typical for package drop
                if timeDiff >= 2 && timeDiff <= 30 {
                    // Check for silence after (no more events at this location)
                    let subsequentEvents = eventBuffer.suffix(from: i + 2).filter { event in
                        event.location == event1.location && event.timestamp.timeIntervalSince(event2.timestamp) < 180
                    }
                    
                    // Pattern Evolution Check: If delivery detected but followed by suspicious activity
                    if !subsequentEvents.isEmpty {
                        for suspiciousEvent in subsequentEvents {
                            let duration = suspiciousEvent.metadata["duration"] as? Double ?? 0
                            let hasLoitering = (suspiciousEvent.metadata["pattern"] as? String ?? "").contains("loitering") || duration > 30
                            let hasPeering = suspiciousEvent.metadata["peering"] != nil
                            let hasTesting = suspiciousEvent.metadata["testing_handle"] != nil || suspiciousEvent.metadata["testing"] != nil
                            
                            if hasLoitering || hasPeering || hasTesting {
                                return ChainPattern(
                                    name: "suspicious_loitering",
                                    events: [event1, event2] + subsequentEvents,
                                    threatDelta: 0.4,  // Escalate from delivery
                                    confidence: 0.75,
                                    reasoning: "Started as delivery but evolved: loitering \(Int(duration))s + \(hasPeering ? "peering" : "")\(hasTesting ? "testing entry" : "") = possible casing"
                                )
                            }
                        }
                    }
                    
                    // If metadata indicates a presence conflict or explicit conflict flag, escalate
                    let eventMeta1 = event1.metadata
                    let eventMeta2 = event2.metadata
                    let conflictFlag = (eventMeta1["presence_conflict"] as? Bool) == true || (eventMeta2["presence_conflict"] as? Bool) == true || (eventMeta1["conflict_detected"] as? Bool) == true || (eventMeta2["conflict_detected"] as? Bool) == true

                    if conflictFlag {
                        return ChainPattern(
                            name: "suspicious_loitering",
                            events: [event1, event2],
                            threatDelta: 0.35, // escalate
                            confidence: 0.80,
                            reasoning: "Delivery-like interaction with presence conflict or detection flags - treat as suspicious"
                        )
                    }

                    if subsequentEvents.isEmpty || subsequentEvents.allSatisfy({ $0.timestamp.timeIntervalSince(event2.timestamp) >= 20 }) {
                        return ChainPattern(
                            name: "package_delivery",
                            events: [event1, event2],
                            threatDelta: -0.4,  // Reduce threat
                            confidence: 0.85,
                            reasoning: "Doorbell + quick motion + silence = likely package delivery"
                        )
                    }
                }
            }
        }
        
        return nil
    }
    
    /// Detect: Package → Person → Person (leaving) within 20–120s at the same entry
    private func detectDeliveryRhythm() -> ChainPattern? {
        guard eventBuffer.count >= 3 else { return nil }
        for i in 0..<(eventBuffer.count - 2) {
            let e1 = eventBuffer[i]
            let e2 = eventBuffer[i + 1]
            let e3 = eventBuffer[i + 2]
            guard e1.type.contains("package") else { continue }
            guard e2.type.contains("person") || e2.type.contains("face") || e2.type.contains("motion") else { continue }
            guard e3.type.contains("person") || e3.type.contains("motion") else { continue }
            guard e2.location == e1.location && e3.location == e1.location else { continue }
            let t12 = e2.timestamp.timeIntervalSince(e1.timestamp)
            let t23 = e3.timestamp.timeIntervalSince(e2.timestamp)
            guard t12 >= 20 && t12 <= 120 && t23 >= 5 && t23 <= 120 else { continue }
            let dir = (e3.metadata["direction"] as? String)?.lowercased()
            let leaving = dir == "leaving" || (e3.metadata["duration"] as? Double ?? 0) <= 15
            if leaving {
                return ChainPattern(
                    name: "delivery_rhythm",
                    events: [e1, e2, e3],
                    threatDelta: -0.35,
                    confidence: 0.80,
                    reasoning: "Package drop followed by brief presence and departure"
                )
            }
        }
        return nil
    }
    
    /// Detect: Multi-zone simultaneity within 0–20s window
    private func detectMultiZoneSimultaneity() -> ChainPattern? {
        guard eventBuffer.count >= 2 else { return nil }
        let reference = eventBuffer.last?.timestamp ?? Date()
        let last20 = reference.addingTimeInterval(-20)
        let recent = eventBuffer.filter { $0.timestamp >= last20 }
        let zones = Set(recent.map { $0.location })
        if zones.count >= 2 {
            return ChainPattern(
                name: "multi_zone_simultaneity",
                events: recent,
                threatDelta: 0.35,
                confidence: 0.80,
                reasoning: "Simultaneous activity across \(zones.count) zones within 20s"
            )
        }
        return nil
    }
    
    /// Detect: Motion → Door → Motion (continuing) = Potential Intrusion
    private func detectIntrusionPattern() -> ChainPattern? {
        guard eventBuffer.count >= 3 else { return nil }
        
        for i in 0..<(eventBuffer.count - 2) {
            let event1 = eventBuffer[i]
            let event2 = eventBuffer[i + 1]
            let event3 = eventBuffer[i + 2]
            
            // Motion → Door → Motion (continuing activity)
            if event1.type.contains("motion") &&
               (event2.type.contains("door") || event2.type.contains("window")) &&
               event3.type.contains("motion") {
                
                let time12 = event2.timestamp.timeIntervalSince(event1.timestamp)
                let time23 = event3.timestamp.timeIntervalSince(event2.timestamp)
                
                // Events within 30 seconds
                if time12 <= 30 && time23 <= 30 {
                    return ChainPattern(
                        name: "intrusion_sequence",
                        events: [event1, event2, event3],
                        threatDelta: 0.5,  // Increase threat
                        confidence: 0.90,
                        reasoning: "Motion + door/window + continued motion = intrusion pattern"
                    )
                }
            }
        }
        
        return nil
    }
    
    /// Detect: Approach (exterior motion) → Door/Window → Interior roam across multiple zones (methodical movement)
    /// Uses TemporalPhysics windows with exponential decay for robustness on slower intrusions
    private func detectIntrusionRoamPattern() -> ChainPattern? {
        guard !eventBuffer.isEmpty else { return nil }
        let reference = eventBuffer.last!.timestamp
        
        // Consider recent events within maxEventAge
        let cutoff = reference.addingTimeInterval(-TemporalPhysics.maxEventAge)
        let recent = eventBuffer.filter { $0.timestamp >= cutoff }
        guard recent.count >= 3 else { return nil }
        
        // Helper: classify interior vs exterior by location keywords
        let interiorKeywords = ["living", "hall", "kitchen", "bed", "office", "stairs", "dining"]
        func isInterior(_ loc: String) -> Bool {
            let l = loc.lowercased()
            return interiorKeywords.contains(where: { l.contains($0) })
        }
        
        // Find door/window pivot, with approach motion prior and interior roaming after
        for (idx, e) in recent.enumerated() where (e.type.contains("door") || e.type.contains("window") || e.type.contains("contact")) {
            // Prior approach motion within rapidTransitionWindow
            let priorWindowStart = e.timestamp.addingTimeInterval(-TemporalPhysics.rapidTransitionWindow)
            let hadApproach = recent.prefix(idx).contains { pe in
                pe.type.contains("motion") && pe.timestamp >= priorWindowStart
            }
            guard hadApproach else { continue }
            
            // Post interior roaming: accumulate interior motion in multiple distinct zones
            let postWindowEnd = e.timestamp.addingTimeInterval(TemporalPhysics.stealthMovementWindow)
            let post = recent.suffix(from: idx + 1).filter { $0.timestamp <= postWindowEnd && $0.type.contains("motion") }
            guard !post.isEmpty else { continue }
            
            var interiorZones: [String: Double] = [:]
            for p in post {
                let loc = p.location
                if isInterior(loc) {
                    // Exponential relevance by age
                    let w = calculateEventRelevance(p, relativeTo: reference)
                    if w > 0.01 { interiorZones[loc, default: 0.0] += w * max(0.5, p.confidence) }
                }
            }
            let distinctInterior = interiorZones.keys.count
            let totalWeight = interiorZones.values.reduce(0, +)
            
            // Heuristic: 2+ interior zones with sufficient cumulative weight indicates roaming
            if distinctInterior >= 2 && totalWeight > 0.9 {
                let seq = buildSequenceAround(pivotIndex: idx, in: recent)
                return ChainPattern(
                    name: "intrusion_roam",
                    events: seq,
                    threatDelta: min(0.7, 0.4 + totalWeight * 0.2),
                    confidence: min(0.95, 0.7 + Double(min(1.0, totalWeight)) * 0.25),
                    reasoning: "Approach → door/window → interior roaming across \(distinctInterior) zones"
                )
            }
        }
        return nil
    }
    
    /// Build a concise sequence of events around a door/window pivot for reporting
    private func buildSequenceAround(pivotIndex: Int, in events: [SecurityEvent]) -> [SecurityEvent] {
        var seq: [SecurityEvent] = []
        // Take one prior approach motion if available
        if pivotIndex > 0 {
            let prior = events[0..<pivotIndex].last { $0.type.contains("motion") }
            if let prior = prior { seq.append(prior) }
        }
        // Pivot (door/window)
        seq.append(events[pivotIndex])
        // Add up to first two interior motions after pivot
        let post = events.suffix(from: min(pivotIndex + 1, events.count)).filter { $0.type.contains("motion") }
        for p in post.prefix(2) { seq.append(p) }
        return seq
    }
    
    /// Detect: Multiple door/window events in short time = Forced Entry
    private func detectForcedEntryPattern() -> ChainPattern? {
        let reference = eventBuffer.last?.timestamp ?? Date()
        let last15Seconds = reference.addingTimeInterval(-15)
        let recentDoorEvents = eventBuffer.filter { event in
            (event.type.contains("door") || event.type.contains("window")) &&
            event.timestamp >= last15Seconds
        }
        
        // 3+ door/window events in 15 seconds = forced entry attempt
        if recentDoorEvents.count >= 3 {
            return ChainPattern(
                name: "forced_entry",
                events: recentDoorEvents,
                threatDelta: 0.8,  // Critical threat increase
                confidence: 0.92,
                reasoning: "\(recentDoorEvents.count) door/window events in 15s = forced entry attempt"
            )
        }
        
        return nil
    }
    
    /// Detect: Glass Break → Motion = Active Break-In
    private func detectBreakInPattern() -> ChainPattern? {
        guard eventBuffer.count >= 2 else { return nil }
        
        for i in 0..<(eventBuffer.count - 1) {
            let event1 = eventBuffer[i]
            let event2 = eventBuffer[i + 1]
            
            // Glass break followed by motion
            if event1.type.contains("glass") && event2.type.contains("motion") {
                let timeDiff = event2.timestamp.timeIntervalSince(event1.timestamp)
                
                // Within 20 seconds
                if timeDiff <= 20 {
                    return ChainPattern(
                        name: "active_break_in",
                        events: [event1, event2],
                        threatDelta: 0.7,  // Critical threat increase
                        confidence: 0.95,
                        reasoning: "Glass break + motion = active break-in in progress"
                    )
                }
            }
        }
        
        return nil
    }
    
    /// Detect: Motion in multiple zones in sequence = Prowler
    /// Uses adaptive temporal windows with exponential decay (not fixed 60s cutoff)
    private func detectProwlerPattern() -> ChainPattern? {
        let reference = eventBuffer.last?.timestamp ?? Date()
        let recentMotion = eventBuffer.filter { $0.type.contains("motion") }
        
        // Calculate weighted zone count using temporal relevance
        var weightedZones: [String: Double] = [:]
        for event in recentMotion {
            let weight = calculateEventRelevance(event, relativeTo: reference)
            if weight > 0.01 {  // Only consider events with >1% relevance
                let location = event.location
                weightedZones[location, default: 0.0] += weight * event.confidence
            }
        }
        
        // 🔧 FIX 4: Add tool detection and counter-surveillance detection
        var toolScore = 0.0
        var counterSurveillanceScore = 0.0
        
        // Check all events for tool indicators
        for event in eventBuffer {
            let metadata = event.metadata
            // Tool detection
            if let tool = metadata["tool"] as? String, !tool.isEmpty {
                toolScore += 0.3
            }
            if metadata["tool_marks"] as? Bool == true {
                toolScore += 0.2
            }
            if metadata["pry_bar"] as? Bool == true {
                toolScore += 0.4
            }
            if metadata["crowbar"] as? Bool == true {
                toolScore += 0.4
            }
            
            // Counter-surveillance detection
            if metadata["testing_sensors"] as? Bool == true {
                counterSurveillanceScore += 0.3
            }
            if metadata["avoiding_cameras"] as? Bool == true {
                counterSurveillanceScore += 0.2
            }
            if metadata["peering"] as? Bool == true {
                counterSurveillanceScore += 0.1
            }
            if metadata["checking_locks"] as? Bool == true {
                counterSurveillanceScore += 0.2
            }
            if metadata["attempting_entry"] as? Bool == true {
                counterSurveillanceScore += 0.3
            }
        }
        
        // Prowler = 2+ zones with combined weighted score > 1.5
        // Adapts to fast (30s) and slow (10 min) prowlers automatically
        let totalZoneWeight = weightedZones.values.reduce(0, +)
        let totalThreatScore = totalZoneWeight + toolScore + counterSurveillanceScore
        
        if weightedZones.count >= 2 && totalThreatScore > 1.5 {
            var reasoning = "Motion across \(weightedZones.count) zones with weighted confidence \(String(format: "%.2f", totalZoneWeight))"
            if toolScore > 0 {
                reasoning += ", tools detected (+\(String(format: "%.1f", toolScore)))"
            }
            if counterSurveillanceScore > 0 {
                reasoning += ", counter-surveillance behavior (+\(String(format: "%.1f", counterSurveillanceScore)))"
            }
            
            return ChainPattern(
                name: "prowler_activity",
                events: recentMotion,
                threatDelta: min(0.80, totalThreatScore * 0.25),  // Increased from 0.65 to 0.80, better scaling
                confidence: min(0.95, totalThreatScore / Double(weightedZones.count)),
                reasoning: reasoning
            )
        }
        
        return nil
    }
    
    /// Calculate event relevance using exponential decay
    /// Recent events have high weight, older events decay smoothly
    /// - Parameters:
    ///   - event: The security event to evaluate
    ///   - reference: Reference timestamp (usually most recent event)
    /// - Returns: Relevance score (0.0 to 1.0)
    private func calculateEventRelevance(_ event: SecurityEvent, relativeTo reference: Date) -> Double {
        let age = reference.timeIntervalSince(event.timestamp)
        
        // Exponential decay with 2-minute half-life
        // Events lose 50% relevance every 2 minutes
        let halfLife = TemporalPhysics.eventRelevanceHalfLife  // 120s
        let relevance = exp(-age * log(2.0) / halfLife)
        
        // Events older than 10 minutes contribute <1% weight
        return max(0.0, relevance)
    }
    
    // MARK: - Advanced Pattern Detection
    
    /// Detect: Low confidence + pet metadata + daytime = Pet False Positive
    private func detectPetFalsePositivePattern() -> ChainPattern? {
        let reference = eventBuffer.last?.timestamp ?? Date()
        let last30Seconds = reference.addingTimeInterval(-30)
        let recentEvents = eventBuffer.filter { $0.timestamp >= last30Seconds }
        
        // Look for low confidence motion events with pet indicators OR just rapid low-conf bursts in daytime
        let lowConfMotion = recentEvents.filter { event in
            event.confidence < 0.4 && event.type.contains("motion")
        }
        
        // Check if events have explicit pet metadata
        let hasPetMetadata = lowConfMotion.contains { event in
            event.metadata["pet"] != nil || event.type.contains("pet")
        }
        
        // Trigger if: (a) explicit pet metadata OR (b) 3+ rapid low-conf bursts in daytime (implies pet/wind)
        if lowConfMotion.count >= 2 {
            let hour = Calendar.current.component(.hour, from: reference)
            let isDaytime = hour >= 6 && hour < 22
            
            if isDaytime && (hasPetMetadata || lowConfMotion.count >= 3) {
                let avgConf = lowConfMotion.map { $0.confidence }.reduce(0, +) / Double(lowConfMotion.count)
                return ChainPattern(
                    name: "pet_false_positive",
                    events: lowConfMotion,
                    threatDelta: -0.6,  // Strong de-escalation
                    confidence: 0.85,
                    reasoning: "Low-conf motion bursts (\(lowConfMotion.count) events, avg conf \(String(format: "%.2f", avgConf))) in daytime = likely pet/wind false positive"
                )
            }
        }
        
        return nil
    }
    
    /// Detect: High variance in confidence = Oscillating Signal
    private func detectOscillatingSignalPattern() -> ChainPattern? {
        guard eventBuffer.count >= 3 else { return nil }
        
        let reference = eventBuffer.last?.timestamp ?? Date()
        let last60Seconds = reference.addingTimeInterval(-60)
        let recentEvents = eventBuffer.filter { $0.timestamp >= last60Seconds }
        
        guard recentEvents.count >= 3 else { return nil }
        
        // Calculate variance in confidence values
        let confidences = recentEvents.map { $0.confidence }
        let variance = calculateVariance(confidences)
        
        // High variance (> 0.5) suggests oscillating signals
        if variance > 0.5 {
            // Check for rapid high-to-low swings
            var hasOscillation = false
            for i in 0..<(confidences.count - 1) {
                let diff = abs(confidences[i] - confidences[i + 1])
                if diff > 0.5 {  // Swing of more than 50%
                    hasOscillation = true
                    break
                }
            }
            
            if hasOscillation {
                return ChainPattern(
                    name: "oscillating_loop",
                    events: recentEvents,
                    threatDelta: -0.2,  // Moderate de-escalation (possible failure)
                    confidence: 0.70,
                    reasoning: "Confidence oscillation (variance \(String(format: "%.0f%%", variance * 100))) in \(recentEvents.count) events = possible sensor failure"
                )
            }
        }
        
        return nil
    }
    
    /// Detect: Known face + late night + erratic pattern = Erratic Return
    private func detectErraticReturnPattern() -> ChainPattern? {
        guard let lastEvent = eventBuffer.last else { return nil }
        
        let reference = lastEvent.timestamp
        let last30Seconds = reference.addingTimeInterval(-30)
        let recentEvents = eventBuffer.filter { $0.timestamp >= last30Seconds }
        
        // Check for known face detection
        let hasKnownFace = recentEvents.contains { event in
            if let face = event.metadata["face"] as? String {
                return face.lowercased() == "known"
            }
            if let known = event.metadata["known"] as? Int {
                return known == 1
            }
            return event.type.contains("face") && event.confidence > 0.6
        }
        
        // Check for erratic motion pattern
        let hasErraticMotion = recentEvents.contains { event in
            if let pattern = event.metadata["pattern"] as? String {
                return pattern.contains("erratic")
            }
            if let bursts = event.metadata["bursts"] as? Int {
                return bursts == 1
            }
            return false
        }
        
        // Check if it's late night (23:00 - 05:00)
        let hour = Calendar.current.component(.hour, from: reference)
        let isLateNight = hour >= 23 || hour < 5
        
        if hasKnownFace && hasErraticMotion && isLateNight {
            return ChainPattern(
                name: "erratic_return",
                events: recentEvents,
                threatDelta: 0.0,  // Neutral (known but unusual pattern)
                confidence: 0.65,
                reasoning: "Known face + erratic movement at late hour (\(hour):00) = unusual but likely familiar"
            )
        }
        
        return nil
    }
    
    /// Detect: Rapid high-to-zero confidence swings = Sensor Failure
    private func detectSensorFailurePattern() -> ChainPattern? {
        guard eventBuffer.count >= 3 else { return nil }
        
        let reference = eventBuffer.last?.timestamp ?? Date()
        let last60Seconds = reference.addingTimeInterval(-60)
        let recentEvents = eventBuffer.filter { $0.timestamp >= last60Seconds }
        
        guard recentEvents.count >= 3 else { return nil }
        
        // Look for pattern: high conf → zero/very low conf → high conf
        var failureSequences = 0
        for i in 0..<(recentEvents.count - 2) {
            let conf1 = recentEvents[i].confidence
            let conf2 = recentEvents[i + 1].confidence
            let conf3 = recentEvents[i + 2].confidence
            
            // High → Low → High pattern
            if conf1 > 0.7 && conf2 < 0.2 && conf3 > 0.7 {
                failureSequences += 1
            }
        }
        
        if failureSequences >= 1 {
            return ChainPattern(
                name: "sensor_failure",
                events: recentEvents,
                threatDelta: -0.3,  // Moderate de-escalation
                confidence: 0.75,
                reasoning: "\(failureSequences) high-zero-high sequences detected = likely sensor malfunction"
            )
        }
        
        return nil
    }
    
    /// Detect: Motion at one location + silence at correlated location = Multi-Device Conflict
    private func detectMultiDeviceConflictPattern() -> ChainPattern? {
        guard eventBuffer.count >= 2 else { return nil }
        
        let reference = eventBuffer.last?.timestamp ?? Date()
        let last30Seconds = reference.addingTimeInterval(-30)
        let recentEvents = eventBuffer.filter { $0.timestamp >= last30Seconds }
        
        // Get unique locations with their max confidence
        var locationConfidence: [String: Double] = [:]
        for event in recentEvents {
            let currentMax = locationConfidence[event.location] ?? 0.0
            locationConfidence[event.location] = max(currentMax, event.confidence)
        }
        
        // Check for mismatch: one location with high conf, another with zero/very low
        let locations = Array(locationConfidence.keys)
        if locations.count >= 2 {
            for i in 0..<locations.count {
                for j in (i+1)..<locations.count {
                    let conf1 = locationConfidence[locations[i]] ?? 0.0
                    let conf2 = locationConfidence[locations[j]] ?? 0.0
                    
                    // One high, one very low = conflict
                    if (conf1 > 0.6 && conf2 < 0.2) || (conf2 > 0.6 && conf1 < 0.2) {
                        return ChainPattern(
                            name: "multi_device_conflict",
                            events: recentEvents,
                            threatDelta: -0.15,  // Slight de-escalation (correlation issue)
                            confidence: 0.68,
                            reasoning: "Motion at \(locations[i]) (conf \(String(format: "%.1f", conf1))) vs \(locations[j]) (conf \(String(format: "%.1f", conf2))) = sensor correlation failure"
                        )
                    }
                }
            }
        }
        
        return nil
    }
    
    // MARK: - Helper Methods
    
    // ✅ ADD: Bayesian session boundary
    private func shouldStartNewSession(
        lastEventTime: Date,
        newEventTime: Date,
        sameLocation: Bool
    ) -> Bool {
        let timeDiff = newEventTime.timeIntervalSince(lastEventTime)
        let prior = 0.30
        
        var likelihood = 0.50
        if timeDiff > 120.0 { likelihood += 0.30 }  // >2 min = new session
        if !sameLocation { likelihood += 0.40 }     // Different zone = new session
        
        let num = likelihood * prior
        let den = num + ((1.0 - likelihood) * (1.0 - prior))
        let posterior = den > 0 ? (num / den) : prior
        
        return posterior > 0.60
    }
    
    // ✅ ADD: Process event into sessions
    private func handleEventIntoSessions(
        _ e: SecurityEvent,
        homeMode: HomeMode,
        isNight: Bool
    ) -> ChainPattern? {
        
        let groupId = getSessionGroupId(for: e.location)  // ✅ FIX #2: Map to group
        
        if var acc = sessionsByCamera[groupId] {
            let sameLoc = acc.zoneSet.contains(e.location)
            
            if shouldStartNewSession(lastEventTime: acc.lastAt, newEventTime: e.timestamp, sameLocation: sameLoc) {
                // Emit classification for closed session - STORE IT instead of returning immediately
                let classification = classifySession(acc, homeMode: homeMode, isNight: isNight)
                pendingClassifications.append(classification)
                
                // Start new session
                sessionsByCamera[groupId] = SessionAccumulator(
                    cameraId: groupId,
                    startedAt: e.timestamp,
                    lastAt: e.timestamp
                )
                sessionsByCamera[groupId]?.add(e)
                return nil  // Don't return immediately - wait for flush
            } else {
                // Add to existing session
                acc.add(e)
                sessionsByCamera[groupId] = acc
                return nil
            }
        } else {
            // Start new session
            var newAcc = SessionAccumulator(
                cameraId: groupId,
                startedAt: e.timestamp,
                lastAt: e.timestamp
            )
            newAcc.add(e)
            sessionsByCamera[groupId] = newAcc
            return nil
        }
    }
    
    // ✅ ADD: Flush open sessions
    private func flushOpenSessions(
        homeMode: HomeMode,
        isNight: Bool
    ) -> [ChainPattern] {
        // ✅ NEW: Include classifications that were emitted during analyze calls
        var allPatterns = pendingClassifications
        
        // Add classifications from remaining open sessions
        let remainingPatterns = sessionsByCamera.values.map { 
            classifySession($0, homeMode: homeMode, isNight: isNight) 
        }
        allPatterns.append(contentsOf: remainingPatterns)
        
        // Clear for next cycle
        sessionsByCamera.removeAll()
        pendingClassifications.removeAll()
        
        return allPatterns
    }
    
    // ✅ ADD: V1.1 Helper - Map camera location to group for session continuity
    private func getSessionGroupId(for location: String) -> String {
        // ✅ FIX #2: Use camera grouping to join related locations into one session
        // Example mapping: ["front_door": "front_entry", "backyard": "rear_entry"]
        return config.cameraGroupById[location] ?? location
    }
    
    // ✅ ADD: V1.1 Helper - Calculate delivery evidence with decay
    private func calculateDeliveryEvidence(_ acc: SessionAccumulator, now: Date) -> Double {
        func decay(_ t: Date?) -> Double {
            guard let t = t else { return 0.0 }
            let dt = now.timeIntervalSince(t)
            return exp(-dt / config.deliveryTauSeconds)
        }
        
        let dBell = decay(acc.lastDoorbellTime)
        let dPkg = decay(acc.lastPackageTime)
        let dUniform = 0.15 * decay(acc.lastUniformTime)
        
        return min(1.0, max(dBell, dPkg) + dUniform)
    }
    
    // ✅ ADD: V1.1 Helper - Calculate intrusion score (night + multi-zone)
    private func calculateIntrusionScore(_ acc: SessionAccumulator, isNight: Bool, homeMode: HomeMode) -> Double {
        var score = 0.0
        
        if isNight { score += 0.8 }
        if acc.zoneCount >= 2 { score += 0.4 }
        if acc.span >= 45 { score += 0.4 }
        let nearEntry = acc.zoneSet.contains { $0 == "front_door" || $0 == "side_door" || $0 == "side_gate" }
        if nearEntry { score += 0.3 }
        
        // Friendly signals reduce intrusion score
        if acc.lastDoorbellTime != nil { score -= 0.5 }
        if acc.eventTypes["known_face", default: 0] > 0 { score -= 0.4 }
        if acc.eventTypes["pet", default: 0] > 0 { score -= 0.3 }
        
        return max(0.0, score)
    }
    
    // ✅ ADD: V1.1 Helper - Evaluate delivery based on evidence
    private func shouldClassifyAsDelivery(_ evidence: Double) -> Bool {
        guard config.v1_1_deliveryEvidenceEnabled else { return false }
        // V1.1 Update: Require explicit delivery signals (doorbell/package) to be present
        // Don't rely purely on evidence decay which can produce false positives
        return evidence >= config.deliveryThreshold
    }
    
    // ✅ ADD: Delivery-first scoring with Bayesian + friendly signal bias
    private func classifySession(
        _ acc: SessionAccumulator,
        homeMode: HomeMode,
        isNight: Bool
    ) -> ChainPattern {
        
        // Score candidate patterns
        let candidates = ["package_delivery", "package_theft", "package_retrieval", "intrusion_roam", "suspicious_loitering", "prowler_activity"]
        var scores: [String: Double] = [:]
        
        for pattern in candidates {
            let score = bayesScorer.calculatePatternProbability(
                pattern: pattern,
                eventCount: acc.eventCount,
                timeSpan: acc.span,
                zoneCount: acc.zoneCount,
                homeMode: homeMode,
                isNight: isNight,
                avgConfidence: acc.avgConfidence
            )
            scores[pattern] = score
        }
        
        // ✅ FRIENDLY-SIGNAL BIAS: require doorbell OR package (+ person for delivery confidence)
        _ = acc.eventTypes["person", default: 0] > 0  // unused but kept for clarity
        _ = acc.eventTypes["doorbell", default: 0] > 0  // unused
            || acc.eventTypes["doorbell_chime", default: 0] > 0
        _ = acc.eventTypes["package", default: 0] > 0  // unused
        
        // ✅ V1.1: Use evidence-based delivery classification
        // CRITICAL: Check for explicit delivery signals first - person alone should NOT trigger delivery
        let hasExplicitSignal = acc.lastDoorbellTime != nil || acc.lastPackageTime != nil
        let deliveryEvidence = hasExplicitSignal ? calculateDeliveryEvidence(acc, now: acc.lastAt) : 0.0
        let isDelivery = shouldClassifyAsDelivery(deliveryEvidence)
        
        if isDelivery {
            scores["package_delivery"] = min(1.0, (scores["package_delivery"] ?? 0.0) + 0.20)
            scores["intrusion_roam"] = max(0.0, (scores["intrusion_roam"] ?? 0.0) - 0.20)
        } else if !hasExplicitSignal && !acc.hasPackage {
            // ✅ FIX #1: REFINED - Suppress delivery ONLY for person-only sessions
            // Don't suppress if package was ever detected (even if old) - could be retrieval
            scores["package_delivery"] = max(0.0, (scores["package_delivery"] ?? 0.0) - config.deliverySuppressionNoExplicit)
        }
        
        // ✅ V1.1: Calculate intrusion score (night + multi-zone)
        if config.v1_1_intrusionScoringEnabled {
            let intrusionScore = calculateIntrusionScore(acc, isNight: isNight, homeMode: homeMode)
            let threshold = (homeMode == .away) ? config.intrusionScoreThresholdAway : config.intrusionScoreThresholdHome
            if intrusionScore >= threshold {
                scores["intrusion_roam"] = min(1.0, (scores["intrusion_roam"] ?? 0.0) + 0.25)
                scores["package_delivery"] = max(0.0, (scores["package_delivery"] ?? 0.0) - 0.25)
            }
        }
        
        // ✅ V1.1: Package lifecycle - detect theft vs benign retrieval
        if config.v1_1_theftDetectionEnabled && acc.hasPackage {
            if acc.eventTypes["package_removed", default: 0] > 0 {
                let isKnownRetrieval = acc.eventTypes["known_face", default: 0] > 0
                if let deliveredAt = acc.packageDeliveredAt {
                    let timeSinceDelivery = acc.lastAt.timeIntervalSince(deliveredAt)
                    if !isKnownRetrieval && timeSinceDelivery >= config.packageTheftGraceSeconds {
                        // Unknown person removing package after grace period = theft
                        scores["package_theft"] = 0.9
                        scores["package_delivery"] = max(0.0, (scores["package_delivery"] ?? 0.0) - 0.30)
                    } else if isKnownRetrieval {
                        // ✅ FIX #3: Known person retrieving = benign retrieval
                        scores["package_retrieval"] = 0.85
                        scores["package_delivery"] = max(0.0, (scores["package_delivery"] ?? 0.0) - 0.10)
                    }
                }
            }
        }
        
        // Choose best pattern
        let best = scores.max(by: { $0.value < $1.value })?.key ?? "suspicious_loitering"
        var bestScore = scores[best] ?? 0.5
        
        // ✅ Blend with learned reliability (from PatternLearner)
        if let learned = PatternLearner.shared.getReliability(for: best) {
            bestScore = (bestScore * 0.7) + (learned * 0.3)
        }
        
        // Get threat delta
        let threatDelta = getThreatDelta(pattern: best, score: bestScore)
        
        // Return classification
        return ChainPattern(
            name: best,
            events: [],
            threatDelta: threatDelta,
            confidence: bestScore,
            reasoning: "Session: \(best) (probability \(String(format: "%.2f", bestScore)))"
        )
    }
    
    // ✅ ADD: Map pattern to threat delta
    private func getThreatDelta(pattern: String, score: Double) -> Double {
        switch pattern.lowercased() {
        case "package_delivery": return -0.6  // De-escalate
        case "package_retrieval": return -0.5  // ✅ FIX #3: Benign retrieval
        case "package_theft": return 0.8  // ✅ FIX #3: Escalate theft
        case "suspicious_loitering": return 0.3
        case "prowler_activity": return 0.5
        case "intrusion_roam": return 0.7
        default: return 0.0
        }
    }
    
    /// Calculate variance of an array of values
    private func calculateVariance(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let mean = values.reduce(0, +) / Double(values.count)
        let squaredDiffs = values.map { pow($0 - mean, 2) }
        return squaredDiffs.reduce(0, +) / Double(values.count)
    }
}





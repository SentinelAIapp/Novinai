//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// CleanEventProcessor.swift
// Simple, efficient event processing pipeline
//

import Foundation

/// Clean event processing pipeline
public class CleanEventProcessor {
    
    // MARK: - Components
    private let validator = EventValidator()
    private let enricher = EventEnricher()
    private let deduplicator = SimpleEventDeduplicator()
    private let aggregator = EventAggregator()
    
    public init() {}
    
    /// Process a batch of events
    public func processEvents(_ rawEvents: [RawEvent]) -> ProcessedEventBatch {
        
        // Step 1: Validate events
        let validEvents = rawEvents.compactMap { validator.validate($0) }
        
        // Step 2: Enrich with context
        let enrichedEvents = validEvents.map { enricher.enrich($0) }
        
        // Step 3: Remove duplicates
        let uniqueEvents = deduplicator.deduplicate(enrichedEvents)
        
        // Step 4: Aggregate related events
        let aggregatedEvents = aggregator.aggregate(uniqueEvents)
        
        return ProcessedEventBatch(
            events: aggregatedEvents,
            originalCount: rawEvents.count,
            processedCount: aggregatedEvents.count,
            timestamp: Date()
        )
    }
    
    /// Process single event (convenience method)
    public func processEvent(_ rawEvent: RawEvent) -> SimpleSecurityEvent? {
        let batch = processEvents([rawEvent])
        return batch.events.first
    }
}

// MARK: - Event Validator

class EventValidator {
    
    func validate(_ rawEvent: RawEvent) -> SimpleSecurityEvent? {
        
        // Basic validation
        guard !rawEvent.type.isEmpty else { return nil }
        guard rawEvent.confidence >= 0.0 && rawEvent.confidence <= 1.0 else { return nil }
        guard rawEvent.timestamp <= Date() else { return nil } // No future events
        
        // Type validation
        let validTypes = ["motion", "door", "window", "person", "glass_break", "smoke", "fire", "sound"]
        guard validTypes.contains(rawEvent.type.lowercased()) else { return nil }
        
        return SimpleSecurityEvent(
            type: rawEvent.type.lowercased(),
            timestamp: rawEvent.timestamp,
            location: rawEvent.location,
            confidence: rawEvent.confidence,
            metadata: rawEvent.metadata
        )
    }
}

// MARK: - Event Enricher

class EventEnricher {
    
    func enrich(_ event: SimpleSecurityEvent) -> SimpleSecurityEvent {
        var enrichedMetadata = event.metadata
        
        // Add time-based context
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: event.timestamp)
        let dayOfWeek = calendar.component(.weekday, from: event.timestamp)
        
        enrichedMetadata["hour"] = hour
        enrichedMetadata["day_of_week"] = dayOfWeek
        enrichedMetadata["is_weekend"] = (dayOfWeek == 1 || dayOfWeek == 7)
        enrichedMetadata["time_period"] = getTimePeriod(hour: hour)
        
        // Add location context
        if let location = event.location {
            enrichedMetadata["location_type"] = getLocationType(location)
            enrichedMetadata["is_entry_point"] = isEntryPoint(location)
        }
        
        // Add event severity
        enrichedMetadata["base_severity"] = getBaseSeverity(for: event.type)
        
        return SimpleSecurityEvent(
            type: event.type,
            timestamp: event.timestamp,
            location: event.location,
            confidence: event.confidence,
            metadata: enrichedMetadata
        )
    }
    
    private func getTimePeriod(hour: Int) -> String {
        switch hour {
        case 6..<12: return "morning"
        case 12..<17: return "afternoon"
        case 17..<22: return "evening"
        default: return "night"
        }
    }
    
    private func getLocationType(_ location: String) -> String {
        let location = location.lowercased()
        
        if location.contains("door") || location.contains("entrance") {
            return "entry"
        } else if location.contains("window") {
            return "window"
        } else if location.contains("yard") || location.contains("garden") {
            return "exterior"
        } else {
            return "interior"
        }
    }
    
    private func isEntryPoint(_ location: String) -> Bool {
        let location = location.lowercased()
        return location.contains("door") || location.contains("window") || location.contains("entrance")
    }
    
    private func getBaseSeverity(for eventType: String) -> Double {
        switch eventType.lowercased() {
        case "motion": return 0.2
        case "door", "window": return 0.4
        case "person": return 0.5
        case "sound": return 0.3
        case "glass_break": return 0.8
        case "smoke", "fire": return 0.9
        default: return 0.3
        }
    }
}

// MARK: - Event Deduplicator

class SimpleEventDeduplicator {
    
    private var recentEvents: [EventFingerprint] = []
    private let maxRecentEvents = 100
    private let deduplicationWindow: TimeInterval = 30.0 // 30 seconds
    
    // ✅ ADD: Cross-type equivalence
    private func areTypesEquivalent(_ a: String, _ b: String) -> Bool {
        // ✅ motion + person = same person (don't escalate!)
        switch (a.lowercased(), b.lowercased()) {
        case ("motion", "person"), ("person", "motion"):
            return true
        case ("motion", "motion"), ("person", "person"):
            return true
        case ("door_open", "contact_open"), ("contact_open", "door_open"):
            return true
        case ("door_close", "contact_close"), ("contact_close", "door_close"):
            return true
        default:
            return a.lowercased() == b.lowercased()
        }
    }
    
    // ✅ ADD: Bayesian duplicate probability
    private func isDuplicateProbability(
        _ a: EventFingerprint,
        _ b: EventFingerprint,
        dedupeWindowSeconds: Double = 30.0
    ) -> Double {
        // ✅ Bayesian posterior: P(same event | features)
        
        let typeMatch = areTypesEquivalent(a.type, b.type) ? 1.0 : 0.0
        let locMatch = (a.location == b.location) ? 1.0 : 0.0
        
        let timeDiff = abs(a.timestamp.timeIntervalSince(b.timestamp))
        let timeMatch: Double = timeDiff <= dedupeWindowSeconds 
            ? (1.0 - min(1.0, timeDiff / dedupeWindowSeconds)) 
            : 0.0
        
        let confDiff = abs(a.confidence - b.confidence)
        let confMatch: Double = confDiff <= 0.12 
            ? (1.0 - min(1.0, confDiff / 0.12)) 
            : 0.0
        
        // Likelihood proxy (simple average)
        let likelihood = (typeMatch + locMatch + timeMatch + confMatch) / 4.0
        
        // Bayesian update: P(dup | features)
        let prior = 0.5
        let numerator = likelihood * prior
        let denom = numerator + ((1.0 - likelihood) * (1.0 - prior))
        
        return denom > 0 ? numerator / denom : prior
    }
    
    // ✅ ADD: Merge helper
    private func mergeOrReplace(recent: inout EventFingerprint, with new: EventFingerprint, preferNew: Bool) {
        if preferNew {
            // Keep the new fingerprint (has better confidence)
            recent = new
        }
        // If not preferNew, keep the recent one (no changes needed)
    }
    
    func deduplicate(_ events: [SimpleSecurityEvent]) -> [SimpleSecurityEvent] {
        var uniqueEvents: [SimpleSecurityEvent] = []
        
        for event in events {
            let fingerprint = createFingerprint(for: event)
            
            if !isDuplicate(fingerprint) {
                uniqueEvents.append(event)
                addToRecent(fingerprint)
            }
        }
        
        // Clean old events
        cleanOldEvents()
        
        return uniqueEvents
    }
    
    private func createFingerprint(for event: SimpleSecurityEvent) -> EventFingerprint {
        return EventFingerprint(
            type: event.type,
            location: event.location ?? "unknown",
            timestamp: event.timestamp,
            confidence: event.confidence
        )
    }
    
    // ✅ REPLACE: Hard duplicate check with Bayesian posterior
    private func isDuplicate(_ fingerprint: EventFingerprint) -> Bool {
        for (idx, recent) in recentEvents.enumerated() {
            let posterior = isDuplicateProbability(recent, fingerprint, dedupeWindowSeconds: deduplicationWindow)
            
            if posterior >= 0.75 {
                // ✅ Collapse: keep higher confidence
                let preferNew = fingerprint.confidence >= recent.confidence
                var updated = recent
                mergeOrReplace(recent: &updated, with: fingerprint, preferNew: preferNew)
                recentEvents[idx] = updated
                return true  // Is duplicate
            }
        }
        return false  // Not duplicate
    }
    
    private func addToRecent(_ fingerprint: EventFingerprint) {
        recentEvents.append(fingerprint)
        
        if recentEvents.count > maxRecentEvents {
            recentEvents.removeFirst()
        }
    }
    
    private func cleanOldEvents() {
        let cutoff = Date().addingTimeInterval(-deduplicationWindow * 2)
        recentEvents.removeAll { $0.timestamp < cutoff }
    }
}

// MARK: - Event Aggregator

class EventAggregator {
    
    func aggregate(_ events: [SimpleSecurityEvent]) -> [SimpleSecurityEvent] {
        guard events.count > 1 else { return events }
        
        var aggregatedEvents: [SimpleSecurityEvent] = []
        var processedIndices: Set<Int> = []
        
        for (index, event) in events.enumerated() {
            if processedIndices.contains(index) { continue }
            
            // Find related events
            let relatedIndices = findRelatedEvents(to: event, in: events, startingFrom: index + 1)
            
            if relatedIndices.isEmpty {
                // No related events, add as-is
                aggregatedEvents.append(event)
            } else {
                // Aggregate related events
                let relatedEvents = relatedIndices.map { events[$0] }
                let aggregated = aggregateRelatedEvents(primary: event, related: relatedEvents)
                aggregatedEvents.append(aggregated)
                
                // Mark as processed
                processedIndices.insert(index)
                processedIndices.formUnion(relatedIndices)
            }
        }
        
        return aggregatedEvents
    }
    
    private func findRelatedEvents(to event: SimpleSecurityEvent, in events: [SimpleSecurityEvent], startingFrom: Int) -> [Int] {
        var relatedIndices: [Int] = []
        let timeWindow: TimeInterval = 10.0 // 10 seconds
        
        for index in startingFrom..<events.count {
            let otherEvent = events[index]
            
            // Check if events are related
            if areEventsRelated(event, otherEvent, timeWindow: timeWindow) {
                relatedIndices.append(index)
            }
        }
        
        return relatedIndices
    }
    
    private func areEventsRelated(_ event1: SimpleSecurityEvent, _ event2: SimpleSecurityEvent, timeWindow: TimeInterval) -> Bool {
        
        // Same location and close in time
        if event1.location == event2.location &&
           abs(event1.timestamp.timeIntervalSince(event2.timestamp)) < timeWindow {
            return true
        }
        
        // Same type and very close in time
        if event1.type == event2.type &&
           abs(event1.timestamp.timeIntervalSince(event2.timestamp)) < timeWindow / 2 {
            return true
        }
        
        return false
    }
    
    private func aggregateRelatedEvents(primary: SimpleSecurityEvent, related: [SimpleSecurityEvent]) -> SimpleSecurityEvent {
        
        // Calculate aggregated confidence
        let allEvents = [primary] + related
        let avgConfidence = allEvents.reduce(0.0) { $0 + $1.confidence } / Double(allEvents.count)
        
        // Create aggregated metadata
        var aggregatedMetadata = primary.metadata
        aggregatedMetadata["aggregated_count"] = allEvents.count
        aggregatedMetadata["related_types"] = Array(Set(allEvents.map { $0.type }))
        aggregatedMetadata["time_span"] = allEvents.map { $0.timestamp }.max()!.timeIntervalSince(
            allEvents.map { $0.timestamp }.min()!
        )
        
        return SimpleSecurityEvent(
            type: primary.type,
            timestamp: primary.timestamp,
            location: primary.location,
            confidence: avgConfidence,
            metadata: aggregatedMetadata
        )
    }
}

// MARK: - Supporting Types

/// Raw event input
public struct RawEvent {
    let type: String
    let timestamp: Date
    let location: String?
    let confidence: Double
    let metadata: [String: Any]
    
    public init(type: String, timestamp: Date = Date(), location: String? = nil, confidence: Double = 1.0, metadata: [String: Any] = [:]) {
        self.type = type
        self.timestamp = timestamp
        self.location = location
        self.confidence = confidence
        self.metadata = metadata
    }
}

/// Processed event batch
public struct ProcessedEventBatch {
    let events: [SimpleSecurityEvent]
    let originalCount: Int
    let processedCount: Int
    let timestamp: Date
    
    var processingEfficiency: Double {
        guard originalCount > 0 else { return 1.0 }
        return Double(processedCount) / Double(originalCount)
    }
}

/// Event fingerprint for deduplication
private struct EventFingerprint {
    let type: String
    let location: String
    let timestamp: Date
    let confidence: Double
}
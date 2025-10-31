import Foundation

/// Manages short-term event memory and contradiction detection
final class EventMemory {
    // MARK: - Types
    
    /// Represents a remembered event
    struct MemoryEvent {
        let eventId: String
        let eventType: String
        let timestamp: Date
        let location: String?
        let attributes: [String: Any]
        var contradictions: [String]  // IDs of contradicting events
    }
    
    /// Represents a contradiction rule
    struct ContradictionRule {
        let type1: String
        let type2: String
        let maxTimeWindow: TimeInterval
        let conditions: [String: Any]
    }
    
    // MARK: - Properties
    
    /// Maximum number of events to keep in memory
    private let maxMemorySize = 100
    
    /// Maximum age of events to keep (in seconds)
    private let maxEventAge: TimeInterval = 3600 // 1 hour
    
    /// Recent events memory
    private var recentEvents: [MemoryEvent] = []
    
    /// Contradiction rules
    private var contradictionRules: [ContradictionRule] = []
    
    /// Queue for thread-safe access
    private let queue = DispatchQueue(label: "com.novinintelligence.eventmemory")
    
    // MARK: - Initialization
    
    init() {
        setupContradictionRules()
    }
    
    // MARK: - Methods
    
    /// Add event to memory and check for contradictions
    /// - Parameters:
    ///   - eventId: Unique event identifier
    ///   - eventType: Type of event
    ///   - timestamp: Event timestamp
    ///   - location: Optional location string
    ///   - attributes: Additional event attributes
    /// - Returns: Array of contradicting event IDs
    func processEvent(
        eventId: String,
        eventType: String,
        timestamp: Date,
        location: String?,
        attributes: [String: Any]
    ) -> [String] {
        return queue.sync {
            // Clean old events
            cleanOldEvents()
            
            // Create new event
            var newEvent = MemoryEvent(
                eventId: eventId,
                eventType: eventType,
                timestamp: timestamp,
                location: location,
                attributes: attributes,
                contradictions: []
            )
            
            // Find contradictions
            let contradictions = findContradictions(for: newEvent)
            newEvent.contradictions = contradictions
            
            // Update existing events' contradictions
            for contradiction in contradictions {
                if let index = recentEvents.firstIndex(where: { $0.eventId == contradiction }) {
                    var event = recentEvents[index]
                    event.contradictions.append(eventId)
                    recentEvents[index] = event
                }
            }
            
            // Add to memory
            recentEvents.append(newEvent)
            
            // Trim if needed
            if recentEvents.count > maxMemorySize {
                recentEvents.removeFirst(recentEvents.count - maxMemorySize)
            }
            
            return contradictions
        }
    }
    
    /// Get all recent events
    /// - Returns: Array of memory events
    func getRecentEvents() -> [MemoryEvent] {
        return queue.sync { recentEvents }
    }
    
    /// Reset memory
    func reset() {
        queue.async {
            self.recentEvents.removeAll()
        }
    }
    
    // MARK: - Private Methods
    
    /// Remove events older than maxEventAge
    private func cleanOldEvents() {
        let cutoff = Date().addingTimeInterval(-maxEventAge)
        recentEvents = recentEvents.filter { $0.timestamp > cutoff }
    }
    
    /// Find contradictions for a new event
    private func findContradictions(for newEvent: MemoryEvent) -> [String] {
        var contradictions: [String] = []
        
        for existingEvent in recentEvents {
            // Check each contradiction rule
            for rule in contradictionRules {
                // Check if event types match the rule
                let matchesRule = (newEvent.eventType == rule.type1 && existingEvent.eventType == rule.type2) ||
                                (newEvent.eventType == rule.type2 && existingEvent.eventType == rule.type1)
                
                guard matchesRule else { continue }
                
                // Check time window
                let timeDiff = abs(newEvent.timestamp.timeIntervalSince(existingEvent.timestamp))
                guard timeDiff <= rule.maxTimeWindow else { continue }
                
                // Check conditions
                if checkContradictionConditions(event1: newEvent, event2: existingEvent, conditions: rule.conditions) {
                    contradictions.append(existingEvent.eventId)
                }
            }
        }
        
        return contradictions
    }
    
    /// Check if two events satisfy contradiction conditions
    private func checkContradictionConditions(
        event1: MemoryEvent,
        event2: MemoryEvent,
        conditions: [String: Any]
    ) -> Bool {
        // Example conditions:
        // - Same location but different object types
        // - Incompatible states (door open vs closed)
        // - Conflicting classifications (authorized vs unauthorized)
        
        for (key, value) in conditions {
            switch key {
            case "location_match":
                if value as? Bool == true {
                    if event1.location != event2.location {
                        return false
                    }
                }
                
            case "attribute_mismatch":
                if let attributes = value as? [String] {
                    for attr in attributes {
                        let value1 = event1.attributes[attr]
                        let value2 = event2.attributes[attr]
                        if value1 != nil && value2 != nil && value1 as? String != value2 as? String {
                            return true
                        }
                    }
                }
                
            case "state_conflict":
                if let states = value as? [String: [String]] {
                    for (attr, incompatible) in states {
                        if let state1 = event1.attributes[attr] as? String,
                           let state2 = event2.attributes[attr] as? String,
                           incompatible.contains(state1) && incompatible.contains(state2) && state1 != state2 {
                            return true
                        }
                    }
                }
                
            default:
                break
            }
        }
        
        return false
    }
    
    /// Setup contradiction rules
    private func setupContradictionRules() {
        contradictionRules = [
            // Person present vs absent
            ContradictionRule(
                type1: "person_present",
                type2: "person_absent",
                maxTimeWindow: 60,  // 1 minute
                conditions: ["location_match": true]
            ),
            
            // Door state conflicts
            ContradictionRule(
                type1: "door_event",
                type2: "door_event",
                maxTimeWindow: 30,  // 30 seconds
                conditions: [
                    "location_match": true,
                    "state_conflict": ["state": ["open", "closed"]]
                ]
            ),
            
            // Motion vs no motion
            ContradictionRule(
                type1: "motion",
                type2: "no_motion",
                maxTimeWindow: 30,  // 30 seconds
                conditions: ["location_match": true]
            ),
            
            // Person classification conflicts
            ContradictionRule(
                type1: "person_detected",
                type2: "person_detected",
                maxTimeWindow: 60,  // 1 minute
                conditions: [
                    "location_match": true,
                    "attribute_mismatch": ["classification", "identity"]
                ]
            ),
            
            // Vehicle presence conflicts
            ContradictionRule(
                type1: "vehicle_present",
                type2: "vehicle_absent",
                maxTimeWindow: 60,  // 1 minute
                conditions: ["location_match": true]
            )
        ]
    }
}
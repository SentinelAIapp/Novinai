import Foundation
import CoreLocation

/// Manages temporal fusion window and cross-sensor gating for event correlation
final class TemporalFusion {
    // MARK: - Types
    
    /// Represents a sensor event in the fusion window
    struct FusionEvent {
        let eventId: String
        let sensorId: String
        let eventType: String
        let timestamp: Date
        let confidence: Double
        let location: String?
        var correlatedEvents: [String]  // IDs of correlated events
    }
    
    /// Configuration for temporal fusion
    struct FusionConfig {
        /// Maximum time window for event correlation (seconds)
        let windowSize: TimeInterval
        
        /// Minimum confidence for event correlation
        let minConfidence: Double
        
        /// Maximum distance for spatial correlation (meters)
        let maxDistance: Double
        
        /// Static constructor for default configuration
        static var `default`: FusionConfig {
            return FusionConfig(
                windowSize: 30.0,  // 30 seconds
                minConfidence: 0.3, // 30% minimum confidence
                maxDistance: 10.0   // 10 meters
            )
        }
    }
    
    // MARK: - Properties
    
    /// Configuration settings
    private let config: FusionConfig
    
    /// Active fusion window events
    private var activeEvents: [FusionEvent] = []
    
    /// Queue for thread-safe access
    private let queue = DispatchQueue(label: "com.novinintelligence.temporalfusion")
    
    // MARK: - Initialization
    
    init(config: FusionConfig = .default) {
        self.config = config
    }
    
    // MARK: - Methods
    
    /// Add event to fusion window and perform correlation
    /// - Parameters:
    ///   - eventId: Unique event identifier
    ///   - sensorId: Sensor that generated the event
    ///   - eventType: Type of event
    ///   - timestamp: Event timestamp
    ///   - confidence: Event confidence (0-1)
    ///   - location: Optional location string
    /// - Returns: Array of correlated event IDs
    func processEvent(
        eventId: String,
        sensorId: String,
        eventType: String,
        timestamp: Date,
        confidence: Double,
        location: String?
    ) -> [String] {
        return queue.sync {
            // Clean expired events
            cleanExpiredEvents(currentTime: timestamp)
            
            // Create new event
            var newEvent = FusionEvent(
                eventId: eventId,
                sensorId: sensorId,
                eventType: eventType,
                timestamp: timestamp,
                confidence: confidence,
                location: location,
                correlatedEvents: []
            )
            
            // Find correlations with existing events
            let correlations = findCorrelations(for: newEvent)
            newEvent.correlatedEvents = correlations
            
            // Update existing events' correlations
            for correlation in correlations {
                if let index = activeEvents.firstIndex(where: { $0.eventId == correlation }) {
                    var event = activeEvents[index]
                    event.correlatedEvents.append(eventId)
                    activeEvents[index] = event
                }
            }
            
            // Add to active window
            activeEvents.append(newEvent)
            
            return correlations
        }
    }
    
    /// Get all active events in the fusion window
    /// - Returns: Array of fusion events
    func getActiveEvents() -> [FusionEvent] {
        return queue.sync { activeEvents }
    }
    
    /// Reset fusion window
    func reset() {
        queue.async {
            self.activeEvents.removeAll()
        }
    }
    
    // MARK: - Private Methods
    
    /// Remove events older than the window size
    private func cleanExpiredEvents(currentTime: Date) {
        activeEvents = activeEvents.filter { event in
            currentTime.timeIntervalSince(event.timestamp) <= config.windowSize
        }
    }
    
    /// Find correlations for a new event
    private func findCorrelations(for newEvent: FusionEvent) -> [String] {
        var correlations: [String] = []
        
        for existingEvent in activeEvents {
            // Skip if same sensor
            guard existingEvent.sensorId != newEvent.sensorId else { continue }
            
            // Check temporal proximity
            let timeDiff = abs(newEvent.timestamp.timeIntervalSince(existingEvent.timestamp))
            guard timeDiff <= config.windowSize else { continue }
            
            // Check confidence threshold
            guard newEvent.confidence >= config.minConfidence &&
                  existingEvent.confidence >= config.minConfidence else { continue }
            
            // Check spatial proximity if locations available
            if let newLoc = newEvent.location,
               let existingLoc = existingEvent.location {
                let distance = calculateDistance(between: newLoc, and: existingLoc)
                guard distance <= config.maxDistance else { continue }
            }
            
            // Check event type compatibility
            if areEventsCompatible(type1: newEvent.eventType, type2: existingEvent.eventType) {
                correlations.append(existingEvent.eventId)
            }
        }
        
        return correlations
    }
    
    /// Calculate distance between two location strings
    private func calculateDistance(between loc1: String, and loc2: String) -> Double {
        if let c1 = parseCoordinate(loc1), let c2 = parseCoordinate(loc2) {
            let a = CLLocation(latitude: c1.latitude, longitude: c1.longitude)
            let b = CLLocation(latitude: c2.latitude, longitude: c2.longitude)
            return a.distance(from: b)
        }
        return loc1 == loc2 ? 0.0 : Double.infinity
    }

    /// Parse "lat,lon" into coordinate
    private func parseCoordinate(_ s: String) -> CLLocationCoordinate2D? {
        let parts = s.split(separator: ",")
        guard parts.count == 2,
              let lat = Double(parts[0].trimmingCharacters(in: .whitespaces)),
              let lon = Double(parts[1].trimmingCharacters(in: .whitespaces)),
              abs(lat) <= 90, abs(lon) <= 180 else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
    
    /// Check if two event types are compatible for correlation
    private func areEventsCompatible(type1: String, type2: String) -> Bool {
        // Define compatible event type pairs
        let compatiblePairs: Set<Set<String>> = [
            ["motion", "doorbell"],
            ["motion", "person"],
            ["glassbreak", "impact"],
            ["smoke", "co2"],
            ["motion", "sound"],
            ["person", "vehicle"]
        ]
        
        return compatiblePairs.contains([type1.lowercased(), type2.lowercased()])
    }
}
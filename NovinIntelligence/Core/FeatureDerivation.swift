// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// FeatureDerivation.swift
// Derives rich features from raw sensor data

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public final class FeatureDerivation {
    public static let shared = FeatureDerivation()
    
    private let queue = DispatchQueue(label: "com.novin.featureDerivation", qos: .userInitiated)
    
    // Track recent values for delta calculation
    private var lastMotionValues: [String: Double] = [:] // Location -> value
    private var lastSoundValues: [String: Double] = [:]
    private var motionPersistence: [String: UInt8] = [:] // Location -> duration
    
    private let motionThreshold: Double = 0.3 // Configurable
    private let soundThreshold: Double = 0.2  // Configurable
    
    private init() {}
    
    // MARK: - Feature Derivation
    
    /// Derive rich features from raw event
    /// - Parameter event: Raw event
    /// - Returns: Event enriched with derived features
    public func deriveFeatures(_ event: UnifiedEvent) -> UnifiedEvent {
        queue.sync {
            let location = event.location
            let value = event.value.floatValue
            
            var motionDelta: Double?
            var soundDelta: Double?
            var persistence: UInt8 = 0
            
            switch event.sensorType {
            case .motion, .motionDetected:
                // Calculate motion delta
                if let lastValue = lastMotionValues[location] {
                    motionDelta = value - lastValue
                }
                lastMotionValues[location] = value
                
                // Update persistence counter
                if value > motionThreshold {
                    persistence = min(255, (motionPersistence[location] ?? 0) + 1)
                } else {
                    persistence = 0
                }
                motionPersistence[location] = persistence
                
            case .audio:
                // Calculate sound delta
                if let lastValue = lastSoundValues[location] {
                    soundDelta = value - lastValue
                }
                lastSoundValues[location] = value
                
            default:
                break
            }
            
            // Create enriched event
            return UnifiedEvent(
                id: event.id,
                sensorType: event.sensorType,
                timestamp: event.timestamp,
                value: event.value.floatValue,
                confidence: event.confidence.floatValue,
                location: event.location,
                motionDelta: motionDelta,
                soundDelta: soundDelta,
                persistenceCounter: persistence
            )
        }
    }
    
    /// Process multiple events in batch
    /// - Parameter events: Array of events to process
    /// - Returns: Array of enriched events
    public func deriveBatchFeatures(_ events: [UnifiedEvent]) -> [UnifiedEvent] {
        // Sort by timestamp to maintain proper sequence
        let sortedEvents = events.sorted { $0.timestamp < $1.timestamp }
        return sortedEvents.map { deriveFeatures($0) }
    }
    
    /// Reset feature derivation state
    public func reset() {
        queue.sync {
            lastMotionValues.removeAll()
            lastSoundValues.removeAll()
            motionPersistence.removeAll()
        }
    }
    
    /// Get current persistence values (for debugging)
    public func getPersistenceValues() -> [String: UInt8] {
        queue.sync { motionPersistence }
    }
}
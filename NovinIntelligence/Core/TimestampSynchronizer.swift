// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// TimestampSynchronizer.swift
// Timestamp synchronization for multi-sensor event streams

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public final class TimestampSynchronizer {
    public static let shared = TimestampSynchronizer()
    
    private let queue = DispatchQueue(label: "com.novin.timestampSync", qos: .userInitiated)
    private var sensorOffsets: [String: TimeInterval] = [:] // Location -> offset
    private var referenceTimestamp: Date?
    
    private init() {}
    
    // MARK: - Synchronization
    
    /// Synchronize event timestamp with global reference clock
    /// - Parameters:
    ///   - event: Event to synchronize
    /// - Returns: New event with synchronized timestamp
    public func synchronize(_ event: UnifiedEvent) -> UnifiedEvent {
        queue.sync {
            // Initialize reference if needed
            if referenceTimestamp == nil {
                referenceTimestamp = event.timestamp
                return event
            }
            
            // Calculate offset for this sensor location
            let location = event.location
            let currentOffset = sensorOffsets[location] ?? 0
            
            // Detect drift using exponential moving average
            let drift = event.timestamp.timeIntervalSince(referenceTimestamp!)
            let alpha = 0.1 // EMA weight
            let newOffset = (currentOffset * (1 - alpha)) + (drift * alpha)
            sensorOffsets[location] = newOffset
            
            // Create synchronized event
            let syncedTimestamp = event.timestamp.addingTimeInterval(-newOffset)
            return UnifiedEvent(
                id: event.id,
                sensorType: event.sensorType,
                timestamp: syncedTimestamp,
                value: event.value.floatValue,
                confidence: event.confidence.floatValue,
                location: event.location,
                motionDelta: event.motionDelta?.value,
                soundDelta: event.soundDelta?.value,
                persistenceCounter: event.persistenceCounter
            )
        }
    }
    
    /// Synchronize multiple events in batch
    /// - Parameter events: Array of events to synchronize
    /// - Returns: Array of synchronized events
    public func synchronizeBatch(_ events: [UnifiedEvent]) -> [UnifiedEvent] {
        // Sort by timestamp to establish proper sequence
        let sortedEvents = events.sorted { $0.timestamp < $1.timestamp }
        return sortedEvents.map { synchronize($0) }
    }
    
    /// Reset synchronization state
    public func reset() {
        queue.sync {
            sensorOffsets.removeAll()
            referenceTimestamp = nil
        }
    }
    
    /// Get current sensor offsets (for debugging)
    public func getSensorOffsets() -> [String: TimeInterval] {
        queue.sync { sensorOffsets }
    }
}
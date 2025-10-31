//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

@available(iOS 15.0, macOS 12.0, *)
extension NovinIntelligence {
    
    /// Convert SanitizedRequest to legacy dictionary format for components that still need it
    static func makeRequestDictionary(from request: SanitizedRequest) -> [String: Any] {
        var payload: [String: Any] = [
            "events": request.events.map { evt in
                var d: [String: Any] = [
                    "type": evt.type,
                    "timestamp": evt.timestamp.timeIntervalSince1970,
                    "confidence": evt.confidence,
                    "metadata": evt.metadata  // Preserve metadata as a nested dictionary
                ]
                return d
            },
            "home_mode": request.homeMode,
            "metadata": request.rawMetadata
        ]
        
        // Enrich with primary event fields for backward compatibility
        if let primaryEvent = request.events.first {
            payload["type"] = primaryEvent.type
            payload["event_type"] = primaryEvent.type
            payload["timestamp"] = primaryEvent.timestamp.timeIntervalSince1970
            payload["confidence"] = primaryEvent.confidence
            
            // Merge metadata dictionaries
            var meta = (payload["metadata"] as? [String: Any]) ?? [:]
            for (k, v) in primaryEvent.metadata { meta[k] = v }
            // Inject presence truth signals
            let presence = PresenceTruth.evaluate(request: payload)
            meta["presence_state"] = presence.isPresent
            meta["presence_confidence"] = presence.confidence
            meta["presence_reasoning"] = presence.reasoning
            payload["metadata"] = meta
        }
        
        return payload
    }
    
    /// Merge all metadata from request for context extraction
    static func mergeMetadata(from request: SanitizedRequest) -> [String: Any] {
        var merged = request.rawMetadata
        for event in request.events {
            for (k, v) in event.metadata {
                merged[k] = v
            }
        }
        return merged
    }
    
    // Privacy management APIs
    public static func setPrivacySettings(_ settings: PrivacySettings) {
        NovinIntelligence.shared.privacySettings = settings
    }
    
    public static func exportStoredEvents() -> Data {
        EncryptedEventStore.shared.exportAll()
    }
    
    public static func deleteStoredEvents() {
        EncryptedEventStore.shared.deleteAll()
    }
}

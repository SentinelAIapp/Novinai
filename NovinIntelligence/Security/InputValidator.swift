//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Enterprise-grade input validation and security checks
@available(iOS 15.0, macOS 12.0, *)
public struct InputValidator {
    
    // MARK: - Security Limits
    private static let maxJsonSize: Int = 100_000  // 100KB - prevent DoS
    private static let maxEventsPerRequest: Int = 100
    private static let maxStringLength: Int = 10_000
    private static let minRequestInterval: TimeInterval = 0.01  // 100 req/sec max
    
    // MARK: - Validation Errors
    public enum ValidationError: Error, LocalizedError {
        case inputTooLarge(Int)
        case invalidJsonStructure
        case missingRequiredFields([String])
        case invalidFieldType(String, expected: String)
        case tooManyEvents(Int)
        case rateLimitExceeded
        case suspiciousInput(String)
        
        public var errorDescription: String? {
            switch self {
            case .inputTooLarge(let size):
                return "Input size \(size) bytes exceeds maximum \(maxJsonSize) bytes"
            case .invalidJsonStructure:
                return "Request is not valid JSON object"
            case .missingRequiredFields(let fields):
                return "Missing required fields: \(fields.joined(separator: ", "))"
            case .invalidFieldType(let field, let expected):
                return "Field '\(field)' has invalid type (expected: \(expected))"
            case .tooManyEvents(let count):
                return "Too many events (\(count)) exceeds maximum \(maxEventsPerRequest)"
            case .rateLimitExceeded:
                return "Rate limit exceeded - too many requests"
            case .suspiciousInput(let reason):
                return "Suspicious input detected: \(reason)"
            }
        }
    }
    
    // MARK: - Validation
    
    /// Sanitizes and validates the input JSON, fixing common errors where possible.
    /// This is the primary entry point for ensuring SDK stability.
    /// - Returns: A `SanitizedRequest` object containing clean, safe data.
    /// - Throws: A `ValidationError` only if the input is irreparably broken or malicious.
    public static func sanitizeAndValidate(requestJson: String) throws -> SanitizedRequest {
        // 1. Size check
        let byteCount = requestJson.utf8.count
        guard byteCount <= maxJsonSize else {
            throw ValidationError.inputTooLarge(byteCount)
        }
        
        // 2. Parse JSON
        guard let data = requestJson.data(using: .utf8),
              let rawRequest = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ValidationError.invalidJsonStructure
        }
        
        // 3. Perform deep security checks on the raw structure first
        try performSecurityChecks(rawRequest)
        
        // 4. Sanitize and build the clean request object
        let requestId = (rawRequest["request_id"] as? String) ?? UUID().uuidString
        let homeMode = sanitizeHomeMode(rawRequest["home_mode"])
        let rawEvents = rawRequest["events"] as? [[String: Any]] ?? []
        
        guard rawEvents.count <= maxEventsPerRequest else {
            throw ValidationError.tooManyEvents(rawEvents.count)
        }
        
        let sanitizedEvents = rawEvents.compactMap { sanitizeEvent($0) }
        
        return SanitizedRequest(
            requestId: requestId,
            events: sanitizedEvents,
            homeMode: homeMode,
            rawMetadata: rawRequest["metadata"] as? [String: Any] ?? [:])
    }
    
    // MARK: - Sanitizers

    /// Sanitizes a single event dictionary into a `SanitizedEvent`.
    /// Returns nil if the event is missing fundamental fields (e.g., type).
    private static func sanitizeEvent(_ eventDict: [String: Any]) -> SanitizedEvent? {
        // Normalize type from various brand keys
        func normalizeEventType(_ raw: String) -> String {
            var t = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            t = t.replacingOccurrences(of: " ", with: "_")
            // Common variants
            let map: [String: String] = [
                "glass_break": "glassbreak",
                "glass-break": "glassbreak",
                "doorbell_chime": "doorbell",
                "door_bell": "doorbell",
                "contact_open": "contactopen",
                "contactopen": "contactopen",
                "contact-close": "contactclose",
                "contact_close": "contactclose",
                // Extended brand schemas
                "pir": "motion",
                "pir_motion": "motion",
                "md": "motion",
                "motion_detected": "motion",
                "person_detected": "person",
                "face_detected": "face",
                "door": "door",
                "door_open": "door",
                "door_closed": "door",
                "door_contact": "contact",
                "window_contact": "contact",
                "window_open": "contact",
                "tamper": "tamper",
                "battery_low": "battery",
                "low_battery": "battery",
                "sound": "sound",
                "audio": "sound",
                "car_detected": "vehicle",
                "vehicle_detected": "vehicle",
                "package_detected": "package",
                "delivery_detected": "delivery",
                "keypad_unlock": "unlock",
                "keypad_lock": "lock",
                "lock": "lock",
                "unlock": "unlock",
                "gate_open": "gate",
                "gate_closed": "gate",
                "water_leak": "water",
                "leak": "water",
                "smoke": "smoke",
                "co": "co",
                "thermostat": "temperature",
                "temp": "temperature"
            ]
            if let m = map[t] { t = m }
            t = t.replacingOccurrences(of: "_", with: "")
            return t
        }

        let meta = (eventDict["metadata"] as? [String: Any]) ?? [:]
        let rawType = (eventDict["type"] as? String)
            ?? (eventDict["event_type"] as? String)
            ?? (eventDict["eventType"] as? String)
            ?? (meta["type"] as? String)
            ?? ""
        let normType = normalizeEventType(rawType)
        guard !normType.isEmpty else { return nil }

        let id = (eventDict["id"] as? String) ?? UUID().uuidString

        // Sanitize timestamp: prefer event.timestamp, then metadata.timestamp, fallback now
        let tsAny = eventDict["timestamp"] ?? meta["timestamp"]
        let timestamp: Date
        if let ts = tsAny as? TimeInterval {
            timestamp = Date(timeIntervalSince1970: ts)
        } else if let tsInt = tsAny as? Int {
            timestamp = Date(timeIntervalSince1970: TimeInterval(tsInt))
        } else {
            timestamp = Date()
        }

        // Sanitize confidence: clamp to 0-1 range
        let confidence = clamp(
            (eventDict["confidence"] as? Double) ?? 0.0,
            min: 0.0,
            max: 1.0
        )

        // Sanitize source: default to "unknown"
        let source = (eventDict["source"] as? String) ?? "unknown"

        // Sanitize location: event.location, else metadata.location
        let rawLoc = (eventDict["location"] as? String) ?? (meta["location"] as? String)
        let location = rawLoc.map { truncate($0, to: 200) }

        // Sanitize metadata: ensure it's a valid dictionary
        let metadata = meta

        return SanitizedEvent(
            id: id,
            type: truncate(normType, to: 100),
            timestamp: timestamp,
            confidence: confidence,
            source: truncate(source, to: 100),
            location: location,
            metadata: metadata
        )
    }
    
    /// Sanitizes the `home_mode` field, providing a safe default.
    private static func sanitizeHomeMode(_ mode: Any?) -> String {
        let validModes = ["home", "away", "night", "vacation"]
        if let modeStr = mode as? String, validModes.contains(modeStr) {
            return modeStr
        }
        return "away" // Default to the most common/safe mode
    }

    // MARK: - Helpers
    
    private static func clamp<T: Comparable>(_ value: T, min lower: T, max upper: T) -> T {
        return min(max(value, lower), upper)
    }
    
    private static func truncate(_ string: String, to length: Int) -> String {
        return String(string.prefix(length))
    }
    
    // MARK: - Legacy Validation (Now used for pre-sanitization security checks)
    
    /// Validate request structure
    private static func validateStructure(_ request: [String: Any]) throws {
        // Validate timestamp if present
        if let timestamp = request["timestamp"] {
            guard timestamp is Double || timestamp is Int else {
                throw ValidationError.invalidFieldType("timestamp", expected: "number")
            }
        }
        
        // Validate home_mode if present
        if let homeMode = request["home_mode"] as? String {
            let validModes = ["home", "away", "night", "vacation"]
            guard validModes.contains(homeMode) else {
                throw ValidationError.suspiciousInput("Invalid home_mode: \(homeMode)")
            }
        }
        
        // Validate events array if present
        if let events = request["events"] as? [[String: Any]] {
            guard events.count <= maxEventsPerRequest else {
                throw ValidationError.tooManyEvents(events.count)
            }
            
            for event in events {
                try validateEvent(event)
            }
        }
        
        // Validate metadata if present
        if let metadata = request["metadata"] as? [String: Any] {
            try validateMetadata(metadata)
        }
    }
    
    /// Validate individual event
    private static func validateEvent(_ event: [String: Any]) throws {
        // Type is optional, but if present must be string
        if let type = event["type"] {
            guard type is String else {
                throw ValidationError.invalidFieldType("event.type", expected: "string")
            }
            
            // Check for suspicious type strings
            if let typeStr = type as? String {
                guard typeStr.count <= 100 else {
                    throw ValidationError.suspiciousInput("Event type too long")
                }
            }
        }
        
        // Confidence must be 0-1 if present
        if let confidence = event["confidence"] as? Double {
            guard (0.0...1.0).contains(confidence) else {
                throw ValidationError.suspiciousInput("Confidence must be 0-1")
            }
        }
    }
    
    /// Validate metadata
    private static func validateMetadata(_ metadata: [String: Any]) throws {
        // Check for oversized strings
        for (key, value) in metadata {
            if let str = value as? String {
                guard str.count <= maxStringLength else {
                    throw ValidationError.suspiciousInput("Metadata '\(key)' exceeds max length")
                }
            }
        }
        
        // Validate location strings
        if let location = metadata["location"] as? String {
            guard location.count <= 200 else {
                throw ValidationError.suspiciousInput("Location string too long")
            }
        }
    }
    
    /// Security checks for malicious input
    private static func performSecurityChecks(_ request: [String: Any]) throws {
        // Check for deeply nested structures (potential stack overflow)
        let depth = calculateNestingDepth(request)
        guard depth <= 10 else {
            throw ValidationError.suspiciousInput("JSON nesting too deep")
        }
        
        // Check for excessively large arrays
        try validateArraySizes(request)
    }
    
    /// Calculate JSON nesting depth
    private static func calculateNestingDepth(_ obj: Any, currentDepth: Int = 0) -> Int {
        if let dict = obj as? [String: Any] {
            let maxChild = dict.values.map { calculateNestingDepth($0, currentDepth: currentDepth + 1) }.max() ?? currentDepth
            return maxChild
        } else if let arr = obj as? [Any] {
            let maxChild = arr.map { calculateNestingDepth($0, currentDepth: currentDepth + 1) }.max() ?? currentDepth
            return maxChild
        }
        return currentDepth
    }
    
    /// Validate array sizes
    private static func validateArraySizes(_ obj: Any) throws {
        if let dict = obj as? [String: Any] {
            for value in dict.values {
                try validateArraySizes(value)
            }
        } else if let arr = obj as? [Any] {
            guard arr.count <= 1000 else {
                throw ValidationError.suspiciousInput("Array too large")
            }
            for item in arr {
                try validateArraySizes(item)
            }
        }
    }
}





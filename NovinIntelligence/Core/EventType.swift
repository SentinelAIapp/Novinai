//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Event type enumeration for type-safe event classification
/// Replaces stringly-typed event handling throughout the SDK
@available(iOS 15.0, macOS 12.0, *)
public enum EventType: String, Codable, CaseIterable {
    // MARK: - Core Event Types
    case motion
    case person
    case doorbell
    case glassbreak
    case contactopen
    case contactclose
    case smoke
    case co2
    case water
    case pet
    case vehicle
    case package
    case audio
    case unknown
    
    // MARK: - Compound Event Types
    case doorbellChime = "doorbell_chime"
    case doorOpen = "door_open"
    case doorClose = "door_close"
    case windowOpen = "window_open"
    case windowClose = "window_close"
    case motionDetected = "motion_detected"
    case personDetected = "person_detected"
    case glassBreak = "glass_break"
    case smokeDetected = "smoke_detected"
    case waterLeak = "water_leak"
    case packageDelivery = "package_delivery"
    
    // MARK: - Chain Pattern Types (enriched)
    case forcedEntry = "forced_entry"
    case prowlerActivity = "prowler_activity"
    case suspiciousLoitering = "suspicious_loitering"
    case petFalsePositive = "pet_false_positive"
    case environmentalEvent = "environmental_event"
    case oscillatingLoop = "oscillating_loop"
    case erraticReturn = "erratic_return"
    case sensorFailure = "sensor_failure"
    case multiDeviceConflict = "multi_device_conflict"
    
    // MARK: - String Parsing (Normalization)
    
    /// Parse a raw string into an EventType, with intelligent normalization
    /// - Parameter rawString: The raw event type string from partners
    /// - Returns: Normalized EventType
    public static func parse(_ rawString: String?) -> EventType {
        guard let raw = rawString?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return .unknown
        }
        
        // Normalize: lowercase, replace spaces/hyphens with underscores
        var normalized = raw.lowercased()
        normalized = normalized.replacingOccurrences(of: " ", with: "_")
        normalized = normalized.replacingOccurrences(of: "-", with: "_")
        
        // Common variant mappings
        let variantMap: [String: EventType] = [
            "glass_break": .glassbreak,
            "glass_shatter": .glassbreak,
            "doorbell_chime": .doorbell,
            "door_bell": .doorbell,
            "door_bell_chime": .doorbell,
            "contact_open": .contactopen,
            "contact_close": .contactclose,
            "motion_detected": .motion,
            "person_detected": .person,
            "smoke_detected": .smoke,
            "water_leak": .water,
            "package_delivery": .package,
            "forced_entry": .forcedEntry,
            "prowler_activity": .prowlerActivity,
            "suspicious_loitering": .suspiciousLoitering,
            "pet_false_positive": .petFalsePositive,
            "environmental_event": .environmentalEvent,
            "oscillating_loop": .oscillatingLoop,
            "erratic_return": .erraticReturn,
            "sensor_failure": .sensorFailure,
            "multi_device_conflict": .multiDeviceConflict
        ]
        
        if let mapped = variantMap[normalized] {
            return mapped
        }
        
        // Try removing underscores and direct parsing
        let compact = normalized.replacingOccurrences(of: "_", with: "")
        if let direct = EventType(rawValue: compact) {
            return direct
        }
        
        // Try direct parsing with underscores
        if let direct = EventType(rawValue: normalized) {
            return direct
        }
        
        return .unknown
    }
    
    // MARK: - Event Classification
    
    /// Returns true if this event type represents motion-based detection
    public var isMotionBased: Bool {
        switch self {
        case .motion, .person, .pet, .motionDetected, .personDetected:
            return true
        default:
            return false
        }
    }
    
    /// Returns true if this event type represents a door/window sensor
    public var isDoorWindowSensor: Bool {
        switch self {
        case .contactopen, .contactclose, .doorOpen, .doorClose, .windowOpen, .windowClose:
            return true
        default:
            return rawValue.contains("door") || rawValue.contains("window")
        }
    }
    
    /// Returns true if this event type represents a high-priority emergency
    public var isEmergency: Bool {
        switch self {
        case .glassbreak, .glassBreak, .smoke, .smokeDetected, .co2, .water, .waterLeak, .forcedEntry:
            return true
        default:
            return false
        }
    }
    
    /// Returns true if this event type is typically benign
    public var isBenign: Bool {
        switch self {
        case .doorbell, .doorbellChime, .package, .packageDelivery, .petFalsePositive:
            return true
        default:
            return false
        }
    }
    
    /// Returns true if this event type represents a detected chain pattern
    public var isChainPattern: Bool {
        switch self {
        case .forcedEntry, .prowlerActivity, .suspiciousLoitering, .petFalsePositive,
             .environmentalEvent, .oscillatingLoop, .erraticReturn, .sensorFailure, .multiDeviceConflict:
            return true
        default:
            return false
        }
    }
    
    // MARK: - Display String
    
    /// Human-readable display name
    public var displayName: String {
        switch self {
        case .motion: return "Motion"
        case .person: return "Person"
        case .doorbell: return "Doorbell"
        case .glassbreak, .glassBreak: return "Glass Break"
        case .contactopen: return "Contact Open"
        case .contactclose: return "Contact Close"
        case .smoke, .smokeDetected: return "Smoke"
        case .co2: return "CO2"
        case .water, .waterLeak: return "Water Leak"
        case .pet: return "Pet"
        case .vehicle: return "Vehicle"
        case .package, .packageDelivery: return "Package"
        case .audio: return "Audio"
        case .doorbellChime: return "Doorbell Chime"
        case .doorOpen: return "Door Open"
        case .doorClose: return "Door Close"
        case .windowOpen: return "Window Open"
        case .windowClose: return "Window Close"
        case .motionDetected: return "Motion Detected"
        case .personDetected: return "Person Detected"
        case .forcedEntry: return "Forced Entry"
        case .prowlerActivity: return "Prowler Activity"
        case .suspiciousLoitering: return "Suspicious Loitering"
        case .petFalsePositive: return "Pet False Positive"
        case .environmentalEvent: return "Environmental Event"
        case .oscillatingLoop: return "Oscillating Loop"
        case .erraticReturn: return "Erratic Return"
        case .sensorFailure: return "Sensor Failure"
        case .multiDeviceConflict: return "Multi-Device Conflict"
        case .unknown: return "Unknown"
        }
    }
}


//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Home mode enumeration for type-safe mode classification
/// Replaces stringly-typed home_mode handling throughout the SDK
@available(iOS 15.0, macOS 12.0, *)
public enum HomeMode: String, Codable, CaseIterable {
    case home
    case away
    case night
    case vacation
    case sleep // Alias for night
    
    // MARK: - String Parsing
    
    /// Parse a raw string into a HomeMode, with fallback to away
    /// - Parameter rawString: The raw home_mode string from partners
    /// - Returns: Normalized HomeMode (defaults to .away for invalid input)
    public static func parse(_ rawString: String?) -> HomeMode {
        guard let raw = rawString?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else {
            return .away // Default to most secure mode
        }
        
        // Direct parsing
        if let mode = HomeMode(rawValue: raw) {
            return mode
        }
        
        // Common aliases
        switch raw {
        case "sleeping", "bedtime", "nighttime":
            return .night
        case "holiday", "travelling", "traveling":
            return .vacation
        case "present", "occupied":
            return .home
        case "disarmed":
            return .home
        case "armed", "armed_away":
            return .away
        default:
            return .away
        }
    }
    
    // MARK: - Mode Classification
    
    /// Returns true if occupants are expected to be home
    public var isOccupied: Bool {
        switch self {
        case .home, .sleep, .night:
            return true
        case .away, .vacation:
            return false
        }
    }
    
    /// Returns true if mode represents nighttime/sleep
    public var isNightMode: Bool {
        return self == .night || self == .sleep
    }
    
    /// Returns true if mode represents extended absence
    public var isExtendedAbsence: Bool {
        return self == .vacation
    }
    
    /// Returns dampening factor for this mode (lower = more dampening)
    /// Used for adjusting threat scores based on occupancy expectations
    public var dampeningFactor: Double {
        switch self {
        case .home:
            return 0.5 // Strong dampening when home (pets, family)
        case .away:
            return 1.0 // No dampening when away
        case .night, .sleep:
            return 0.8 // Light dampening at night (sleep motion)
        case .vacation:
            return 1.2 // Boost when on vacation (high concern)
        }
    }
    
    /// Returns threat boost multiplier for this mode
    /// Used for escalating threats in high-risk modes
    public var threatBoostMultiplier: Double {
        switch self {
        case .home:
            return 1.0 // Baseline
        case .away:
            return 1.3 // 30% boost when away
        case .night, .sleep:
            return 1.2 // 20% boost at night
        case .vacation:
            return 1.5 // 50% boost on vacation
        }
    }
    
    // MARK: - Display String
    
    /// Human-readable display name
    public var displayName: String {
        switch self {
        case .home: return "Home"
        case .away: return "Away"
        case .night: return "Night"
        case .vacation: return "Vacation"
        case .sleep: return "Sleep"
        }
    }
}


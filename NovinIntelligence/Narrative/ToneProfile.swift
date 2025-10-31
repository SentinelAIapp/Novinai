//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Narrative tone for user-facing summaries - adapts to threat level
@available(iOS 15.0, macOS 12.0, *)
public enum NarrativeTone: String, Codable {
    case reassuring    // Low threat - everything's fine
    case watchful      // Elevated - keeping an eye on it
    case alert         // Critical - direct action needed
    
    /// Voice character for this tone
    public var voiceCharacter: String {
        switch self {
        case .reassuring:
            return "calm, confident, no-big-deal"
        case .watchful:
            return "attentive, cautious, but not alarmed"
        case .alert:
            return "direct, urgent, clear instructions"
        }
    }
    
    /// Should emojis be used for this tone?
    public var useEmoji: Bool {
        return true  // All tones benefit from visual cues
    }
}

/// Verb style for narrative composition
@available(iOS 15.0, macOS 12.0, *)
public enum VerbStyle: String, Codable {
    case passive     // "was detected", "appeared"
    case active      // "rang", "moved"
    case urgent      // "broke", "forced entry"
    
    public var examples: [String] {
        switch self {
        case .passive:
            return ["was detected", "appeared", "was noticed", "showed up"]
        case .active:
            return ["rang", "moved", "triggered", "activated"]
        case .urgent:
            return ["broke", "forced", "shattered", "breached"]
        }
    }
}

/// Closing style for narrative action recommendations
@available(iOS 15.0, macOS 12.0, *)
public enum ClosingStyle: String, Codable {
    case dismissive   // "No action needed"
    case monitoring   // "I'm keeping an eye on it"
    case directive    // "Check cameras now"
    
    public var urgencyLevel: Int {
        switch self {
        case .dismissive: return 0
        case .monitoring: return 1
        case .directive: return 2
        }
    }
}

/// Complete tone profile that drives narrative generation
@available(iOS 15.0, macOS 12.0, *)
public struct ToneProfile: Codable {
    public let tone: NarrativeTone
    public let verbChoice: VerbStyle
    public let closingStyle: ClosingStyle
    
    /// Create tone profile for a specific threat level
    /// - Parameter level: The threat level to generate tone for
    /// - Returns: Appropriate tone profile with matching verb style and closing
    public static func forThreatLevel(_ level: ThreatLevel) -> ToneProfile {
        switch level {
        case .low:
            return ToneProfile(
                tone: .reassuring,
                verbChoice: .passive,
                closingStyle: .dismissive
            )
        case .standard:
            return ToneProfile(
                tone: .watchful,
                verbChoice: .active,
                closingStyle: .monitoring
            )
        case .elevated:
            return ToneProfile(
                tone: .watchful,
                verbChoice: .active,
                closingStyle: .monitoring
            )
        case .critical:
            return ToneProfile(
                tone: .alert,
                verbChoice: .urgent,
                closingStyle: .directive
            )
        }
    }
    
    /// Should include confidence statement in this tone?
    public var shouldShowConfidence: Bool {
        switch tone {
        case .reassuring:
            return false  // Don't clutter reassuring messages
        case .watchful:
            return true   // Build trust with confidence level
        case .alert:
            return true   // User needs to know how certain we are
        }
    }
    
    /// Maximum recommended summary length (characters)
    public var maxSummaryLength: Int {
        switch tone {
        case .reassuring:
            return 120  // Short and sweet
        case .watchful:
            return 180  // More detail for context
        case .alert:
            return 200  // All critical info included
        }
    }
}


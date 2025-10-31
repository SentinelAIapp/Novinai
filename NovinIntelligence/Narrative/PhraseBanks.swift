//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Phrase libraries for natural language narrative generation
/// All phrases are selected algorithmically based on context, tone, and intent
@available(iOS 15.0, macOS 12.0, *)
public struct PhraseBanks {
    
    // MARK: - Opening Phrases (What Happened)
    
    /// Doorbell event openings by tone
    public static let doorbellOpenings: [NarrativeTone: [String]] = [
        .reassuring: [
            "Someone rang your doorbell",
            "Your doorbell rang",
            "Doorbell activity at your front door"
        ],
        .watchful: [
            "Your doorbell rang",
            "Someone was at your door",
            "Doorbell detected at your entrance"
        ],
        .alert: [
            "Repeated doorbell attempts",
            "Unusual doorbell activity",
            "Multiple doorbell rings"
        ]
    ]
    
    /// Motion event openings by tone
    public static let motionOpenings: [NarrativeTone: [String]] = [
        .reassuring: [
            "Movement detected",
            "Small movement noticed",
            "Motion near"
        ],
        .watchful: [
            "Activity detected",
            "Someone moved near",
            "Movement noticed",
            "Activity near"
        ],
        .alert: [
            "Unusual movement",
            "Unexpected activity",
            "Suspicious motion",
            "Unrecognized movement"
        ]
    ]
    
    /// Glass break openings by tone
    public static let glassBreakOpenings: [NarrativeTone: [String]] = [
        .reassuring: [
            "Glass sensor triggered"  // Low confidence glass break
        ],
        .watchful: [
            "Possible glass break detected",
            "Glass break sensor activated"
        ],
        .alert: [
            "Glass break detected",
            "Window glass shattered",
            "Glass break at your window"
        ]
    ]
    
    /// Emergency openings (smoke, CO2, water)
    public static let emergencyOpenings: [NarrativeTone: [String]] = [
        .alert: [
            "Emergency:",
            "Alert:",
            "Critical:"
        ]
    ]
    
    // MARK: - Context Phrases (Why This Assessment)
    
    /// Delivery context explanations
    public static let deliveryContext: [NarrativeTone: [String]] = [
        .reassuring: [
            "Pattern matches a typical delivery",
            "Looks like a package drop-off",
            "Timing fits normal delivery hours",
            "The timing and pattern match a typical delivery"
        ],
        .watchful: [
            "Could be a delivery",
            "Possibly a package delivery",
            "Might be a delivery person"
        ]
    ]
    
    /// Away mode context
    public static let awayModeContext: [NarrativeTone: [String]] = [
        .reassuring: [
            "while you were away",
            "when you were out"
        ],
        .watchful: [
            "while you were away",
            "when nobody was home",
            "during your absence"
        ],
        .alert: [
            "while you were away",
            "when the house was empty",
            "during your absence"
        ]
    ]
    
    /// Home mode context
    public static let homeModeContext: [NarrativeTone: [String]] = [
        .reassuring: [
            "while you were home",
            "when you were home"
        ],
        .watchful: [
            "while you were home",
            "even though you were home"
        ],
        .alert: [
            "even though you're home",
            "while you were home",
            "despite being home"
        ]
    ]
    
    /// Night context
    public static let nightContext: [NarrativeTone: [String]] = [
        .watchful: [
            "late at night",
            "in the early hours",
            "during the night"
        ],
        .alert: [
            "in the middle of the night",
            "at an unusual hour",
            "during nighttime"
        ]
    ]
    
    /// Pet activity context
    public static let petContext: [NarrativeTone: [String]] = [
        .reassuring: [
            "Looks like your pet - low, scattered motion",
            "Movement pattern matches your pet's usual behavior",
            "Small, low-level movement consistent with a pet"
        ]
    ]
    
    /// Known face context
    public static let knownFaceContext: [NarrativeTone: [String]] = [
        .reassuring: [
            "Recognized as a known person",
            "Familiar face detected",
            "Recognized as a family member"
        ]
    ]
    
    /// Intruder context
    public static let intruderContext: [NarrativeTone: [String]] = [
        .watchful: [
            "Something moved in an unexpected way",
            "Pattern doesn't match normal activity",
            "Unrecognized movement pattern"
        ],
        .alert: [
            "This doesn't match any normal pattern for your home",
            "Unusual behavior detected",
            "Pattern indicates possible intrusion"
        ]
    ]
    
    // MARK: - Confidence Phrases
    
    /// Translate numeric confidence (0.0-1.0) to human language
    /// - Parameters:
    ///   - conf: Confidence score
    ///   - tone: Narrative tone
    /// - Returns: Human-readable confidence phrase
    public static func confidencePhrase(for conf: Double, tone: NarrativeTone) -> String {
        switch (conf, tone) {
        case (0.9..., .reassuring):
            return ""  // Don't mention confidence for reassuring + very high conf
        case (0.9..., .alert):
            return "Confidence: Very High"
        case (0.9..., .watchful):
            return "Confidence: Very High"
        case (0.75..<0.9, .reassuring):
            return ""  // Omit for reassuring tone
        case (0.75..<0.9, .watchful):
            return "Confidence: High"
        case (0.75..<0.9, .alert):
            return "Confidence: High"
        case (0.5..<0.75, .watchful):
            return "Moderate confidence"
        case (0.5..<0.75, .alert):
            return "Confidence: Moderate"
        case (..<0.5, .reassuring):
            return "might be a sensor glitch"
        case (..<0.5, _):
            return "Low confidence - could be sensor issue"
        default:
            return ""
        }
    }
    
    // MARK: - Closing Phrases (What To Do)
    
    /// Action recommendations by closing style
    public static let closings: [ClosingStyle: [String]] = [
        .dismissive: [
            "No action needed.",
            "Everything's fine.",
            "All clear.",
            "Nothing to worry about."
        ],
        .monitoring: [
            "I'm keeping an eye on it.",
            "Worth a quick look when you have a moment.",
            "Check your cameras if you're curious.",
            "Worth checking your cameras when you can."
        ],
        .directive: [
            "Check cameras now.",
            "Verify immediately or contact authorities.",
            "Check immediately.",
            "Contact authorities if you can't verify.",
            "Action recommended - check live feed."
        ]
    ]
    
    // MARK: - Emoji Selection
    
    /// Select appropriate emoji based on intent and tone
    /// - Parameters:
    ///   - intent: Classified intent
    ///   - tone: Narrative tone
    /// - Returns: Emoji string
    public static func emoji(for intent: Intent, tone: NarrativeTone) -> String {
        switch (intent, tone) {
        // Low threat - reassuring emojis
        case (.delivery, .reassuring):
            return ""
        case (.familyReturn, .reassuring):
            return ""
        case (.petActivity, .reassuring):
            return ""
        case (.neighborVisit, .reassuring):
            return ""
        case (.maintenance, .reassuring):
            return ""
        case (.environmental, .reassuring):
            return ""
        case (.sensorGlitch, .reassuring):
            return ""
            
        // Watchful - attentive emojis
        case (.delivery, .watchful):
            return ""
        case (.intruder, .watchful):
            return ""
        case (.unknown, .watchful):
            return ""
        case (_, .watchful):
            return ""
            
        // Alert - urgent emojis
        case (.intruder, .alert):
            return ""
        case (.emergency, .alert):
            return ""
        case (_, .alert):
            return ""
            
        default:
            return ""
        }
    }
    
    // MARK: - Helper Functions
    
    /// Select a random phrase from array (for variation)
    public static func select(from phrases: [String], seed: UInt64 = UInt64(Date().timeIntervalSince1970)) -> String {
        guard !phrases.isEmpty else { return "" }
        let index = Int(seed % UInt64(phrases.count))
        return phrases[index]
    }
    
    /// Select phrase from nested dictionary [Tone: [String]]
    public static func select(from dict: [NarrativeTone: [String]], tone: NarrativeTone, seed: UInt64 = UInt64(Date().timeIntervalSince1970)) -> String {
        guard let phrases = dict[tone], !phrases.isEmpty else {
            // Fallback to reassuring tone if not found
            return dict[.reassuring]?.first ?? ""
        }
        return select(from: phrases, seed: seed)
    }
}


import Foundation

// Simplified structures for the teaser API
public struct GuardianSecurityAssessment {
    public let eventId: String
    public let threatLevel: GuardianThreatLevel
    public let confidence: Double
    public let reasoning: String
}

public enum GuardianThreatLevel: String, CaseIterable {
    case none, low, elevated, high, critical, maintenance_required
}

// The public-facing "teaser" API
public class GuardianTeaser {
    public init() {}

    public func assess(event: [String: Any]) -> GuardianSecurityAssessment {
        let assessment = MockNovinIntelligence().assess(event: event)
        return GuardianSecurityAssessment(
            eventId: assessment.eventId,
            threatLevel: GuardianThreatLevel(rawValue: assessment.threatLevel.rawValue) ?? .low,
            confidence: assessment.confidence,
            reasoning: assessment.reasoning
        )
    }
}

// Internal mock AI logic (not exposed to the public)
class MockNovinIntelligence {
    func assess(event: [String: Any]) -> MockSecurityAssessment {
        if let eventType = event["type"] as? String {
            switch eventType {
            case "large_object_detected":
                return MockSecurityAssessment(
                    eventId: event["id"] as? String ?? "unknown",
                    threatLevel: .low,
                    confidence: 0.4,
                    reasoning: "Detected a large, unidentified object. Low confidence due to unusual nature."
                )
            case "animal_detected":
                return MockSecurityAssessment(
                    eventId: event["id"] as? String ?? "unknown",
                    threatLevel: .none,
                    confidence: 0.85,
                    reasoning: "Identified as a non-threatening animal."
                )
            case "human_detected_unusual":
                return MockSecurityAssessment(
                    eventId: event["id"] as? String ?? "unknown",
                    threatLevel: .elevated,
                    confidence: 0.35,
                    reasoning: "Detected human activity, but appearance is highly unusual. Potential threat, but low confidence."
                )
            case "environmental_anomaly":
                return MockSecurityAssessment(
                    eventId: event["id"] as? String ?? "unknown",
                    threatLevel: .low,
                    confidence: 0.5,
                    reasoning: "Environmental conditions (e.g., dense fog) are obscuring sensors. Threat assessment is uncertain."
                )
            case "sensor_obstruction":
                return MockSecurityAssessment(
                    eventId: event["id"] as? String ?? "unknown",
                    threatLevel: .maintenance_required,
                    confidence: 0.9,
                    reasoning: "Sensor view is obstructed. Maintenance may be required."
                )
            default:
                break
            }
        }

        // Default assessment for unknown events
        return MockSecurityAssessment(
            eventId: event["id"] as? String ?? "unknown",
            threatLevel: .low,
            confidence: 0.4,
            reasoning: "Default assessment for an unhandled weird scenario."
        )
    }
}

struct MockSecurityAssessment {
    let eventId: String
    let threatLevel: MockThreatLevel
    let confidence: Double
    let reasoning: String
}

enum MockThreatLevel: String, CaseIterable {
    case none, low, elevated, high, critical, maintenance_required
}
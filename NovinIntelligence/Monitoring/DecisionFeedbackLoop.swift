//
// Minimal stubs for DecisionPoint and DecisionFeedbackLoop
// These provide a lightweight event bus for exporting decisions.
//
import Foundation

@available(iOS 15.0, macOS 12.0, *)
public struct DecisionPoint {
    public let requestId: String
    public let timestamp: Date
    public let component: String
    public let decisionType: String
    public let finalScore: Double?
    public let passed: Bool?
    public let confidence: Double?
    public let threshold: Double?
    public let reasoning: String?
    public let input: [String: Double]?
    public let weights: [String: Double]?
    public let scores: [String: Double]?
    public let alternatives: [String: Double]?

    public init(requestId: String,
                timestamp: Date,
                component: String,
                decisionType: String,
                finalScore: Double? = nil,
                passed: Bool? = nil,
                confidence: Double? = nil,
                threshold: Double? = nil,
                reasoning: String? = nil,
                input: [String: Double]? = nil,
                weights: [String: Double]? = nil,
                scores: [String: Double]? = nil,
                alternatives: [String: Double]? = nil) {
        self.requestId = requestId
        self.timestamp = timestamp
        self.component = component
        self.decisionType = decisionType
        self.finalScore = finalScore
        self.passed = passed
        self.confidence = confidence
        self.threshold = threshold
        self.reasoning = reasoning
        self.input = input
        self.weights = weights
        self.scores = scores
        self.alternatives = alternatives
    }
}

@available(iOS 15.0, macOS 12.0, *)
public final class DecisionFeedbackLoop {
    public typealias Handler = @Sendable (DecisionPoint) -> Void
    public static let shared = DecisionFeedbackLoop()

    private let queue = DispatchQueue(label: "com.novin.feedback.loop")
    private var handlers: [Handler] = []

    private init() {}

    public func onDecision(_ handler: @escaping Handler) {
        queue.async {
            self.handlers.append(handler)
        }
    }

    public func emit(_ decision: DecisionPoint) {
        queue.async {
            for h in self.handlers { h(decision) }
        }
    }
}
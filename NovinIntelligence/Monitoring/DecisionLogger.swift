//
// DecisionLogger.swift
// Lightweight decision logging for integration tests
//
import Foundation

public struct UserFeedback: Codable {
    public let rating: Int
    public let wasHelpful: Bool
    public let comments: String?

    public init(rating: Int, wasHelpful: Bool, comments: String? = nil) {
        self.rating = rating
        self.wasHelpful = wasHelpful
        self.comments = comments
    }
}

public struct ActualOutcome: Codable {
    public let wasThreat: Bool
    public let wasCorrectDecision: Bool
    public let userFeedback: UserFeedback?
    public let verificationSource: String?
    public let timestamp: Date

    public init(
        wasThreat: Bool,
        wasCorrectDecision: Bool,
        userFeedback: UserFeedback? = nil,
        verificationSource: String? = nil,
        timestamp: Date
    ) {
        self.wasThreat = wasThreat
        self.wasCorrectDecision = wasCorrectDecision
        self.userFeedback = userFeedback
        self.verificationSource = verificationSource
        self.timestamp = timestamp
    }
}

public struct DecisionLog: Codable {
    public let id: String
    public let timestamp: Date
    public let userId: String?
    public let payload: [String: AnyCodable]

    // Ensemble-like fields
    public let finalScore: Double
    public let threatLevel: String
    public let confidence: Double
    public let processingTimeMs: Double

    // Optional narrative/explanation
    public let narrative: String?

    // Outcome fields
    public var userFeedback: UserFeedback?
    public var actualOutcome: ActualOutcome?
}

public final class DecisionLogger {
    public static let shared = DecisionLogger()

    private let queue = DispatchQueue(label: "DecisionLogger.queue", attributes: .concurrent)
    private var logs: [DecisionLog] = []
    private let maxLogs: Int = 1000
    private init() {}

    public func log(
        payload: [String: Any],
        userId: String?,
        finalScore: Double,
        threatLevel: String,
        confidence: Double,
        processingTimeMs: Double,
        narrative: String?
    ) {
        let id = UUID().uuidString
        let ts = Date()
        let encPayload = payload.mapValues { AnyCodable($0) }
        let entry = DecisionLog(
            id: id,
            timestamp: ts,
            userId: userId,
            payload: encPayload,
            finalScore: finalScore,
            threatLevel: threatLevel,
            confidence: confidence,
            processingTimeMs: processingTimeMs,
            narrative: narrative,
            userFeedback: nil,
            actualOutcome: nil
        )
        queue.async(flags: .barrier) {
            self.logs.append(entry)
            if self.logs.count > self.maxLogs {
                self.logs.removeFirst(self.logs.count - self.maxLogs)
            }
        }
    }

    public func updateDecision(id: String, outcome: ActualOutcome, completion: (() -> Void)? = nil) {
        queue.async(flags: .barrier) {
            if let idx = self.logs.firstIndex(where: { $0.id == id }) {
                var log = self.logs[idx]
                log.actualOutcome = outcome
                log.userFeedback = outcome.userFeedback
                self.logs[idx] = log
            }
            completion?()
        }
    }

    public func recent(limit: Int) -> [DecisionLog] {
        var result: [DecisionLog] = []
        queue.sync {
            let slice = self.logs.suffix(limit)
            result = Array(slice)
        }
        return result
    }

    public func getAllDecisionLogs() -> [DecisionLog] {
        var result: [DecisionLog] = []
        queue.sync { result = self.logs }
        return result
    }

    public func getDecisionLogs(userId: String) -> [DecisionLog] {
        var result: [DecisionLog] = []
        queue.sync {
            result = self.logs.filter { $0.userId == userId }
        }
        return result
    }
}

// Helper AnyCodable to keep payload Codable-friendly
public struct AnyCodable: Codable {
    public let value: Any
    public init(_ value: Any) { self.value = value }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intVal = try? container.decode(Int.self) {
            value = intVal
        } else if let doubleVal = try? container.decode(Double.self) {
            value = doubleVal
        } else if let boolVal = try? container.decode(Bool.self) {
            value = boolVal
        } else if let stringVal = try? container.decode(String.self) {
            value = stringVal
        } else if let dictVal = try? container.decode([String: AnyCodable].self) {
            value = dictVal.mapValues { $0.value }
        } else if let arrayVal = try? container.decode([AnyCodable].self) {
            value = arrayVal.map { $0.value }
        } else {
            value = NSNull()
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch value {
        case let intVal as Int:
            try container.encode(intVal)
        case let doubleVal as Double:
            try container.encode(doubleVal)
        case let boolVal as Bool:
            try container.encode(boolVal)
        case let stringVal as String:
            try container.encode(stringVal)
        case let dictVal as [String: Any]:
            try container.encode(dictVal.mapValues { AnyCodable($0) })
        case let arrayVal as [Any]:
            try container.encode(arrayVal.map { AnyCodable($0) })
        default:
            try container.encodeNil()
        }
    }
}
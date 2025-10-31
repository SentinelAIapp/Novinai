//
// ActiveLearningQueue.swift
// Minimal active learning queue for integration tests
//
import Foundation

public enum SamplingStrategy {
    case uncertainty
}

public enum LabeledThreatLevel: String, Codable {
    case low
    case medium
    case high
}

public struct UncertainSample: Codable {
    public let id: String
    public let userId: String?
    public let timestamp: Date
    public let reason: String
    public let uncertaintyScore: Double
    public let payload: [String: AnyCodable]
}

public struct HumanLabel: Codable {
    public let sampleId: String
    public let actualThreatLevel: LabeledThreatLevel
    public let confidence: Double
    public let explanation: String?
    public let reviewerId: String?
    public let timestamp: Date
}

public final class ActiveLearningQueue {
    public static let shared = ActiveLearningQueue()

    private let queue = DispatchQueue(label: "ActiveLearningQueue.queue", attributes: .concurrent)
    private var samples: [UncertainSample] = []
    private var labels: [String: HumanLabel] = [:]
    private init() {}

    public func enqueue(_ sample: UncertainSample) {
        queue.async(flags: .barrier) { self.samples.append(sample) }
    }

    /// Remove all queued samples and labels (testing support)
    public func reset() {
        queue.async(flags: .barrier) {
            self.samples.removeAll()
            self.labels.removeAll()
        }
        queue.sync { } // Wait for barrier to complete for deterministic tests
    }

    public func getQueueSize() -> Int {
        var size = 0
        queue.sync { size = self.samples.count }
        return size
    }

    public func getSamplesForReview(strategy: SamplingStrategy, count: Int) -> [UncertainSample] {
        var result: [UncertainSample] = []
        queue.sync {
            switch strategy {
            case .uncertainty:
                result = self.samples.sorted { $0.uncertaintyScore > $1.uncertaintyScore }
            }
            if result.count > count { result = Array(result.prefix(count)) }
        }
        return result
    }

    public func submitLabel(_ label: HumanLabel, completion: (() -> Void)? = nil) {
        queue.async(flags: .barrier) {
            self.labels[label.sampleId] = label
            completion?()
        }
    }

    public func getLabeledSamples() -> [HumanLabel] {
        var result: [HumanLabel] = []
        queue.sync { result = Array(self.labels.values) }
        return result
    }
}

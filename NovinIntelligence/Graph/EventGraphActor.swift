//
// EventGraphActor.swift
// Swift-only universal event graph for chain reasoning
//

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public actor EventGraphActor {
    public struct Node: Sendable {
        public let type: String
        public let timestamp: Date
        public let location: String
        public let confidence: Double
        public let metadata: [String: Any]
    }

    public struct Summary: Sendable {
        public let bestPattern: String?
        public let threatDelta: Double
        public let confidence: Double
        public let reasoning: String
        public let zonesTouched: Int
    }

    private var nodes: [Node] = []

    public init() {}

    public func reset() {
        nodes.removeAll()
    }

    public func ingest(_ node: Node) {
        nodes.append(node)
        prune()
    }

    public func summarize(reference: Date? = nil) -> Summary {
        let ref = reference ?? nodes.last?.timestamp ?? Date()
        let cutoff = ref.addingTimeInterval(-TemporalPhysics.maxEventAge)
        let window = nodes.filter { $0.timestamp >= cutoff }
        let zones = Set(window.map { $0.location }).count
        let scorerResult = UniversalChainScorer.score(nodes: window, reference: ref)
        return Summary(
            bestPattern: scorerResult?.name,
            threatDelta: scorerResult?.threatDelta ?? 0.0,
            confidence: scorerResult?.confidence ?? 0.0,
            reasoning: scorerResult?.reasoning ?? "",
            zonesTouched: zones
        )
    }

    private func prune() {
        guard let last = nodes.last else { return }
        let cutoff = last.timestamp.addingTimeInterval(-TemporalPhysics.maxEventAge)
        nodes.removeAll { $0.timestamp < cutoff }
        if nodes.count > 200 { nodes.removeFirst(nodes.count - 200) }
    }
}

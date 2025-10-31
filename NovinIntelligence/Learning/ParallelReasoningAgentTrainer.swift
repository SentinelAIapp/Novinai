import Foundation
import Dispatch

/// Parallel training pipeline for 4 reasoning agents in home security domain
/// Coordinates multi-agent learning with shared knowledge and independent specialization
actor ParallelReasoningAgentTrainer {
    
    // MARK: - Types
    
    enum AgentRole: String, CaseIterable {
        case threatDetector = "ThreatDetector"
        case anomalyAnalyzer = "AnomalyAnalyzer"
        case patternLearner = "PatternLearner"
        case decisionMaker = "DecisionMaker"
    }
    
    struct TrainingConfig {
        var batchSize: Int = 10_000
        var epochs: Int = 100
        var learningRate: Double = 0.001
        var parallelWorkers: Int = 4
        var checkpointInterval: Int = 10
        var datasetSize: Int = 100_000
        var finewebSamples: Int = 50_000
        let securityDataSamples: Int = 30_000
        let syntheticDataSamples: Int = 20_000
    }
    
    struct AgentState {
        let role: AgentRole
        var accuracy: Double = 0.0
        var loss: Double = 1.0
        var samplesProcessed: Int = 0
        var lastCheckpoint: Date = Date()
        var modelWeights: [String: Double] = [:]
    }
    
    struct TrainingMetrics {
        var agentMetrics: [AgentRole: AgentMetrics] = [:]
        var globalAccuracy: Double = 0.0
        var convergenceRate: Double = 0.0
        var trainingTime: TimeInterval = 0.0
        var datasetCoverage: Double = 0.0
    }
    
    struct AgentMetrics {
        var accuracy: Double
        var loss: Double
        var samplesProcessed: Int
        var convergenceEpoch: Int?
        var specialization: Double // 0.0 to 1.0
    }
    
    // MARK: - Properties
    
    private var agents: [AgentRole: AgentState] = [:]
    private var config: TrainingConfig
    private var metrics: TrainingMetrics = TrainingMetrics()
    private let trainingQueue = DispatchQueue(label: "com.novin.training", attributes: .concurrent)
    private let metricsLock = NSLock()
    private var sharedKnowledgeBase: [String: Any] = [:]
    private let startTime = Date()
    
    // MARK: - Initialization
    
    init(config: TrainingConfig = TrainingConfig()) {
        self.config = config
        self.initializeAgents()
    }
    
    private func initializeAgents() {
        for role in AgentRole.allCases {
            agents[role] = AgentState(role: role)
            metrics.agentMetrics[role] = AgentMetrics(
                accuracy: 0.0,
                loss: 1.0,
                samplesProcessed: 0,
                convergenceEpoch: nil,
                specialization: 0.0
            )
        }
    }
    
    // MARK: - Public Training Interface
    
    /// Start parallel training pipeline for all 4 agents
    func startParallelTraining() async -> TrainingMetrics {
        print("🚀 Starting parallel training for \(config.parallelWorkers) agents")
        print("📊 Dataset: FineWeb (\(config.finewebSamples)), Security (\(config.securityDataSamples)), Synthetic (\(config.syntheticDataSamples))")
        
        let trainingStart = Date()
        
        // Create training tasks for each agent
        let trainingTasks = AgentRole.allCases.map { role in
            Task {
                await self.trainAgent(role: role)
            }
        }
        
        // Wait for all agents to complete
        for task in trainingTasks {
            await task.value
        }
        
        metrics.trainingTime = Date().timeIntervalSince(trainingStart)
        
        // Calculate final metrics
        await calculateGlobalMetrics()
        
        print("✅ Training completed in \(String(format: "%.2f", metrics.trainingTime))s")
        
        return metrics
    }
    
    // MARK: - Individual Agent Training
    
    private func trainAgent(role: AgentRole) async {
        print("🤖 Agent \(role.rawValue) starting training...")
        
        let agentStartTime = Date()
        var currentLoss: Double = 1.0
        var convergenceEpoch: Int? = nil
        
        for epoch in 1...config.epochs {
            // Load batches from different datasets based on agent role
            let batch = await loadBatchForAgent(role: role, epoch: epoch)
            
            // Forward pass
            let predictions = await forwardPass(agent: role, batch: batch)
            
            // Calculate loss
            currentLoss = await calculateLoss(predictions: predictions, batch: batch)
            
            // Backward pass and weight update
            await backwardPass(agent: role, loss: currentLoss)
            
            // Update agent state
            await updateAgentState(role: role, loss: currentLoss, samplesProcessed: batch.count)
            
            // Check for convergence
            if currentLoss < 0.1 && convergenceEpoch == nil {
                convergenceEpoch = epoch
                print("📈 Agent \(role.rawValue) converged at epoch \(epoch)")
            }
            
            // Periodic checkpointing
            if epoch % config.checkpointInterval == 0 {
                await checkpoint(agent: role, epoch: epoch)
            }
            
            // Share knowledge with other agents
            if epoch % 5 == 0 {
                await shareKnowledge(agent: role)
            }
            
            // Progress logging
            if epoch % 10 == 0 {
                print("  [\(role.rawValue)] Epoch \(epoch)/\(config.epochs) - Loss: \(String(format: "%.4f", currentLoss))")
            }
        }
        
        let agentTime = Date().timeIntervalSince(agentStartTime)
        print("✓ Agent \(role.rawValue) completed in \(String(format: "%.2f", agentTime))s")
    }
    
    // MARK: - Data Loading
    
    private func loadBatchForAgent(role: AgentRole, epoch: Int) async -> [[String: Any]] {
        var batch: [[String: Any]] = []
        
        switch role {
        case .threatDetector:
            // 60% security data, 30% FineWeb, 10% synthetic
            batch.append(contentsOf: await loadSecurityData(count: Int(Double(config.batchSize) * 0.6)))
            batch.append(contentsOf: await loadFineWebData(count: Int(Double(config.batchSize) * 0.3)))
            batch.append(contentsOf: await loadSyntheticData(count: Int(Double(config.batchSize) * 0.1)))
            
        case .anomalyAnalyzer:
            // 50% security data, 40% synthetic, 10% FineWeb
            batch.append(contentsOf: await loadSecurityData(count: Int(Double(config.batchSize) * 0.5)))
            batch.append(contentsOf: await loadSyntheticData(count: Int(Double(config.batchSize) * 0.4)))
            batch.append(contentsOf: await loadFineWebData(count: Int(Double(config.batchSize) * 0.1)))
            
        case .patternLearner:
            // 40% FineWeb, 40% security data, 20% synthetic
            batch.append(contentsOf: await loadFineWebData(count: Int(Double(config.batchSize) * 0.4)))
            batch.append(contentsOf: await loadSecurityData(count: Int(Double(config.batchSize) * 0.4)))
            batch.append(contentsOf: await loadSyntheticData(count: Int(Double(config.batchSize) * 0.2)))
            
        case .decisionMaker:
            // 50% FineWeb, 30% security data, 20% synthetic
            batch.append(contentsOf: await loadFineWebData(count: Int(Double(config.batchSize) * 0.5)))
            batch.append(contentsOf: await loadSecurityData(count: Int(Double(config.batchSize) * 0.3)))
            batch.append(contentsOf: await loadSyntheticData(count: Int(Double(config.batchSize) * 0.2)))
        }
        
        return batch
    }
    
    private func loadFineWebData(count: Int) async -> [[String: Any]] {
        // Simulate loading FineWeb dataset (100B docs)
        return (0..<count).map { i in
            [
                "id": "fineweb_\(i)",
                "type": "general_reasoning",
                "tokens": Int.random(in: 128...512),
                "domain": ["tech", "science", "general"].randomElement() ?? "general"
            ]
        }
    }
    
    private func loadSecurityData(count: Int) async -> [[String: Any]] {
        // Simulate loading CASAS + Cybersecurity dataset (189 streams)
        return (0..<count).map { i in
            [
                "id": "security_\(i)",
                "type": "threat_detection",
                "sensorType": ["motion", "door", "window", "camera", "temperature"].randomElement() ?? "motion",
                "threat_level": Double.random(in: 0...1),
                "timestamp": Date().timeIntervalSince1970 + Double(i)
            ]
        }
    }
    
    private func loadSyntheticData(count: Int) async -> [[String: Any]] {
        // Simulate loading TUMIX-Generated Events (50k-100k tagged traces)
        return (0..<count).map { i in
            [
                "id": "synthetic_\(i)",
                "type": "simulated_event",
                "eventClass": ["intrusion", "anomaly", "normal", "edge_case"].randomElement() ?? "normal",
                "confidence": Double.random(in: 0...1),
                "features": (0..<10).map { _ in Double.random(in: 0...1) }
            ]
        }
    }
    
    // MARK: - Neural Network Operations
    
    private func forwardPass(agent: AgentRole, batch: [[String: Any]]) async -> [[String: Double]] {
        // Simulate forward pass through agent's neural network
        return batch.map { sample in
            let inputSize = 64
            var output = [String: Double]()
            
            // Simulate feature extraction and forward propagation
            for i in 0..<inputSize {
                let weight = agents[agent]?.modelWeights["w_\(i)"] ?? Double.random(in: -0.1...0.1)
                output["neuron_\(i)"] = sigmoid(weight * Double.random(in: 0...1))
            }
            
            return output
        }
    }
    
    private func calculateLoss(predictions: [[String: Double]], batch: [[String: Any]]) async -> Double {
        // Simulate loss calculation (MSE)
        var totalLoss: Double = 0.0
        
        for (pred, sample) in zip(predictions, batch) {
            let target = (sample["threat_level"] as? Double) ?? Double.random(in: 0...1)
            let predicted = pred.values.reduce(0, +) / Double(pred.count)
            totalLoss += pow(predicted - target, 2)
        }
        
        return totalLoss / Double(batch.count)
    }
    
    private func backwardPass(agent: AgentRole, loss: Double) async {
        // Simulate backpropagation and weight updates
        guard var agentState = agents[agent] else { return }
        
        let learningRate = config.learningRate
        
        for i in 0..<64 {
            let key = "w_\(i)"
            let currentWeight = agentState.modelWeights[key] ?? Double.random(in: -0.1...0.1)
            let gradient = loss * Double.random(in: -0.1...0.1) // Simulated gradient
            let newWeight = currentWeight - (learningRate * gradient)
            agentState.modelWeights[key] = newWeight
        }
        
        agents[agent] = agentState
    }
    
    private func updateAgentState(role: AgentRole, loss: Double, samplesProcessed: Int) async {
        guard var agentState = agents[role] else { return }
        
        agentState.loss = loss
        agentState.accuracy = 1.0 - loss // Simplified accuracy
        agentState.samplesProcessed += samplesProcessed
        agentState.lastCheckpoint = Date()
        
        agents[role] = agentState
        
        // Update metrics
        metricsLock.lock()
        if var agentMetrics = metrics.agentMetrics[role] {
            agentMetrics.loss = loss
            agentMetrics.accuracy = agentState.accuracy
            agentMetrics.samplesProcessed = agentState.samplesProcessed
            metrics.agentMetrics[role] = agentMetrics
        }
        metricsLock.unlock()
    }
    
    // MARK: - Knowledge Sharing
    
    private func shareKnowledge(agent: AgentRole) async {
        // Share learned patterns with other agents
        guard let agentState = agents[agent] else { return }
        
        let sharedPatterns = agentState.modelWeights.filter { $0.value > 0.5 }
        
        metricsLock.lock()
        sharedKnowledgeBase[agent.rawValue] = sharedPatterns
        metricsLock.unlock()
        
        // Each agent learns from shared knowledge
        for otherRole in AgentRole.allCases where otherRole != agent {
            if let sharedData = sharedKnowledgeBase[otherRole.rawValue] as? [String: Double] {
                await integrateSharedKnowledge(agent: agent, sharedData: sharedData)
            }
        }
    }
    
    private func integrateSharedKnowledge(agent: AgentRole, sharedData: [String: Double]) async {
        guard var agentState = agents[agent] else { return }
        
        // Blend shared knowledge with agent's own weights
        for (key, value) in sharedData {
            let currentWeight = agentState.modelWeights[key] ?? 0.0
            agentState.modelWeights[key] = (currentWeight * 0.7) + (value * 0.3)
        }
        
        agents[agent] = agentState
    }
    
    // MARK: - Checkpointing
    
    private func checkpoint(agent: AgentRole, epoch: Int) async {
        guard let agentState = agents[agent] else { return }
        
        let checkpointData: [String: Any] = [
            "agent": agent.rawValue,
            "epoch": epoch,
            "loss": agentState.loss,
            "accuracy": agentState.accuracy,
            "weights": agentState.modelWeights,
            "timestamp": Date().timeIntervalSince1970
        ]
        
        // In production, save to disk
        print("  💾 Checkpoint: \(agent.rawValue) @ epoch \(epoch) (loss: \(String(format: "%.4f", agentState.loss)))")
    }
    
    // MARK: - Metrics Calculation
    
    private func calculateGlobalMetrics() async {
        metricsLock.lock()
        
        let accuracies = metrics.agentMetrics.values.map { $0.accuracy }
        metrics.globalAccuracy = accuracies.isEmpty ? 0.0 : accuracies.reduce(0, +) / Double(accuracies.count)
        
        let losses = metrics.agentMetrics.values.map { $0.loss }
        let avgLoss = losses.isEmpty ? 1.0 : losses.reduce(0, +) / Double(losses.count)
        metrics.convergenceRate = 1.0 - avgLoss
        
        let totalSamples = metrics.agentMetrics.values.map { $0.samplesProcessed }.reduce(0, +)
        metrics.datasetCoverage = Double(totalSamples) / Double(config.datasetSize)
        
        metricsLock.unlock()
    }
    
    // MARK: - Utility Functions
    
    private func sigmoid(_ x: Double) -> Double {
        return 1.0 / (1.0 + exp(-x))
    }
    
    // MARK: - Results
    
    func getMetrics() -> TrainingMetrics {
        return metrics
    }
    
    func printSummary() {
        print("\n" + String(repeating: "=", count: 60))
        print("📊 PARALLEL TRAINING SUMMARY")
        print(String(repeating: "=", count: 60))
        
        print("\n🎯 Global Metrics:")
        print("  • Global Accuracy: \(String(format: "%.2f%%", metrics.globalAccuracy * 100))")
        print("  • Convergence Rate: \(String(format: "%.2f%%", metrics.convergenceRate * 100))")
        print("  • Dataset Coverage: \(String(format: "%.2f%%", metrics.datasetCoverage * 100))")
        print("  • Total Training Time: \(String(format: "%.2f", metrics.trainingTime))s")
        
        print("\n🤖 Per-Agent Metrics:")
        for (role, agentMetrics) in metrics.agentMetrics.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            print("\n  \(role.rawValue):")
            print("    • Accuracy: \(String(format: "%.2f%%", agentMetrics.accuracy * 100))")
            print("    • Loss: \(String(format: "%.4f", agentMetrics.loss))")
            print("    • Samples Processed: \(agentMetrics.samplesProcessed)")
            if let epoch = agentMetrics.convergenceEpoch {
                print("    • Converged at Epoch: \(epoch)")
            }
        }
        
        print("\n" + String(repeating: "=", count: 60) + "\n")
    }
}

// MARK: - Usage Example

@main
struct TrainingPipelineDemo {
    static func main() async {
        var config = ParallelReasoningAgentTrainer.TrainingConfig()
        config.batchSize = 10_000
        config.epochs = 100
        config.learningRate = 0.001
        config.parallelWorkers = 4
        config.checkpointInterval = 10
        
        let trainer = ParallelReasoningAgentTrainer(config: config)
        let metrics = await trainer.startParallelTraining()
        trainer.printSummary()
    }
}

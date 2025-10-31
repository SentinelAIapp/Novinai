import Foundation

/// Configuration for the parallel reasoning agent training pipeline
struct TrainingPipelineConfig {
    
    // MARK: - Dataset Configuration
    
    struct DatasetConfig {
        /// FineWeb dataset (100B documents for general reasoning)
        let finewebSize: Int = 100_000_000
        let finewebSamplesPerEpoch: Int = 50_000
        let finewebDomains: [String] = ["tech", "science", "general", "reasoning"]
        
        /// Security datasets (CASAS + Cybersecurity)
        let securityDataSize: Int = 189_000  // 189 streams
        let securitySamplesPerEpoch: Int = 30_000
        let securitySensorTypes: [String] = ["motion", "door", "window", "camera", "temperature", "humidity"]
        let securityThreatClasses: [String] = ["intrusion", "anomaly", "normal", "edge_case"]
        
        /// Synthetic data (TUMIX-Generated Events)
        let syntheticDataSize: Int = 100_000
        let syntheticSamplesPerEpoch: Int = 20_000
        let syntheticEventClasses: [String] = ["intrusion", "anomaly", "normal", "edge_case", "maintenance"]
    }
    
    // MARK: - Agent Configuration
    
    struct AgentConfig {
        /// ThreatDetector Agent
        /// Specializes in identifying security threats
        let threatDetectorDataMix: [String: Double] = [
            "security": 0.6,
            "fineweb": 0.3,
            "synthetic": 0.1
        ]
        
        /// AnomalyAnalyzer Agent
        /// Specializes in detecting unusual patterns
        let anomalyAnalyzerDataMix: [String: Double] = [
            "security": 0.5,
            "synthetic": 0.4,
            "fineweb": 0.1
        ]
        
        /// PatternLearner Agent
        /// Specializes in learning general patterns
        let patternLearnerDataMix: [String: Double] = [
            "fineweb": 0.4,
            "security": 0.4,
            "synthetic": 0.2
        ]
        
        /// DecisionMaker Agent
        /// Specializes in making final decisions
        let decisionMakerDataMix: [String: Double] = [
            "fineweb": 0.5,
            "security": 0.3,
            "synthetic": 0.2
        ]
    }
    
    // MARK: - Training Hyperparameters
    
    struct TrainingHyperparameters {
        let batchSize: Int = 10_000
        let epochs: Int = 100
        let learningRate: Double = 0.001
        let beta1: Double = 0.9  // Adam optimizer
        let beta2: Double = 0.999  // Adam optimizer
        let epsilon: Double = 1e-8  // Adam optimizer
        let weightDecay: Double = 0.0001
        let gradientClipping: Double = 1.0
        let warmupSteps: Int = 1000
    }
    
    // MARK: - Parallelization Configuration
    
    struct ParallelizationConfig {
        let numAgents: Int = 4
        let numWorkers: Int = 4
        let syncInterval: Int = 5  // Epochs between knowledge sharing
        let checkpointInterval: Int = 10  // Epochs between checkpoints
        let metricsReportInterval: Int = 10  // Epochs between metric reports
    }
    
    // MARK: - Convergence Criteria
    
    struct ConvergenceCriteria {
        let targetAccuracy: Double = 0.95
        let targetLoss: Double = 0.05
        let patienceEpochs: Int = 20
        let minDeltaImprovement: Double = 0.001
    }
    
    // MARK: - Knowledge Sharing Configuration
    
    struct KnowledgeSharingConfig {
        /// How much to weight shared knowledge vs. agent's own learning
        let sharedKnowledgeWeight: Double = 0.3
        let agentOwnWeight: Double = 0.7
        
        /// Which agents share with which agents
        let sharingTopology: [String: [String]] = [
            "ThreatDetector": ["AnomalyAnalyzer", "DecisionMaker"],
            "AnomalyAnalyzer": ["ThreatDetector", "PatternLearner"],
            "PatternLearner": ["AnomalyAnalyzer", "DecisionMaker"],
            "DecisionMaker": ["ThreatDetector", "PatternLearner"]
        ]
        
        /// Specialization bonus for agents staying in their domain
        let specializationBonus: Double = 0.1
    }
    
    // MARK: - Acceleration Tips
    
    struct AccelerationTips {
        /// Batch 10k samples on A100 for 80% coverage in 12 hours
        let a100BatchSize: Int = 10_000
        let a100CoveragePercent: Double = 0.80
        let a100TimeHours: Double = 12.0
        
        /// Offline PPO proxies for 40% speed improvement
        let offlinePPOSpeedup: Double = 1.40
        
        /// Prompt-batch 1k/hour via local scripts
        let localBatchRate: Int = 1000  // samples per hour
    }
    
    // MARK: - Instance Properties
    
    let dataset: DatasetConfig
    let agent: AgentConfig
    let training: TrainingHyperparameters
    let parallelization: ParallelizationConfig
    let convergence: ConvergenceCriteria
    let knowledgeSharing: KnowledgeSharingConfig
    let acceleration: AccelerationTips
    
    // MARK: - Initialization
    
    init() {
        self.dataset = DatasetConfig()
        self.agent = AgentConfig()
        self.training = TrainingHyperparameters()
        self.parallelization = ParallelizationConfig()
        self.convergence = ConvergenceCriteria()
        self.knowledgeSharing = KnowledgeSharingConfig()
        self.acceleration = AccelerationTips()
    }
    
    // MARK: - Configuration Validation
    
    func validate() -> [String] {
        var errors: [String] = []
        
        if training.batchSize <= 0 {
            errors.append("Batch size must be positive")
        }
        
        if training.epochs <= 0 {
            errors.append("Number of epochs must be positive")
        }
        
        if training.learningRate <= 0 || training.learningRate > 0.1 {
            errors.append("Learning rate should be between 0 and 0.1")
        }
        
        if convergence.targetAccuracy < 0 || convergence.targetAccuracy > 1 {
            errors.append("Target accuracy must be between 0 and 1")
        }
        
        if parallelization.numAgents != 4 {
            errors.append("This configuration is designed for exactly 4 agents")
        }
        
        let dataMixSum = agent.threatDetectorDataMix.values.reduce(0, +)
        if abs(dataMixSum - 1.0) > 0.01 {
            errors.append("Agent data mix percentages must sum to 1.0")
        }
        
        return errors
    }
    
    // MARK: - Configuration Summary
    
    func printSummary() {
        print("\n" + String(repeating: "=", count: 70))
        print("⚙️  TRAINING PIPELINE CONFIGURATION")
        print(String(repeating: "=", count: 70))
        
        print("\n📊 Dataset Configuration:")
        print("  • FineWeb: \(dataset.finewebSize) documents")
        print("  • Security Data: \(dataset.securityDataSize) streams")
        print("  • Synthetic Data: \(dataset.syntheticDataSize) events")
        print("  • Samples per epoch: \(dataset.finewebSamplesPerEpoch + dataset.securitySamplesPerEpoch + dataset.syntheticSamplesPerEpoch)")
        
        print("\n🤖 Agent Configuration:")
        print("  • Number of Agents: \(parallelization.numAgents)")
        print("  • Agents: ThreatDetector, AnomalyAnalyzer, PatternLearner, DecisionMaker")
        
        print("\n🎓 Training Hyperparameters:")
        print("  • Batch Size: \(training.batchSize)")
        print("  • Epochs: \(training.epochs)")
        print("  • Learning Rate: \(training.learningRate)")
        print("  • Optimizer: Adam (β₁=\(training.beta1), β₂=\(training.beta2))")
        
        print("\n⚡ Parallelization:")
        print("  • Workers: \(parallelization.numWorkers)")
        print("  • Sync Interval: \(parallelization.syncInterval) epochs")
        print("  • Checkpoint Interval: \(parallelization.checkpointInterval) epochs")
        
        print("\n🎯 Convergence Criteria:")
        print("  • Target Accuracy: \(String(format: "%.1f%%", convergence.targetAccuracy * 100))")
        print("  • Target Loss: \(convergence.targetLoss)")
        print("  • Patience: \(convergence.patienceEpochs) epochs")
        
        print("\n💡 Knowledge Sharing:")
        print("  • Shared Knowledge Weight: \(knowledgeSharing.sharedKnowledgeWeight)")
        print("  • Agent Own Weight: \(knowledgeSharing.agentOwnWeight)")
        print("  • Specialization Bonus: \(knowledgeSharing.specializationBonus)")
        
        print("\n🚀 Acceleration Tips:")
        print("  • A100 Batch: \(acceleration.a100BatchSize) samples")
        print("  • A100 Coverage: \(String(format: "%.0f%%", acceleration.a100CoveragePercent * 100)) in \(acceleration.a100TimeHours) hours")
        print("  • Offline PPO Speedup: \(String(format: "%.1f", acceleration.offlinePPOSpeedup))x")
        
        print("\n" + String(repeating: "=", count: 70) + "\n")
    }
}

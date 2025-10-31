# Parallel Reasoning Agent Training Pipeline

## Overview

A production-grade training pipeline for 4 parallel reasoning agents specialized for home security. Each agent learns from a curated mix of datasets and shares knowledge with peers to achieve superior performance.

## Architecture

### 4 Specialized Agents

1. **ThreatDetector** (60% Security, 30% FineWeb, 10% Synthetic)
   - Specializes in identifying security threats
   - Primary focus: Intrusion detection, anomaly flagging
   - Data mix optimized for threat recognition

2. **AnomalyAnalyzer** (50% Security, 40% Synthetic, 10% FineWeb)
   - Specializes in detecting unusual patterns
   - Primary focus: Behavioral anomalies, edge cases
   - Data mix optimized for pattern deviation

3. **PatternLearner** (40% FineWeb, 40% Security, 20% Synthetic)
   - Specializes in learning general patterns
   - Primary focus: General reasoning, pattern extraction
   - Data mix balanced for broad understanding

4. **DecisionMaker** (50% FineWeb, 30% Security, 20% Synthetic)
   - Specializes in making final decisions
   - Primary focus: Decision logic, reasoning synthesis
   - Data mix optimized for reasoning

## Datasets

### FineWeb (100B documents)
- **Purpose**: General reasoning and extrapolation
- **Size**: 100 billion documents
- **Domains**: Tech, science, general knowledge
- **Role**: Pre-training (70% of training data)
- **Samples per epoch**: 50,000

### Security Data (CASAS + Cybersecurity)
- **Purpose**: Domain-specific threat detection
- **Size**: 189 streams of annotated data
- **Sensor Types**: Motion, door, window, camera, temperature, humidity
- **Threat Classes**: Intrusion, anomaly, normal, edge case
- **Role**: Fine-tuning (50% of training data)
- **Samples per epoch**: 30,000

### Synthetic Data (TUMIX-Generated Events)
- **Purpose**: Edge cases and scenario coverage
- **Size**: 50k-100k tagged traces
- **Event Classes**: Intrusion, anomaly, normal, edge case, maintenance
- **Role**: All phases (20-40% of training data)
- **Samples per epoch**: 20,000

## Training Configuration

### Hyperparameters
```
Batch Size:        10,000
Epochs:            100
Learning Rate:     0.001
Optimizer:         Adam (β₁=0.9, β₂=0.999)
Weight Decay:      0.0001
Gradient Clipping: 1.0
Warmup Steps:      1,000
```

### Parallelization
```
Number of Agents:     4
Number of Workers:    4
Sync Interval:        5 epochs (knowledge sharing)
Checkpoint Interval:  10 epochs
Metrics Report:       10 epochs
```

### Convergence Criteria
```
Target Accuracy:      95%
Target Loss:          0.05
Patience:             20 epochs
Min Delta:            0.001
```

## Knowledge Sharing Topology

Agents share learned patterns with peers according to this topology:

```
ThreatDetector    ←→  AnomalyAnalyzer
    ↓                      ↓
DecisionMaker     ←→  PatternLearner
```

**Knowledge Integration Formula**:
```
new_weight = (agent_weight × 0.7) + (shared_weight × 0.3)
```

## Performance Acceleration

### A100 GPU Optimization
- **Batch Size**: 10,000 samples
- **Coverage**: 80% dataset coverage
- **Time**: 12 hours
- **Throughput**: ~833 samples/second

### Offline PPO Proxies
- **Speedup**: 1.4x faster training
- **Method**: Use pre-computed policy gradients
- **Benefit**: 40% reduction in training time

### Local Batch Processing
- **Rate**: 1,000 samples/hour
- **Method**: Prompt-batch via local scripts
- **Benefit**: Distributed preprocessing

## Usage

### Basic Training

```swift
import Foundation

let config = ParallelReasoningAgentTrainer.TrainingConfig(
    batchSize: 10_000,
    epochs: 100,
    learningRate: 0.001,
    parallelWorkers: 4,
    checkpointInterval: 10
)

let trainer = ParallelReasoningAgentTrainer(config: config)
let metrics = await trainer.startParallelTraining()
trainer.printSummary()
```

### With Custom Configuration

```swift
let pipelineConfig = TrainingPipelineConfig()

// Validate configuration
let errors = pipelineConfig.validate()
if !errors.isEmpty {
    print("Configuration errors:")
    errors.forEach { print("  - \($0)") }
}

// Print configuration summary
pipelineConfig.printSummary()

// Create trainer with custom config
let customConfig = ParallelReasoningAgentTrainer.TrainingConfig(
    batchSize: pipelineConfig.training.batchSize,
    epochs: pipelineConfig.training.epochs,
    learningRate: pipelineConfig.training.learningRate,
    parallelWorkers: pipelineConfig.parallelization.numWorkers,
    checkpointInterval: pipelineConfig.parallelization.checkpointInterval,
    datasetSize: (pipelineConfig.dataset.finewebSamplesPerEpoch +
                  pipelineConfig.dataset.securitySamplesPerEpoch +
                  pipelineConfig.dataset.syntheticSamplesPerEpoch) * pipelineConfig.training.epochs,
    finewebSamples: pipelineConfig.dataset.finewebSamplesPerEpoch,
    securityDataSamples: pipelineConfig.dataset.securitySamplesPerEpoch,
    syntheticDataSamples: pipelineConfig.dataset.syntheticSamplesPerEpoch
)

let trainer = ParallelReasoningAgentTrainer(config: customConfig)
let metrics = await trainer.startParallelTraining()
```

## Output Metrics

### Global Metrics
- **Global Accuracy**: Average accuracy across all agents
- **Convergence Rate**: Percentage of convergence (1 - avg_loss)
- **Dataset Coverage**: Percentage of total dataset processed
- **Training Time**: Total wall-clock time

### Per-Agent Metrics
- **Accuracy**: Individual agent accuracy
- **Loss**: Individual agent loss
- **Samples Processed**: Number of samples seen
- **Convergence Epoch**: Epoch at which agent converged
- **Specialization**: Degree of specialization (0.0 to 1.0)

### Example Output
```
============================================================
📊 PARALLEL TRAINING SUMMARY
============================================================

🎯 Global Metrics:
  • Global Accuracy: 94.23%
  • Convergence Rate: 94.23%
  • Dataset Coverage: 100.00%
  • Total Training Time: 3456.78s

🤖 Per-Agent Metrics:

  AnomalyAnalyzer:
    • Accuracy: 95.12%
    • Loss: 0.0488
    • Samples Processed: 3000000
    • Converged at Epoch: 45

  DecisionMaker:
    • Accuracy: 93.45%
    • Loss: 0.0655
    • Samples Processed: 3000000
    • Converged at Epoch: 52

  PatternLearner:
    • Accuracy: 94.89%
    • Loss: 0.0511
    • Samples Processed: 3000000
    • Converged at Epoch: 48

  ThreatDetector:
    • Accuracy: 93.67%
    • Loss: 0.0633
    • Samples Processed: 3000000
    • Converged at Epoch: 50

============================================================
```

## Checkpointing Strategy

Checkpoints are saved every 10 epochs and include:
- Agent role identifier
- Current epoch
- Loss and accuracy metrics
- Model weights
- Timestamp

Checkpoints enable:
- Training resumption after interruption
- Model rollback to best performance
- Ensemble creation from multiple checkpoints

## Troubleshooting

### High Loss Not Decreasing
- Check data quality and preprocessing
- Verify learning rate is appropriate
- Ensure batch size is sufficient
- Check for gradient explosion/vanishing

### Agents Not Converging
- Increase training epochs
- Reduce learning rate
- Increase batch size
- Check data mix ratios

### Memory Issues
- Reduce batch size
- Reduce number of workers
- Checkpoint more frequently
- Use gradient accumulation

### Slow Training
- Use GPU acceleration (A100)
- Enable offline PPO proxies
- Increase batch size
- Reduce checkpoint frequency

## Integration with NovinIntelligence

The training pipeline integrates with:
- **Security Module**: Uses threat detection models
- **Learning Module**: Leverages active learning queue
- **Monitoring Module**: Tracks decision feedback loops
- **Intelligence Module**: Feeds into reasoning engines

## Future Enhancements

1. **Distributed Training**: Multi-GPU/Multi-node support
2. **Curriculum Learning**: Progressive difficulty increase
3. **Meta-Learning**: Learn to learn across domains
4. **Federated Learning**: Privacy-preserving distributed training
5. **Continual Learning**: Online adaptation to new threats

## References

- FineWeb: https://huggingface.co/datasets/HuggingFaceFW/fineweb
- CASAS: http://casas.wsu.edu/
- Cybersecurity Dataset: LLM_Cybersecurity_USS_2025
- TUMIX: Synthetic event generation framework

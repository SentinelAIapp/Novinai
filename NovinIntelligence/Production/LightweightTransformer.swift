//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation
import Accelerate
import os.log

/// Enterprise-grade lightweight transformer with multi-head attention
/// Optimized for edge deployment with INT8 quantization and SIMD acceleration
@available(iOS 15.0, macOS 12.0, *)
public struct LightweightTransformer: @unchecked Sendable {
    
    // MARK: - Configuration
    public struct Config {
        public let sequenceLength: Int
        public let hiddenSize: Int
        public let numHeads: Int
        public let numLayers: Int
        public let feedforwardSize: Int
        public let dropoutRate: Float
        public let useQuantization: Bool
        
        public init(
            sequenceLength: Int = 32,
            hiddenSize: Int = 256,
            numHeads: Int = 8,
            numLayers: Int = 6,
            feedforwardSize: Int = 1024,
            dropoutRate: Float = 0.1,
            useQuantization: Bool = true
        ) {
            self.sequenceLength = sequenceLength
            self.hiddenSize = hiddenSize
            self.numHeads = numHeads
            self.numLayers = numLayers
            self.feedforwardSize = feedforwardSize
            self.dropoutRate = dropoutRate
            self.useQuantization = useQuantization
        }
        
        public static let lightweight = Config(
            sequenceLength: 16,
            hiddenSize: 128,
            numHeads: 4,
            numLayers: 3,
            feedforwardSize: 512
        )
        
        public static let standard = Config()
        
        public static let performance = Config(
            sequenceLength: 64,
            hiddenSize: 512,
            numHeads: 16,
            numLayers: 12,
            feedforwardSize: 2048
        )
    }
    
    // MARK: - Quantized Weights
    public struct QuantizedWeights {
        let weights: [Int8]
        let scales: [Float]
        let zeroPoints: [Int8]
        let shape: [Int]
        
        public init(weights: [Int8], scales: [Float], zeroPoints: [Int8], shape: [Int]) {
            self.weights = weights
            self.scales = scales
            self.zeroPoints = zeroPoints
            self.shape = shape
        }
        
        /// Dequantize weights for computation
        func dequantize() -> [Float] {
            var result = [Float](repeating: 0, count: weights.count)
            for i in 0..<weights.count {
                let scaleIndex = i / (weights.count / scales.count)
                let zeroIndex = i / (weights.count / zeroPoints.count)
                result[i] = scales[scaleIndex] * (Float(weights[i]) - Float(zeroPoints[zeroIndex]))
            }
            return result
        }
        
        /// Quantize float weights to INT8
        static func quantize(_ weights: [Float], numBuckets: Int = 1) -> QuantizedWeights {
            let bucketSize = weights.count / numBuckets
            var quantizedWeights: [Int8] = []
            var scales: [Float] = []
            var zeroPoints: [Int8] = []
            
            for bucket in 0..<numBuckets {
                let start = bucket * bucketSize
                let end = min(start + bucketSize, weights.count)
                let bucketWeights = Array(weights[start..<end])
                
                let minVal = bucketWeights.min() ?? 0
                let maxVal = bucketWeights.max() ?? 0
                let scale = (maxVal - minVal) / 255.0
                let zeroPoint = Int8(-minVal / scale)
                
                scales.append(scale)
                zeroPoints.append(zeroPoint)
                
                for weight in bucketWeights {
                    let quantized = Int8(weight / scale + Float(zeroPoint))
                    quantizedWeights.append(quantized)
                }
            }
            
            return QuantizedWeights(
                weights: quantizedWeights,
                scales: scales,
                zeroPoints: zeroPoints,
                shape: [weights.count]
            )
        }
    }
    
    // MARK: - Multi-Head Attention Layer
    public struct MultiHeadAttention {
        let config: Config
        let queryWeights: QuantizedWeights
        let keyWeights: QuantizedWeights
        let valueWeights: QuantizedWeights
        let outputWeights: QuantizedWeights
        
        public init(config: Config) {
            self.config = config
            
            // Initialize with Xavier/Glorot initialization
            let scale = sqrt(2.0 / Float(config.hiddenSize))
            let qkvSize = config.hiddenSize * config.hiddenSize
            
            func randomWeights(_ size: Int) -> [Float] {
                return (0..<size).map { _ in Float.random(in: -scale...scale) }
            }
            
            self.queryWeights = QuantizedWeights.quantize(randomWeights(qkvSize))
            self.keyWeights = QuantizedWeights.quantize(randomWeights(qkvSize))
            self.valueWeights = QuantizedWeights.quantize(randomWeights(qkvSize))
            self.outputWeights = QuantizedWeights.quantize(randomWeights(qkvSize))
        }
        
        /// Optimized multi-head attention with SIMD
        public func forward(_ input: [[Float]]) -> [[Float]] {
            let batchSize = input.count
            let seqLen = input[0].count
            let headDim = config.hiddenSize / config.numHeads
            
            // Flatten input for SIMD operations
            let flatInput = input.flatMap { $0 }
            
            // Compute Q, K, V using vDSP
            let queries = matmul(flatInput, queryWeights.dequantize(), 
                               rows: batchSize * seqLen, cols: config.hiddenSize)
            let keys = matmul(flatInput, keyWeights.dequantize(),
                            rows: batchSize * seqLen, cols: config.hiddenSize)
            let values = matmul(flatInput, valueWeights.dequantize(),
                              rows: batchSize * seqLen, cols: config.hiddenSize)
            
            // Reshape for multi-head attention
            var output = [[Float]](repeating: [Float](repeating: 0, count: config.hiddenSize), count: batchSize * seqLen)
            
            for head in 0..<config.numHeads {
                let headStart = head * headDim
                let headEnd = headStart + headDim
                
                // Extract head-specific Q, K, V
                var headQueries: [Float] = []
                var headKeys: [Float] = []
                var headValues: [Float] = []
                
                for i in 0..<(batchSize * seqLen) {
                    let start = i * config.hiddenSize + headStart
                    let end = i * config.hiddenSize + headEnd
                    headQueries.append(contentsOf: queries[start..<end])
                    headKeys.append(contentsOf: keys[start..<end])
                    headValues.append(contentsOf: values[start..<end])
                }
                
                // Compute attention scores using vDSP
                let attentionScores = computeAttentionScores(
                    queries: headQueries,
                    keys: headKeys,
                    seqLen: seqLen,
                    headDim: headDim
                )
                
                // Apply softmax
                let attentionWeights = softmax(attentionScores, seqLen: seqLen)
                
                // Apply attention to values
                let headOutput = applyAttention(
                    weights: attentionWeights,
                    values: headValues,
                    seqLen: seqLen,
                    headDim: headDim
                )
                
                // Concatenate head outputs
                for i in 0..<(batchSize * seqLen) {
                    let outputStart = i * headDim
                    let outputEnd = outputStart + headDim
                    let targetStart = i * config.hiddenSize + headStart
                    
                    for j in 0..<headDim {
                        output[i][targetStart + j] = headOutput[outputStart + j]
                    }
                }
            }
            
            // Final linear projection
            let flatOutput = output.flatMap { $0 }
            let projectedOutput = matmul(flatOutput, outputWeights.dequantize(),
                                       rows: batchSize * seqLen, cols: config.hiddenSize)
            
            // Reshape back to batch format
            var result: [[Float]] = []
            for i in 0..<(batchSize * seqLen) {
                let start = i * config.hiddenSize
                let end = start + config.hiddenSize
                result.append(Array(projectedOutput[start..<end]))
            }
            
            return result
        }
        
        // MARK: - SIMD Optimized Operations
        
        private func matmul(_ a: [Float], _ b: [Float], rows: Int, cols: Int) -> [Float] {
            var result = [Float](repeating: 0, count: rows * cols)
            
            // Use vDSP for optimized matrix multiplication
            vDSP_mmul(a, 1, b, 1, &result, 1, vDSP_Length(rows), vDSP_Length(cols), vDSP_Length(cols))
            
            return result
        }
        
        private func computeAttentionScores(queries: [Float], keys: [Float], seqLen: Int, headDim: Int) -> [Float] {
            var scores = [Float](repeating: 0, count: seqLen * seqLen)
            let scale = 1.0 / sqrt(Float(headDim))
            
            for i in 0..<seqLen {
                for j in 0..<seqLen {
                    let qStart = i * headDim
                    let kStart = j * headDim
                    
                    var dotProduct: Float = 0
                    vDSP_dotpr(
                        Array(queries[qStart..<qStart + headDim]), 1,
                        Array(keys[kStart..<kStart + headDim]), 1,
                        &dotProduct,
                        vDSP_Length(headDim)
                    )
                    
                    scores[i * seqLen + j] = dotProduct * scale
                }
            }
            
            return scores
        }
        
        private func softmax(_ input: [Float], seqLen: Int) -> [Float] {
            var output = [Float](repeating: 0, count: input.count)
            
            for i in 0..<seqLen {
                let start = i * seqLen
                let end = start + seqLen
                let rowInput = Array(input[start..<end])
                
                // Find max for numerical stability
                var maxVal: Float = 0
                vDSP_maxv(rowInput, 1, &maxVal, vDSP_Length(seqLen))
                
                // Subtract max and compute exp
                var shifted = rowInput.map { $0 - maxVal }
                var expValues = [Float](repeating: 0, count: seqLen)
                
                for j in 0..<seqLen {
                    expValues[j] = exp(shifted[j])
                }
                
                // Compute sum
                var sum: Float = 0
                vDSP_sve(expValues, 1, &sum, vDSP_Length(seqLen))
                
                // Normalize
                vDSP_vsdiv(expValues, 1, &sum, &output[start], 1, vDSP_Length(seqLen))
            }
            
            return output
        }
        
        private func applyAttention(weights: [Float], values: [Float], seqLen: Int, headDim: Int) -> [Float] {
            var output = [Float](repeating: 0, count: seqLen * headDim)
            
            for i in 0..<seqLen {
                for j in 0..<seqLen {
                    let weight = weights[i * seqLen + j]
                    let valueStart = j * headDim
                    let outputStart = i * headDim
                    
                    for k in 0..<headDim {
                        output[outputStart + k] += weight * values[valueStart + k]
                    }
                }
            }
            
            return output
        }
    }
    
    // MARK: - Feed Forward Network
    public struct FeedForward {
        let config: Config
        let linear1Weights: QuantizedWeights
        let linear1Bias: [Float]
        let linear2Weights: QuantizedWeights
        let linear2Bias: [Float]
        
        public init(config: Config) {
            self.config = config
            
            let scale1 = sqrt(2.0 / Float(config.hiddenSize))
            let scale2 = sqrt(2.0 / Float(config.feedforwardSize))
            
            func randomWeights(_ size: Int, scale: Float) -> [Float] {
                return (0..<size).map { _ in Float.random(in: -scale...scale) }
            }
            
            self.linear1Weights = QuantizedWeights.quantize(
                randomWeights(config.hiddenSize * config.feedforwardSize, scale: scale1)
            )
            self.linear1Bias = randomWeights(config.feedforwardSize, scale: scale1)
            
            self.linear2Weights = QuantizedWeights.quantize(
                randomWeights(config.feedforwardSize * config.hiddenSize, scale: scale2)
            )
            self.linear2Bias = randomWeights(config.hiddenSize, scale: scale2)
        }
        
        public func forward(_ input: [[Float]]) -> [[Float]] {
            let batchSize = input.count
            let flatInput = input.flatMap { $0 }
            
            // First linear layer
            var hidden = matmul(flatInput, linear1Weights.dequantize(),
                              rows: batchSize, cols: config.feedforwardSize)
            
            // Add bias
            for i in 0..<batchSize {
                let start = i * config.feedforwardSize
                for j in 0..<config.feedforwardSize {
                    hidden[start + j] += linear1Bias[j]
                }
            }
            
            // GELU activation (approximation for speed)
            for i in 0..<hidden.count {
                let x = hidden[i]
                hidden[i] = 0.5 * x * (1.0 + tanh(sqrt(2.0 / Float.pi) * (x + 0.044715 * x * x * x)))
            }
            
            // Second linear layer
            var output = matmul(hidden, linear2Weights.dequantize(),
                              rows: batchSize, cols: config.hiddenSize)
            
            // Add bias
            for i in 0..<batchSize {
                let start = i * config.hiddenSize
                for j in 0..<config.hiddenSize {
                    output[start + j] += linear2Bias[j]
                }
            }
            
            // Reshape back
            var result: [[Float]] = []
            for i in 0..<batchSize {
                let start = i * config.hiddenSize
                let end = start + config.hiddenSize
                result.append(Array(output[start..<end]))
            }
            
            return result
        }
        
        private func matmul(_ a: [Float], _ b: [Float], rows: Int, cols: Int) -> [Float] {
            var result = [Float](repeating: 0, count: rows * cols)
            vDSP_mmul(a, 1, b, 1, &result, 1, vDSP_Length(rows), vDSP_Length(cols), vDSP_Length(cols))
            return result
        }
    }
    
    // MARK: - Transformer Layer
    public struct TransformerLayer {
        let attention: MultiHeadAttention
        let feedforward: FeedForward
        let layerNorm1: LayerNorm
        let layerNorm2: LayerNorm
        
        public init(config: Config) {
            self.attention = MultiHeadAttention(config: config)
            self.feedforward = FeedForward(config: config)
            self.layerNorm1 = LayerNorm(size: config.hiddenSize)
            self.layerNorm2 = LayerNorm(size: config.hiddenSize)
        }
        
        public func forward(_ input: [[Float]]) -> [[Float]] {
            // Self-attention with residual connection
            let attentionOutput = attention.forward(layerNorm1.forward(input))
            let residual1 = addResidual(input, attentionOutput)
            
            // Feed-forward with residual connection
            let ffOutput = feedforward.forward(layerNorm2.forward(residual1))
            let residual2 = addResidual(residual1, ffOutput)
            
            return residual2
        }
        
        private func addResidual(_ input: [[Float]], _ output: [[Float]]) -> [[Float]] {
            var result: [[Float]] = []
            for i in 0..<input.count {
                var row: [Float] = []
                for j in 0..<input[i].count {
                    row.append(input[i][j] + output[i][j])
                }
                result.append(row)
            }
            return result
        }
    }
    
    // MARK: - Layer Normalization
    public struct LayerNorm {
        let gamma: [Float]
        let beta: [Float]
        let epsilon: Float
        
        public init(size: Int, epsilon: Float = 1e-5) {
            self.gamma = [Float](repeating: 1.0, count: size)
            self.beta = [Float](repeating: 0.0, count: size)
            self.epsilon = epsilon
        }
        
        public func forward(_ input: [[Float]]) -> [[Float]] {
            var result: [[Float]] = []
            
            for row in input {
                // Compute mean
                var mean: Float = 0
                vDSP_meanv(row, 1, &mean, vDSP_Length(row.count))
                
                // Compute variance
                var variance: Float = 0
                let centered = row.map { $0 - mean }
                var squaredCentered = [Float](repeating: 0, count: row.count)
                vDSP_vsq(centered, 1, &squaredCentered, 1, vDSP_Length(row.count))
                vDSP_meanv(squaredCentered, 1, &variance, vDSP_Length(row.count))
                
                // Normalize
                let std = sqrt(variance + epsilon)
                var normalized = centered.map { $0 / std }
                
                // Scale and shift
                for i in 0..<normalized.count {
                    normalized[i] = gamma[i] * normalized[i] + beta[i]
                }
                
                result.append(normalized)
            }
            
            return result
        }
    }
    
    // MARK: - Main Transformer
    let config: Config
    let layers: [TransformerLayer]
    let embedding: QuantizedWeights
    let positionEncoding: [[Float]]
    
    public init(config: Config = .lightweight) {
        self.config = config
        
        // Initialize layers
        self.layers = (0..<config.numLayers).map { _ in TransformerLayer(config: config) }
        
        // Initialize embeddings
        let embeddingSize = config.hiddenSize * 1000 // Vocab size
        let embeddingScale = sqrt(1.0 / Float(config.hiddenSize))
        let embeddingWeights = (0..<embeddingSize).map { _ in Float.random(in: -embeddingScale...embeddingScale) }
        self.embedding = QuantizedWeights.quantize(embeddingWeights)
        
        // Initialize positional encoding
        self.positionEncoding = Self.createPositionalEncoding(
            seqLen: config.sequenceLength,
            hiddenSize: config.hiddenSize
        )
    }
    
    /// Forward pass through the transformer
    public func forward(_ tokenIds: [Int]) -> [[Float]] {
        // Embed tokens
        var embedded = embedTokens(tokenIds)
        
        // Add positional encoding
        embedded = addPositionalEncoding(embedded)
        
        // Pass through transformer layers
        var output = embedded
        for layer in layers {
            output = layer.forward(output)
        }
        
        return output
    }
    
    // MARK: - Helper Methods
    
    private func embedTokens(_ tokenIds: [Int]) -> [[Float]] {
        let embeddingWeights = embedding.dequantize()
        var result: [[Float]] = []
        
        for tokenId in tokenIds {
            let start = tokenId * config.hiddenSize
            let end = start + config.hiddenSize
            result.append(Array(embeddingWeights[start..<end]))
        }
        
        return result
    }
    
    private func addPositionalEncoding(_ embedded: [[Float]]) -> [[Float]] {
        var result: [[Float]] = []
        
        for (i, embedding) in embedded.enumerated() {
            let pos = min(i, positionEncoding.count - 1)
            var combined: [Float] = []
            
            for j in 0..<embedding.count {
                combined.append(embedding[j] + positionEncoding[pos][j])
            }
            
            result.append(combined)
        }
        
        return result
    }
    
    private static func createPositionalEncoding(seqLen: Int, hiddenSize: Int) -> [[Float]] {
        var encoding: [[Float]] = []
        
        for pos in 0..<seqLen {
            var posEncoding: [Float] = []
            
            for i in stride(from: 0, to: hiddenSize, by: 2) {
                let angle = Float(pos) / pow(10000.0, Float(i) / Float(hiddenSize))
                posEncoding.append(sin(angle))
                if i + 1 < hiddenSize {
                    posEncoding.append(cos(angle))
                }
            }
            
            encoding.append(posEncoding)
        }
        
        return encoding
    }
    
    /// Get model size in bytes
    public func getModelSize() -> Int {
        var totalSize = 0
        
        // Count quantized weights
        totalSize += embedding.weights.count // INT8 weights
        totalSize += embedding.scales.count * 4 // Float32 scales
        totalSize += embedding.zeroPoints.count // INT8 zero points
        
        for layer in layers {
            totalSize += layer.attention.queryWeights.weights.count
            totalSize += layer.attention.keyWeights.weights.count
            totalSize += layer.attention.valueWeights.weights.count
            totalSize += layer.attention.outputWeights.weights.count
            
            totalSize += layer.feedforward.linear1Weights.weights.count
            totalSize += layer.feedforward.linear2Weights.weights.count
            totalSize += layer.feedforward.linear1Bias.count * 4
            totalSize += layer.feedforward.linear2Bias.count * 4
        }
        
        return totalSize
    }
    
    /// Get inference latency estimate
    public func estimateLatency(sequenceLength: Int) -> TimeInterval {
        // Rough estimate based on operations count
        let attentionOps = config.numLayers * config.numHeads * sequenceLength * sequenceLength * config.hiddenSize
        let feedforwardOps = config.numLayers * sequenceLength * config.hiddenSize * config.feedforwardSize * 2
        let totalOps = attentionOps + feedforwardOps
        
        // Assume 1 GFLOPS for quantized operations on mobile
        let gflops = 1_000_000_000.0
        return Double(totalOps) / gflops
    }
}
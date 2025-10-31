import Foundation

/// Manages sensor reliability scores and provides weighted Bayesian updates
final class SensorReliability {
    // MARK: - Types
    
    /// Represents a sensor's reliability metrics
    struct ReliabilityMetrics {
        var score: Double  // 0-1 reliability score
        var updateCount: Int
        var lastUpdateTime: Date
        var recentErrors: Int
        var consecutiveSuccesses: Int
    }
    
    // MARK: - Properties
    
    /// Default reliability score for new sensors
    private let defaultReliability: Double = 0.8
    
    /// Minimum reliability score
    private let minReliability: Double = 0.2
    
    /// Maximum reliability score
    private let maxReliability: Double = 0.99
    
    /// Error penalty (reduces reliability score)
    private let errorPenalty: Double = 0.1
    
    /// Success bonus (increases reliability score)
    private let successBonus: Double = 0.05
    
    /// Consecutive success threshold for bonus
    private let consecutiveSuccessThreshold = 10
    
    /// Storage for sensor reliability metrics
    private var sensorMetrics: [String: ReliabilityMetrics] = [:]
    
    /// Queue for thread-safe access
    private let queue = DispatchQueue(label: "com.novinintelligence.sensorreliability")
    
    // MARK: - Methods
    
    /// Get reliability score for a sensor
    /// - Parameter sensorId: Unique sensor identifier
    /// - Returns: Reliability score (0-1)
    func getReliability(for sensorId: String) -> Double {
        queue.sync {
            return sensorMetrics[sensorId]?.score ?? defaultReliability
        }
    }
    
    /// Update sensor reliability based on event outcome
    /// - Parameters:
    ///   - sensorId: Unique sensor identifier
    ///   - success: Whether the sensor reading was accurate
    ///   - timestamp: Time of the event
    func updateReliability(for sensorId: String, success: Bool, timestamp: Date = Date()) {
        queue.async {
            var metrics = self.sensorMetrics[sensorId] ?? ReliabilityMetrics(
                score: self.defaultReliability,
                updateCount: 0,
                lastUpdateTime: timestamp,
                recentErrors: 0,
                consecutiveSuccesses: 0
            )
            
            if success {
                // Increase reliability on success
                metrics.consecutiveSuccesses += 1
                metrics.recentErrors = max(0, metrics.recentErrors - 1)
                
                // Apply bonus for consistent success
                if metrics.consecutiveSuccesses >= self.consecutiveSuccessThreshold {
                    metrics.score = min(
                        self.maxReliability,
                        metrics.score + self.successBonus
                    )
                    metrics.consecutiveSuccesses = 0  // Reset counter
                }
            } else {
                // Decrease reliability on error
                metrics.score = max(
                    self.minReliability,
                    metrics.score - self.errorPenalty
                )
                metrics.recentErrors += 1
                metrics.consecutiveSuccesses = 0
            }
            
            // Update metadata
            metrics.updateCount += 1
            metrics.lastUpdateTime = timestamp
            
            self.sensorMetrics[sensorId] = metrics
        }
    }
    
    /// Apply reliability weighting to Bayesian likelihood
    /// - Parameters:
    ///   - likelihood: Original likelihood value
    ///   - sensorId: Sensor that provided the evidence
    /// - Returns: Weighted likelihood value
    func weightLikelihood(_ likelihood: Double, for sensorId: String) -> Double {
        let reliability = getReliability(for: sensorId)
        
        // Apply reliability as an exponent: likelihood^reliability
        // This dampens evidence from unreliable sensors
        return pow(likelihood, reliability)
    }
    
    /// Reset reliability for a sensor
    /// - Parameter sensorId: Sensor to reset
    func resetReliability(for sensorId: String) {
        queue.async {
            self.sensorMetrics.removeValue(forKey: sensorId)
        }
    }
    
    /// Reset all reliability metrics
    func resetAllReliability() {
        queue.async {
            self.sensorMetrics.removeAll()
        }
    }
    
    /// Get reliability metrics for all sensors
    /// - Returns: Dictionary of sensor IDs to their reliability metrics
    func getAllMetrics() -> [String: ReliabilityMetrics] {
        queue.sync {
            return self.sensorMetrics
        }
    }
    
    /// Get sensors with low reliability
    /// - Parameter threshold: Reliability threshold (default 0.5)
    /// - Returns: Array of sensor IDs with reliability below threshold
    func getLowReliabilitySensors(threshold: Double = 0.5) -> [String] {
        queue.sync {
            return self.sensorMetrics.filter { $0.value.score < threshold }.map { $0.key }
        }
    }
}
import Foundation

/// Manages dynamic prior probabilities using exponential moving averages
final class DynamicPriors {
    // MARK: - Types
    
    /// Represents a prior probability with its history
    struct Prior {
        var value: Double
        var alpha: Double  // EMA smoothing factor (0-1)
        var updateCount: Int
        var lastUpdateTime: Date
    }
    
    // MARK: - Properties
    
    /// Default EMA alpha value (smoothing factor)
    private let defaultAlpha: Double = 0.2
    
    /// Minimum update interval in seconds
    private let minUpdateInterval: TimeInterval = 300 // 5 minutes
    
    /// Maximum prior value to prevent extreme probabilities
    private let maxPrior: Double = 0.95
    
    /// Minimum prior value to prevent extreme probabilities
    private let minPrior: Double = 0.05
    
    /// Storage for priors by event type and home mode
    private var priors: [String: [String: Prior]] = [:]
    
    /// Queue for thread-safe access
    private let queue = DispatchQueue(label: "com.novinintelligence.dynamicpriors")
    
    // MARK: - Methods
    
    /// Get prior probability for an event type in a specific home mode
    /// - Parameters:
    ///   - eventType: Type of event (e.g., "motion", "doorbell")
    ///   - homeMode: Current home mode (e.g., "away", "home")
    /// - Returns: Prior probability (0-1)
    func getPrior(for eventType: String, in homeMode: String) -> Double {
        queue.sync {
            let key = normalizeKey(eventType)
            let modeKey = normalizeKey(homeMode)
            return priors[key]?[modeKey]?.value ?? defaultPrior(for: eventType, in: homeMode)
        }
    }
    
    /// Update prior probability based on event outcome
    /// - Parameters:
    ///   - eventType: Type of event
    ///   - homeMode: Current home mode
    ///   - outcome: True for real event, false for false alarm
    ///   - timestamp: Time of the event
    func updatePrior(for eventType: String, in homeMode: String, outcome: Bool, timestamp: Date = Date()) {
        queue.async {
            let key = self.normalizeKey(eventType)
            let modeKey = self.normalizeKey(homeMode)
            
            // Get or create prior
            var priorsByMode = self.priors[key] ?? [:]
            var prior = priorsByMode[modeKey] ?? Prior(
                value: self.defaultPrior(for: eventType, in: homeMode),
                alpha: self.defaultAlpha,
                updateCount: 0,
                lastUpdateTime: timestamp
            )
            
            // Check update interval
            let timeSinceLastUpdate = timestamp.timeIntervalSince(prior.lastUpdateTime)
            guard timeSinceLastUpdate >= self.minUpdateInterval else { return }
            
            // Update EMA
            let target = outcome ? 1.0 : 0.0
            prior.value = (prior.alpha * target) + ((1 - prior.alpha) * prior.value)
            
            // Clamp to valid range
            prior.value = min(self.maxPrior, max(self.minPrior, prior.value))
            
            // Update metadata
            prior.updateCount += 1
            prior.lastUpdateTime = timestamp
            
            // Adjust alpha based on update count (optional)
            if prior.updateCount > 100 {
                prior.alpha = max(0.05, prior.alpha * 0.95) // Gradually reduce alpha
            }
            
            // Store updated prior
            priorsByMode[modeKey] = prior
            self.priors[key] = priorsByMode
        }
    }
    
    /// Reset priors for an event type
    /// - Parameter eventType: Type of event to reset
    func resetPriors(for eventType: String) {
        queue.async {
            let key = self.normalizeKey(eventType)
            self.priors.removeValue(forKey: key)
        }
    }
    
    /// Reset all priors
    func resetAllPriors() {
        queue.async {
            self.priors.removeAll()
        }
    }
    
    // MARK: - Private Methods
    
    /// Normalize key for consistent storage
    private func normalizeKey(_ key: String) -> String {
        return key.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    /// Get default prior for event type and mode
    private func defaultPrior(for eventType: String, in homeMode: String) -> Double {
        // Default priors based on event type and home mode
        let normalizedType = normalizeKey(eventType)
        let normalizedMode = normalizeKey(homeMode)
        
        switch (normalizedType, normalizedMode) {
        case ("motion", "away"):
            return 0.8 // Higher suspicion for motion when away
        case ("motion", "home"):
            return 0.3 // Lower suspicion for motion when home
        case ("doorbell", _):
            return 0.2 // Generally low suspicion for doorbell
        case ("glassbreak", _):
            return 0.9 // High suspicion for glass break
        case ("smoke", _), ("co2", _):
            return 0.9 // High suspicion for environmental hazards
        default:
            return 0.5 // Neutral prior for unknown combinations
        }
    }
}
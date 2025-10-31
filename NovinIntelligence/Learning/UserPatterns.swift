//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Enterprise AI: On-device user pattern learning
/// Privacy-safe, no cloud sync, learns from user feedback
public class UserPatterns: Codable {
    
    // MARK: - Pattern Data
    
    /// Delivery frequency (0-1 normalized, weekly average)
    public private(set) var deliveryFrequency: Double
    
    /// False positive history by event type
    public private(set) var falsePositiveHistory: [String: Int]
    
    /// Event dismissal timestamps for pattern analysis
    private var dismissalTimestamps: [Date]
    
    /// Total events assessed
    public private(set) var totalEventsAssessed: Int
    
    /// Total user interactions
    public private(set) var totalUserInteractions: Int
    
    /// Last learning update
    public private(set) var lastUpdated: Date
    
    // MARK: - Uncertainty Learning Data (NEW)
    
    /// History of uncertainty scenarios and their outcomes
    private var uncertaintyScenarios: [UncertaintyScenario] = []
    
    /// Frequency of uncertainty factors encountered
    private var uncertaintyFactorFrequency: [String: Int] = [:]
    
    /// Count of scenarios where delayed reasoning improved assessment
    private var uncertaintyImprovementCount: Int = 0
    
    // MARK: - Configuration
    
    private let maxHistorySize: Int = 1000
    private let learningRate: Double
    
    // MARK: - Context Engine Components (NEW)
    var spatialMemory: SpatialMemory = SpatialMemory()
    var routineLearner: RoutineLearner = RoutineLearner()
    var environmentalProfiler: EnvironmentalProfiler = EnvironmentalProfiler()
    
    // MARK: - Initialization
    
    public init(learningRate: Double = 0.05) {
        self.deliveryFrequency = 0.3  // Default: moderate delivery frequency
        self.falsePositiveHistory = [:]
        self.dismissalTimestamps = []
        self.totalEventsAssessed = 0
        self.totalUserInteractions = 0
        self.lastUpdated = Date()
        self.uncertaintyScenarios = []
        self.uncertaintyFactorFrequency = [:]
        self.uncertaintyImprovementCount = 0
        self.learningRate = learningRate
    }
    
    // MARK: - Learning Methods
    
    /// Update patterns based on user feedback
    /// - Parameters:
    ///   - eventType: Type of event (e.g., "doorbell_motion")
    ///   - wasFalsePositive: Whether user marked as false positive
    ///   - timestamp: When the event occurred
    public func learn(eventType: String, wasFalsePositive: Bool, timestamp: Date = Date()) {
        totalUserInteractions += 1
        
        if wasFalsePositive {
            // Increment false positive count
            falsePositiveHistory[eventType, default: 0] += 1
            dismissalTimestamps.append(timestamp)
            
            // Update delivery frequency if delivery-related event
            if eventType.contains("doorbell") || eventType.contains("motion") {
                deliveryFrequency = min(1.0, deliveryFrequency + learningRate)
            }
            
            // Trim history to max size
            if dismissalTimestamps.count > maxHistorySize {
                dismissalTimestamps.removeFirst(dismissalTimestamps.count - maxHistorySize)
            }
        }
        
        lastUpdated = Date()
    }

    /// Learn extended context from a decision outcome (NEW)
    func learnContext(
        eventType: String,
        timestamp: Date,
        location: String?,
        sensorId: String?,
        weatherData: WeatherData?,
        wasFalseAlarm: Bool
    ) {
        // Preserve existing learning
        learn(eventType: eventType, wasFalsePositive: wasFalseAlarm, timestamp: timestamp)
        
        if let sensor = sensorId {
            let hour = Calendar.current.component(.hour, from: timestamp)
            let qctx = QuirkContext(hour: hour, windSpeed: weatherData?.windSpeed)
            spatialMemory.learn(sensorId: sensor, context: qctx, wasFalseAlarm: wasFalseAlarm)
            environmentalProfiler.observe(sensorId: sensor, timestamp: timestamp, weatherData: weatherData, wasFalseAlarm: wasFalseAlarm)
        }
        
        if let et = Optional(EventType.parse(eventType)) {
            routineLearner.observe(eventType: et, timestamp: timestamp, location: location, userDismissed: wasFalseAlarm)
        }
    }
    
    /// Learn from uncertainty scenarios and delayed reasoning outcomes
    func learnFromUncertaintyScenario(
        eventType: String,
        timestamp: Date,
        uncertaintyFactors: [String],
        uncertaintyScore: Double,
        delayDurationMs: Double,
        initialAssessment: String,
        finalAssessment: String,
        userFeedback: Bool?,
        location: String? = nil,
        sensorId: String? = nil
    ) {
        // Record the uncertainty scenario
        uncertaintyScenarios.append(UncertaintyScenario(
            eventType: eventType,
            timestamp: timestamp,
            uncertaintyFactors: uncertaintyFactors,
            uncertaintyScore: uncertaintyScore,
            delayDurationMs: delayDurationMs,
            initialAssessment: initialAssessment,
            finalAssessment: finalAssessment,
            userFeedback: userFeedback,
            location: location,
            sensorId: sensorId
        ))
        
        // Trim history to prevent memory bloat
        if uncertaintyScenarios.count > maxHistorySize {
            uncertaintyScenarios.removeFirst(uncertaintyScenarios.count - maxHistorySize)
        }
        
        // Learn patterns from uncertainty factors
        for factor in uncertaintyFactors {
            uncertaintyFactorFrequency[factor, default: 0] += 1
        }
        
        // Track improvement patterns
        let improved = assessmentImproved(initial: initialAssessment, final: finalAssessment)
        if improved {
            uncertaintyImprovementCount += 1
        }
        
        // Update learning from context if available
        if let feedback = userFeedback {
            learnContext(
                eventType: eventType,
                timestamp: timestamp,
                location: location,
                sensorId: sensorId,
                weatherData: nil,
                wasFalseAlarm: !feedback
            )
        }
        
        lastUpdated = Date()
    }
    
    /// Analyze what the AI has learned from uncertainty scenarios
    func getUncertaintyLearningInsights() -> UncertaintyLearningInsights {
        let recentScenarios = uncertaintyScenarios.filter { scenario in
            abs(scenario.timestamp.timeIntervalSinceNow) < 30 * 24 * 3600  // Last 30 days
        }
        
        // Calculate improvement rate
        let improvedCount = recentScenarios.filter { scenario in
            assessmentImproved(initial: scenario.initialAssessment, final: scenario.finalAssessment)
        }.count
        
        let improvementRate = recentScenarios.isEmpty ? 0.0 : Double(improvedCount) / Double(recentScenarios.count)
        
        // Find most common uncertainty factors
        let factorCounts = recentScenarios.flatMap { $0.uncertaintyFactors }
            .reduce(into: [String: Int]()) { counts, factor in
                counts[factor, default: 0] += 1
            }
        
        let topFactors = factorCounts.sorted { $0.value > $1.value }
            .prefix(5)
            .map { $0.key }
        
        // Calculate average delay effectiveness
        let delayedScenarios = recentScenarios.filter { $0.delayDurationMs > 0 }
        let avgDelayDuration = delayedScenarios.isEmpty ? 0.0 : 
            delayedScenarios.map { $0.delayDurationMs }.reduce(0, +) / Double(delayedScenarios.count)
        
        // Analyze prowler-specific learning
        let prowlerScenarios = recentScenarios.filter { $0.eventType.contains("prowler") || $0.eventType.contains("motion") }
        let prowlerImprovementRate = prowlerScenarios.isEmpty ? 0.0 : 
            Double(prowlerScenarios.filter { assessmentImproved(initial: $0.initialAssessment, final: $0.finalAssessment) }.count) / Double(prowlerScenarios.count)
        
        return UncertaintyLearningInsights(
            totalUncertaintyScenarios: recentScenarios.count,
            improvementRate: improvementRate,
            topUncertaintyFactors: Array(topFactors),
            averageDelayDuration: avgDelayDuration,
            prowlerSpecificImprovementRate: prowlerImprovementRate,
            learningTrends: analyzeLearningTrends(scenarios: recentScenarios)
        )
    }
    
    /// Determine if final assessment was better than initial
    private func assessmentImproved(initial: String, final: String) -> Bool {
        let threatLevels = ["low": 1, "standard": 2, "elevated": 3, "critical": 4]
        
        // If we have threat level information, compare appropriately
        if let initialLevel = threatLevels[initial.lowercased()],
           let finalLevel = threatLevels[final.lowercased()] {
            // Improvement could be either direction depending on context
            // For now, consider any change as potential improvement
            return initialLevel != finalLevel
        }
        
        // For non-threat level assessments, consider any refinement as improvement
        return initial != final
    }
    
    /// Analyze learning trends over time
    private func analyzeLearningTrends(scenarios: [UncertaintyScenario]) -> [String] {
        var trends: [String] = []
        
        // Group scenarios by week
        let calendar = Calendar.current
        let weeklyGroups = Dictionary(grouping: scenarios) { scenario in
            calendar.component(.weekOfYear, from: scenario.timestamp)
        }
        
        // Analyze improvement trends
        let sortedWeeks = weeklyGroups.keys.sorted()
        if sortedWeeks.count >= 2 {
            let recentWeeks = sortedWeeks.suffix(2)
            let olderWeek = weeklyGroups[recentWeeks.first!] ?? []
            let newerWeek = weeklyGroups[recentWeeks.last!] ?? []
            
            let olderImprovementRate = olderWeek.isEmpty ? 0.0 : 
                Double(olderWeek.filter { assessmentImproved(initial: $0.initialAssessment, final: $0.finalAssessment) }.count) / Double(olderWeek.count)
            let newerImprovementRate = newerWeek.isEmpty ? 0.0 : 
                Double(newerWeek.filter { assessmentImproved(initial: $0.initialAssessment, final: $0.finalAssessment) }.count) / Double(newerWeek.count)
            
            if newerImprovementRate > olderImprovementRate + 0.1 {
                trends.append("Uncertainty resolution improving over time")
            } else if newerImprovementRate < olderImprovementRate - 0.1 {
                trends.append("Uncertainty resolution declining - may need recalibration")
            } else {
                trends.append("Uncertainty resolution stable")
            }
        }
        
        // Analyze delay effectiveness
        let delayedScenarios = scenarios.filter { $0.delayDurationMs > 0 }
        if !delayedScenarios.isEmpty {
            let delayImprovementRate = Double(delayedScenarios.filter { 
                assessmentImproved(initial: $0.initialAssessment, final: $0.finalAssessment) 
            }.count) / Double(delayedScenarios.count)
            
            if delayImprovementRate > 0.7 {
                trends.append("Delayed reasoning highly effective")
            } else if delayImprovementRate > 0.5 {
                trends.append("Delayed reasoning moderately effective")
            } else {
                trends.append("Delayed reasoning needs optimization")
            }
        }
        
        return trends
    }

    /// Record event assessment (for telemetry)
    public func recordAssessment() {
        totalEventsAssessed += 1
    }
    
    /// Get dampening factor for event type based on learned patterns
    /// - Parameter eventType: Event type to analyze
    /// - Returns: Dampening factor (0-1, lower = more dampening)
    public func getDampeningFactor(for eventType: String) -> Double {
        let falsePositiveCount = falsePositiveHistory[eventType] ?? 0
        
        // More false positives = more dampening
        if falsePositiveCount > 20 {
            return 0.5  // Heavy dampening
        } else if falsePositiveCount > 10 {
            return 0.7  // Moderate dampening
        } else if falsePositiveCount > 5 {
            return 0.85 // Light dampening
        }
        
        return 1.0  // No pattern-based dampening
    }
    
    /// Get delivery pattern insights
    public func getDeliveryPatternInsights() -> DeliveryPatternInsights {
        // Analyze dismissal timestamps for patterns
        let recentDismissals = dismissalTimestamps.filter { timestamp in
            abs(timestamp.timeIntervalSinceNow) < 7 * 24 * 3600  // Last 7 days
        }
        
        let calendar = Calendar.current
        var hourHistogram: [Int: Int] = [:]
        var dayHistogram: [Int: Int] = [:]
        
        for timestamp in recentDismissals {
            let hour = calendar.component(.hour, from: timestamp)
            let weekday = calendar.component(.weekday, from: timestamp)
            
            hourHistogram[hour, default: 0] += 1
            dayHistogram[weekday, default: 0] += 1
        }
        
        // Find peak delivery hours
        let peakDeliveryHour = hourHistogram.max(by: { $0.value < $1.value })?.key ?? 14
        let peakDeliveryDay = dayHistogram.max(by: { $0.value < $1.value })?.key ?? 3  // Wednesday
        
        return DeliveryPatternInsights(
            averageDeliveriesPerWeek: Double(recentDismissals.count),
            peakDeliveryHour: peakDeliveryHour,
            peakDeliveryDay: peakDeliveryDay,
            deliveryFrequency: deliveryFrequency
        )
    }
    
    /// Get false positive rate
    public func getFalsePositiveRate() -> Double {
        guard totalEventsAssessed > 0 else { return 0.0 }
        let totalFalsePositives = falsePositiveHistory.values.reduce(0, +)
        return Double(totalFalsePositives) / Double(totalEventsAssessed)
    }
    
    /// Reset patterns (for testing or user request)
    public func reset() {
        deliveryFrequency = 0.3
        falsePositiveHistory.removeAll()
        dismissalTimestamps.removeAll()
        totalEventsAssessed = 0
        totalUserInteractions = 0
        lastUpdated = Date()
    }
    
    // MARK: - Persistence
    
    private static let storageKey = "com.novinintelligence.userpatterns"
    
    /// Save patterns to UserDefaults (on-device, privacy-safe)
    public func save() throws {
        let encoder = JSONEncoder()
        let data = try encoder.encode(self)
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
    
    /// Load patterns from UserDefaults
    public static func load(learningRate: Double = 0.05) -> UserPatterns {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let patterns = try? JSONDecoder().decode(UserPatterns.self, from: data) else {
            return UserPatterns(learningRate: learningRate)
        }
        return patterns
    }
}

/// Insights from delivery pattern analysis
public struct DeliveryPatternInsights {
    public let averageDeliveriesPerWeek: Double
    public let peakDeliveryHour: Int
    public let peakDeliveryDay: Int  // 1=Sunday, 2=Monday, etc.
    public let deliveryFrequency: Double
}


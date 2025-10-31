//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation
import Accelerate

@available(iOS 15.0, macOS 12.0, *)
public enum EnhancedFeatureEngineering {
    public static let featureVectorCount = 16
    private static let calendar = Calendar(identifier: .gregorian)
    
    public static func extractTemporalFeatures(hour: Int, weekday: Int, month: Int) -> [Double] {
        let hourValue = Double(hour)
        let weekdayValue = Double(weekday)
        let monthValue = Double(month)
        return [
            sin(2 * .pi * hourValue / 24),
            cos(2 * .pi * hourValue / 24),
            sin(4 * .pi * hourValue / 24),
            cos(4 * .pi * hourValue / 24),
            hourValue / 24.0,
            abs(hourValue - 12) / 12.0,
            sin(2 * .pi * weekdayValue / 7),
            cos(2 * .pi * weekdayValue / 7),
            sin(2 * .pi * monthValue / 12),
            cos(2 * .pi * monthValue / 12)
        ]
    }
    
    public static func extractSpatialFeatures(latitude: Double, longitude: Double, crimeRate: Double) -> [Double] {
        return [
            (latitude + 90) / 180,
            (longitude + 180) / 360,
            crimeRate,
            sqrt(abs(latitude)) / sqrt(90.0),
            sqrt(abs(longitude)) / sqrt(180.0),
            min(1.0, max(0.0, crimeRate * crimeRate))
        ]
    }
    
    public static func assembleFeatureVector(from request: [String: Any]) -> [Double] {
        let timestamp: TimeInterval = {
            if let value = request["timestamp"] as? TimeInterval { return value }
            if let string = request["timestamp"] as? String,
               let date = ISO8601DateFormatter().date(from: string) {
                return date.timeIntervalSince1970
            }
            return Date().timeIntervalSince1970
        }()
        
        let date = Date(timeIntervalSince1970: timestamp)
        let hour = calendar.component(.hour, from: date)
        let weekday = calendar.component(.weekday, from: date) - 1
        let month = calendar.component(.month, from: date)
        
        let spatialContainer = (request["location"] as? [String: Any]) ??
                               (request["metadata"] as? [String: Any]) ?? [:]
        let latitude = (spatialContainer["latitude"] as? Double) ?? 0
        let longitude = (spatialContainer["longitude"] as? Double) ?? 0
        let crimeRate = (spatialContainer["crime_rate"] as? Double) ??
                        ((request["crime_context"] as? [String: Any])?["crime_rate_24h"] as? Double) ?? 0
        
        var vector = extractTemporalFeatures(hour: hour, weekday: max(0, min(6, weekday)), month: month)
        vector += extractSpatialFeatures(latitude: latitude, longitude: longitude, crimeRate: crimeRate)
        
        if vector.count < featureVectorCount {
            vector += Array(repeating: 0.0, count: featureVectorCount - vector.count)
        } else if vector.count > featureVectorCount {
            vector = Array(vector.prefix(featureVectorCount))
        }
        return vector
    }
}

@available(iOS 15.0, macOS 12.0, *)
public final class EnhancedRegression {
    private var weights: [Double]
    private let learningRate: Double
    private let regularization: Double
    
    public init(inputSize: Int, learningRate: Double = 0.01, regularization: Double = 0.001) {
        self.weights = Array(repeating: 0.0, count: inputSize)
        self.learningRate = learningRate
        self.regularization = regularization
    }
    
    public func predict(_ x: [Double]) -> Double {
        guard !weights.isEmpty, weights.count == x.count else { return 0 }
        
        var result: Double = 0.0
        vDSP_dotprD(x, 1, weights, 1, &result, vDSP_Length(x.count))
        
        return result.clamped(to: 0...1)
    }
    
    public func update(features x: [Double], target y: Double) {
        guard weights.count == x.count else { return }
        let prediction = predict(x)
        let error = (y - prediction)
        for i in 0..<weights.count {
            let gradient = error * x[i] - regularization * weights[i]
            weights[i] += learningRate * gradient
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
public struct EnhancedMotionAnalyzer {
    public enum ActivityType: String {
        case stationary, walking, running, vehicle, pet, package_drop, loitering, unknown
    }
    
    public struct MotionFeatures {
        public let duration: TimeInterval
        public let energy: Double
        public let peakIntensity: Double
        public let vectorNorm: Double
        public let activityType: ActivityType
        public let confidence: Double
    }
    
    public static func analyzeMotionVector(_ rawData: [Double], duration: TimeInterval) -> MotionFeatures {
        guard !rawData.isEmpty else {
            return MotionFeatures(duration: 0, energy: 0, peakIntensity: 0, vectorNorm: 0, activityType: .stationary, confidence: 1.0)
        }
        
        var mutableData = rawData
        var sum: Double = 0.0
        vDSP_svesqD(&mutableData, 1, &sum, vDSP_Length(rawData.count))
        let energy = sqrt(sum / Double(rawData.count)).clamped(to: 0...1)
        let peak = rawData.max() ?? 0.0
        var norm: Double = 0.0
        vDSP_svesqD(&mutableData, 1, &norm, vDSP_Length(rawData.count))
        let vectorNorm = sqrt(norm)
        
        let (activityType, confidence): (ActivityType, Double) = {
            if energy < 0.1 && duration < 2 {
                return (.stationary, 0.95)
            } else if duration < 10 && energy < 0.4 {
                return (.package_drop, 0.88)
            } else if duration < 15 && energy < 0.5 {
                return (.pet, 0.82)
            } else if duration > 30 && energy > 0.3 && energy < 0.6 {
                return (.loitering, 0.85)
            } else if energy > 0.7 || peak > 0.8 {
                return (.running, 0.90)
            } else if energy > 0.3 && energy < 0.7 && duration > 5 {
                return (.walking, 0.80)
            } else {
                return (.unknown, 0.50)
            }
        }()
        
        return MotionFeatures(duration: duration, energy: energy, peakIntensity: peak, vectorNorm: vectorNorm, activityType: activityType, confidence: confidence)
    }
}

@available(iOS 15.0, macOS 12.0, *)
public final class RandomFourierFeatures {
    private let omega: [[Double]]
    private let b: [Double]
    
    public init(inputSize: Int, outputSize: Int) {
        self.omega = (0..<outputSize).map { _ in (0..<inputSize).map { _ in Double.random(in: -1...1) } }
        self.b = (0..<outputSize).map { _ in Double.random(in: 0...2 * .pi) }
    }
    
    public func transform(_ x: [Double]) -> [Double] {
        return omega.enumerated().map { index, weights in
            let dot = zip(weights, x).reduce(0.0) { $0 + $1.0 * $1.1 }
            return cos(dot + b[index])
        }
    }
}

@available(iOS 15.0, macOS 12.0, *)
public final class EnhancedUserPatterns {
    private var falsePositives: [String: Double] = [:]
    private var lastUpdate: [String: Date] = [:]
    private let learningRate: Double
    private let maxHistorySize: Int
    
    public init(learningRate: Double = 0.05, maxHistorySize: Int = 1000) {
        self.learningRate = learningRate
        self.maxHistorySize = maxHistorySize
    }
    
    public func learn(eventType: String, wasFalsePositive: Bool) {
        let now = Date()
        let decayFactor = exp(-(now.timeIntervalSince(lastUpdate[eventType] ?? now) / 86400))
        falsePositives[eventType] = (falsePositives[eventType] ?? 0) * decayFactor + (wasFalsePositive ? learningRate : 0)
        lastUpdate[eventType] = now
        if falsePositives.count > maxHistorySize {
            falsePositives.removeValue(forKey: falsePositives.keys.first!)
        }
    }
    
    public func getDampeningFactor(for eventType: String) -> Double {
        let value = falsePositives[eventType] ?? 0
        switch value {
        case let count where count > 20: return 0.5
        case let count where count > 10: return 0.7
        case let count where count > 5: return 0.85
        default: return 1.0
        }
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        return min(range.upperBound, max(range.lowerBound, self))
    }
}
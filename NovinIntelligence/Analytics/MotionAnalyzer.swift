import Foundation
import Darwin

@available(iOS 15.0, macOS 12.0, *)
public struct MotionAnalyzer {
    public enum ActivityType: String {
        case stationary
        case walking
        case running
        case vehicle
        case pet
        case package_drop
        case loitering
        case playing
        case unknown
    }
    
    public struct MotionFeatures {
        public let duration: Double
        public let energy: Double
        public let peakIntensity: Double
        public let vectorNorm: Double
        public let variance: Double
        public let activity: ActivityType
        public let confidence: Double
        public let pattern: String?
    }
    
    private static func detectMotionPattern(_ data: [Double], duration: Double) -> String {
        let variance = calculateVariance(data)
        let peaks = findPeaks(data)
        let peakInterval = duration / Double(peaks.count + 1)
        
        if peaks.count >= 3 && peakInterval < 2.0 {
            return "repetitive"
        } else if variance > 0.3 {
            return "erratic"
        } else {
            return "sustained"
        }
    }
    
    private static func findPeaks(_ data: [Double]) -> [Int] {
        var peaks: [Int] = []
        guard data.count > 2 else { return peaks }
        
        for i in 1..<data.count-1 {
            if data[i] > data[i-1] && data[i] > data[i+1] {
                peaks.append(i)
            }
        }
        return peaks
    }
    
    private static func calculateEnergy(_ data: [Double]) -> Double {
        let sum = data.reduce(0.0) { $0 + ($1 * $1) }
        return sqrt(sum / Double(data.count))
    }
    
    private static func calculateVectorNorm(_ data: [Double]) -> Double {
        let sum = data.reduce(0.0) { $0 + abs($1) }
        return sum / Double(data.count)
    }
    
    private static func calculateVariance(_ data: [Double]) -> Double {
        let mean = data.reduce(0.0, +) / Double(data.count)
        let sumSquaredDiff = data.reduce(0.0) { $0 + pow($1 - mean, 2) }
        return sumSquaredDiff / Double(data.count)
    }
    
    private static func classifyActivity(
        energy: Double,
        variance: Double,
        duration: Double,
        pattern: String
    ) -> (type: ActivityType, confidence: Double) {
        // Playing detection
        if pattern == "repetitive" && energy > 0.6 && variance > 0.1 {
            return (.playing, 0.85)
        }
        
        // Other activity classifications
        if energy < 0.1 {
            return (.stationary, 0.9)
        } else if energy < 0.3 {
            return (.walking, 0.8)
        } else if energy < 0.6 {
            return (.running, 0.75)
        } else if variance > 0.4 {
            return (.pet, 0.7)
        } else if duration < 2.0 {
            return (.package_drop, 0.8)
        } else if duration > 30.0 && variance < 0.2 {
            return (.loitering, 0.7)
        } else if pattern == "sustained" && energy > 0.4 {
            return (.vehicle, 0.8)
        }
        
        return (.unknown, 0.5)
    }
    
    public static func analyzeMotionVector(_ data: [Double], duration: Double) -> MotionFeatures {
        let energy = calculateEnergy(data)
        let vectorNorm = calculateVectorNorm(data)
        let variance = calculateVariance(data)
        let pattern = detectMotionPattern(data, duration: duration)
        let peakIntensity = data.max() ?? 0.0
        
        let (activity, confidence) = classifyActivity(
            energy: energy,
            variance: variance,
            duration: duration,
            pattern: pattern
        )
        
        return MotionFeatures(
            duration: duration,
            energy: energy,
            peakIntensity: peakIntensity,
            vectorNorm: vectorNorm,
            variance: variance,
            activity: activity,
            confidence: confidence,
            pattern: pattern
        )
    }
    
    public static func analyzeFromMetadata(_ metadata: [String: Any]) -> MotionFeatures? {
        guard let duration = metadata["duration"] as? Double,
              let rawData = metadata["motion_data"] as? [Double] else {
            return nil
        }
        
        return analyzeMotionVector(rawData, duration: duration)
    }
}

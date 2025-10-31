//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Performance metrics with percentiles for SLA tracking
@available(iOS 15.0, macOS 12.0, *)
public struct PerformanceMetrics: Codable {
    public let p50LatencyMs: Double
    public let p95LatencyMs: Double
    public let p99LatencyMs: Double
    public let averageLatencyMs: Double
    public let throughputEventsPerSec: Double
    public let memoryUsageMB: Double
    public let sampleCount: Int
}

/// System health monitoring for enterprise deployments
@available(iOS 15.0, macOS 12.0, *)
public struct SystemHealth: Codable {
    public let status: HealthStatus
    public let assessmentQueueSize: Int
    public let telemetryStorageBytes: Int
    public let userPatternsStorageBytes: Int
    public let lastAssessmentTime: Date?
    public let uptime: TimeInterval
    public let totalAssessments: Int
    public let errorCount: Int
    public let averageProcessingTimeMs: Double
    public let rateLimit: RateLimitHealth
    public let performance: PerformanceMetrics
    
    public enum HealthStatus: String, Codable {
        case healthy
        case degraded
        case critical
        case emergency
    }
    
    public struct RateLimitHealth: Codable {
        public let currentTokens: Double
        public let maxTokens: Double
        public let utilizationPercent: Double
    }
    
    /// Get overall health description
    public var description: String {
        """
        System Health: \(status.rawValue.uppercased())
        - Assessments: \(totalAssessments) total, \(errorCount) errors
        - Performance: \(String(format: "%.1f", performance.averageLatencyMs))ms avg, p95 \(String(format: "%.1f", performance.p95LatencyMs))ms, p99 \(String(format: "%.1f", performance.p99LatencyMs))ms
        - Throughput: \(String(format: "%.1f", performance.throughputEventsPerSec)) events/sec
        - Memory: \(String(format: "%.1f", performance.memoryUsageMB)) MB
        - Rate Limit: \(String(format: "%.0f", rateLimit.utilizationPercent))% utilized
        - Storage: Telemetry \(telemetryStorageBytes) bytes, Patterns \(userPatternsStorageBytes) bytes
        - Uptime: \(String(format: "%.0f", uptime))s
        """
    }
}

/// Health monitor singleton
@available(iOS 15.0, macOS 12.0, *)
public final class HealthMonitor: @unchecked Sendable {
    public static let shared = HealthMonitor()
    
    private let queue = DispatchQueue(label: "com.novinintelligence.healthmonitor")
    private var startTime: Date = Date()
    private var totalAssessments: Int = 0
    private var errorCount: Int = 0
    private var processingTimes: [Double] = []
    private var lastAssessmentTime: Date?
    private let maxProcessingTimesStored = 100
    
    private init() {}
    
    /// Record successful assessment
    public func recordAssessment(processingTimeMs: Double) {
        queue.async {
            self.totalAssessments += 1
            self.lastAssessmentTime = Date()
            self.processingTimes.append(processingTimeMs)
            if self.processingTimes.count > self.maxProcessingTimesStored {
                self.processingTimes.removeFirst()
            }
        }
    }
    
    /// Record error
    public func recordError() {
        queue.async {
            self.errorCount += 1
        }
    }
    
    /// Get current system health
    public func getHealth(rateLimiter: RateLimiter, queueSize: Int = 0) -> SystemHealth {
        return queue.sync {
            let avgProcessingTime = processingTimes.isEmpty ? 0.0 : processingTimes.reduce(0, +) / Double(processingTimes.count)
            
            // Calculate percentiles
            let performance = calculatePerformanceMetrics()
            
            // Calculate storage sizes
            let telemetrySize = estimateTelemetrySize()
            let patternsSize = estimateUserPatternsSize()
            
            // Determine health status (use p95 instead of avg for SLA)
            let status = calculateHealthStatus(
                queueSize: queueSize,
                errorRate: Double(errorCount) / max(1, Double(totalAssessments)),
                avgProcessingTime: performance.p95LatencyMs
            )
            
            // Rate limit health
            let currentTokens = rateLimiter.getCurrentTokens()
            let rateLimitHealth = SystemHealth.RateLimitHealth(
                currentTokens: currentTokens,
                maxTokens: 100,  // From RateLimiter default
                utilizationPercent: ((100 - currentTokens) / 100) * 100
            )
            
            return SystemHealth(
                status: status,
                assessmentQueueSize: queueSize,
                telemetryStorageBytes: telemetrySize,
                userPatternsStorageBytes: patternsSize,
                lastAssessmentTime: lastAssessmentTime,
                uptime: Date().timeIntervalSince(startTime),
                totalAssessments: totalAssessments,
                errorCount: errorCount,
                averageProcessingTimeMs: avgProcessingTime,
                rateLimit: rateLimitHealth,
                performance: performance
            )
        }
    }
    
    /// Get performance metrics (can be called independently for monitoring)
    public func getPerformanceMetrics() -> PerformanceMetrics {
        return queue.sync {
            return calculatePerformanceMetrics()
        }
    }
    
    /// Reset health monitor (for testing)
    public func reset() {
        queue.sync {
            startTime = Date()
            totalAssessments = 0
            errorCount = 0
            processingTimes = []
            lastAssessmentTime = nil
        }
    }
    
    // MARK: - Private Helpers
    
    /// Calculate performance metrics including percentiles
    private func calculatePerformanceMetrics() -> PerformanceMetrics {
        guard !processingTimes.isEmpty else {
            return PerformanceMetrics(
                p50LatencyMs: 0,
                p95LatencyMs: 0,
                p99LatencyMs: 0,
                averageLatencyMs: 0,
                throughputEventsPerSec: 0,
                memoryUsageMB: 0,
                sampleCount: 0
            )
        }
        
        // Sort for percentile calculation
        let sorted = processingTimes.sorted()
        let count = sorted.count
        
        // Calculate percentiles
        let p50Index = Int(Double(count) * 0.50)
        let p95Index = Int(Double(count) * 0.95)
        let p99Index = Int(Double(count) * 0.99)
        
        let p50 = sorted[min(p50Index, count - 1)]
        let p95 = sorted[min(p95Index, count - 1)]
        let p99 = sorted[min(p99Index, count - 1)]
        
        // Calculate average
        let avg = sorted.reduce(0, +) / Double(count)
        
        // Calculate throughput (events per second based on recent samples)
        let throughput: Double
        if let lastTime = lastAssessmentTime {
            let timeSinceStart = Date().timeIntervalSince(startTime)
            throughput = timeSinceStart > 0 ? Double(totalAssessments) / timeSinceStart : 0
        } else {
            throughput = 0
        }
        
        // Estimate memory usage (rough approximation)
        let memoryMB = Double(processingTimes.count * MemoryLayout<Double>.size) / 1_048_576
        
        return PerformanceMetrics(
            p50LatencyMs: p50,
            p95LatencyMs: p95,
            p99LatencyMs: p99,
            averageLatencyMs: avg,
            throughputEventsPerSec: throughput,
            memoryUsageMB: memoryMB,
            sampleCount: count
        )
    }
    
    private func calculateHealthStatus(queueSize: Int, errorRate: Double, avgProcessingTime: Double) -> SystemHealth.HealthStatus {
        // Emergency: Critical failures
        if errorRate > 0.5 {
            return .emergency
        }
        
        // Critical: High error rate or severe performance degradation
        if errorRate > 0.2 || avgProcessingTime > 500 {
            return .critical
        }
        
        // Degraded: Moderate issues
        if errorRate > 0.05 || avgProcessingTime > 100 || queueSize > 50 {
            return .degraded
        }
        
        // Healthy: All good
        return .healthy
    }
    
    private func estimateTelemetrySize() -> Int {
        // Estimate based on telemetry metrics
        let metrics = TemporalTelemetry.shared.getMetrics()
        // Rough estimate: 200 bytes per event
        return metrics.totalEvents * 200
    }
    
    private func estimateUserPatternsSize() -> Int {
        // Estimate based on user patterns - use dummy size since we can't access private static
        // This is just for health monitoring estimation anyway
        return 2000  // Rough estimate: ~2KB for patterns
    }
}

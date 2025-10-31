//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation
import os.log

/// Enterprise-grade circuit breaker for AI components
/// Prevents cascade failures and provides graceful degradation
@available(iOS 15.0, macOS 12.0, *)
public final class AICircuitBreaker: @unchecked Sendable {
    
    public enum State {
        case closed    // Normal operation
        case open      // Failing, reject requests
        case halfOpen  // Testing if service recovered
    }
    
    public enum CircuitBreakerError: Error, LocalizedError {
        case circuitOpen
        case circuitHalfOpenLimitExceeded
        case operationTimeout
        
        public var errorDescription: String? {
            switch self {
            case .circuitOpen:
                return "Circuit breaker is open - service unavailable"
            case .circuitHalfOpenLimitExceeded:
                return "Half-open circuit breaker request limit exceeded"
            case .operationTimeout:
                return "Operation timed out"
            }
        }
    }
    
    // MARK: - Configuration
    private let failureThreshold: Int
    private let recoveryTimeout: TimeInterval
    private let halfOpenMaxRequests: Int
    private let operationTimeout: TimeInterval
    private let logger: Logger
    
    // MARK: - State Management
    private let queue = DispatchQueue(label: "com.novinintelligence.circuitbreaker", attributes: .concurrent)
    private var _state: State = .closed
    private var _failureCount: Int = 0
    private var _lastFailureTime: Date?
    private var _halfOpenRequestCount: Int = 0
    private var _successCount: Int = 0
    private var _totalRequests: Int = 0
    
    // MARK: - Metrics
    public struct Metrics {
        public let state: State
        public let failureCount: Int
        public let successCount: Int
        public let totalRequests: Int
        public let failureRate: Double
        public let lastFailureTime: Date?
        public let uptime: TimeInterval
        
        public init(state: State, failureCount: Int, successCount: Int, totalRequests: Int, failureRate: Double, lastFailureTime: Date?, uptime: TimeInterval) {
            self.state = state
            self.failureCount = failureCount
            self.successCount = successCount
            self.totalRequests = totalRequests
            self.failureRate = failureRate
            self.lastFailureTime = lastFailureTime
            self.uptime = uptime
        }
    }
    
    private let startTime = Date()
    
    public init(
        failureThreshold: Int = 5,
        recoveryTimeout: TimeInterval = 30.0,
        halfOpenMaxRequests: Int = 3,
        operationTimeout: TimeInterval = 10.0
    ) {
        self.failureThreshold = failureThreshold
        self.recoveryTimeout = recoveryTimeout
        self.halfOpenMaxRequests = halfOpenMaxRequests
        self.operationTimeout = operationTimeout
        self.logger = Logger(subsystem: "com.novinintelligence", category: "circuit-breaker")
    }
    
    // MARK: - Public API
    
    /// Execute operation with circuit breaker protection
    public func execute<T>(_ operation: @escaping () async throws -> T) async throws -> T {
        // Check state synchronously
        try queue.sync(flags: .barrier) {
            _totalRequests += 1
            
            // Check if circuit should transition states
            try checkStateTransition()
            
            switch _state {
            case .open:
                logger.warning("Circuit breaker OPEN - rejecting request")
                throw CircuitBreakerError.circuitOpen
                
            case .halfOpen:
                guard _halfOpenRequestCount < halfOpenMaxRequests else {
                    logger.warning("Half-open circuit breaker at request limit")
                    throw CircuitBreakerError.circuitHalfOpenLimitExceeded
                }
                _halfOpenRequestCount += 1
                
            case .closed:
                break
            }
        }
        
        // Execute operation asynchronously
        do {
            let result = try await withTimeout(operationTimeout) {
                try await operation()
            }
            await self.onSuccess()
            return result
        } catch {
            await self.onFailure(error)
            throw error
        }
    }
    
    /// Execute operation with fallback
    public func executeWithFallback<T>(
        _ operation: @escaping () async throws -> T,
        fallback: @escaping () async throws -> T
    ) async throws -> T {
        do {
            return try await execute(operation)
        } catch CircuitBreakerError.circuitOpen {
            logger.info("Circuit breaker open - using fallback")
            return try await fallback()
        } catch {
            await onFailure(error)
            throw error
        }
    }
    
    /// Get current metrics
    public func getMetrics() -> Metrics {
        return queue.sync {
            let failureRate = _totalRequests > 0 ? Double(_failureCount) / Double(_totalRequests) : 0.0
            let uptime = Date().timeIntervalSince(startTime)
            
            return Metrics(
                state: _state,
                failureCount: _failureCount,
                successCount: _successCount,
                totalRequests: _totalRequests,
                failureRate: failureRate,
                lastFailureTime: _lastFailureTime,
                uptime: uptime
            )
        }
    }
    
    /// Reset circuit breaker (for testing/admin)
    public func reset() {
        queue.sync(flags: .barrier) {
            _state = .closed
            _failureCount = 0
            _halfOpenRequestCount = 0
            _lastFailureTime = nil
            logger.info("Circuit breaker reset to CLOSED state")
        }
    }
    
    // MARK: - Private Methods
    
    private func checkStateTransition() throws {
        let now = Date()
        
        switch _state {
        case .closed:
            if _failureCount >= failureThreshold {
                _state = .open
                _lastFailureTime = now
                logger.warning("Circuit breaker transitioned to OPEN state (failures: \(self._failureCount))")
            }
            
        case .open:
            if let lastFailure = _lastFailureTime,
               now.timeIntervalSince(lastFailure) >= recoveryTimeout {
                _state = .halfOpen
                _halfOpenRequestCount = 0
                logger.info("Circuit breaker transitioned to HALF-OPEN state")
            }
            
        case .halfOpen:
            // Handled in success/failure callbacks
            break
        }
    }
    
    private func onSuccess() async {
        queue.sync(flags: .barrier) {
            _successCount += 1
            
            switch _state {
            case .halfOpen:
                // If we've had enough successful requests, close the circuit
                if _halfOpenRequestCount >= halfOpenMaxRequests {
                    _state = .closed
                    _failureCount = 0
                    _halfOpenRequestCount = 0
                    logger.info("Circuit breaker transitioned to CLOSED state after successful recovery")
                }
                
            case .closed:
                // Reset failure count on success
                if _failureCount > 0 {
                    _failureCount = max(0, _failureCount - 1)
                }
                
            case .open:
                // Should not happen
                break
            }
        }
    }
    
    private func onFailure(_ error: Error) async {
        queue.sync(flags: .barrier) {
            _failureCount += 1
            _lastFailureTime = Date()
            
            switch _state {
            case .halfOpen:
                // Failure in half-open state - go back to open
                _state = .open
                _halfOpenRequestCount = 0
                logger.warning("Circuit breaker transitioned back to OPEN state after half-open failure")
                
            case .closed:
                // Check if we should open
                if _failureCount >= failureThreshold {
                    _state = .open
                    logger.warning("Circuit breaker transitioned to OPEN state due to failure threshold")
                }
                
            case .open:
                // Already open, just track the failure
                break
            }
            
            logger.error("Circuit breaker recorded failure: \(error.localizedDescription)")
        }
    }
    
    private func withTimeout<T>(_ timeout: TimeInterval, operation: @escaping () async throws -> T) async throws -> T {
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw CircuitBreakerError.operationTimeout
            }
            
            let result = try await group.next()!
            group.cancelAll()
            return result
        }
    }
}

// MARK: - Circuit Breaker Manager

/// Manages multiple circuit breakers for different AI components
@available(iOS 15.0, macOS 12.0, *)
public final class AICircuitBreakerManager: @unchecked Sendable {
    private var breakers: [String: AICircuitBreaker] = [:]
    private let queue = DispatchQueue(label: "com.novinintelligence.breaker-manager", attributes: .concurrent)
    
    public static let shared = AICircuitBreakerManager()
    
    private init() {}
    
    /// Get or create circuit breaker for component
    public func breaker(for component: String) -> AICircuitBreaker {
        return queue.sync {
            if let existing = breakers[component] {
                return existing
            }
            
            let newBreaker = AICircuitBreaker()
            breakers[component] = newBreaker
            return newBreaker
        }
    }
    
    /// Get health status of all components
    public func getSystemHealth() -> [String: AICircuitBreaker.Metrics] {
        return queue.sync {
            var health: [String: AICircuitBreaker.Metrics] = [:]
            for (component, breaker) in breakers {
                health[component] = breaker.getMetrics()
            }
            return health
        }
    }
    
    /// Reset all circuit breakers
    public func resetAll() {
        queue.sync(flags: .barrier) {
            for breaker in breakers.values {
                breaker.reset()
            }
        }
    }
}
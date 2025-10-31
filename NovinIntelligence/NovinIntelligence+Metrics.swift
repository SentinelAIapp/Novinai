import Foundation
import ObjectiveC

extension NovinIntelligence {
    // MARK: - Production Metrics Structures
    public struct PerformanceMetrics {
        public var cpuUsage: (average: Double, peak: Double) = (0, 0)
        public var memoryUsage: (steadyState: Int, peak: Int) = (0, 0)
        public var mainThreadBlocks: [TimeInterval] = []
        public var networkLatency: [TimeInterval] = []
        
        public mutating func updateCPU(usage: Double) {
            cpuUsage = (average: (cpuUsage.average + usage) / 2, peak: max(cpuUsage.peak, usage))
        }
        
        public mutating func updateMemory(current: Int) {
            memoryUsage = (steadyState: current, peak: max(memoryUsage.peak, current))
        }
    }
    
    public struct StartupMetrics {
        public var mainThreadTime: TimeInterval = 0
        public var totalTime: TimeInterval = 0
        public var initializationSteps: [String] = []
    }
    
    public struct DiagnosticsReport {
        public let sdkVersion: String
        public let configHash: String
        public let memoryUsage: String
        public let bufferStatus: String
        public let lastErrors: [String]
        public let operationMode: String
        public let uptime: TimeInterval
        
        public var description: String {
            """
            NovinIntelligence Diagnostics:
            - Version: \(sdkVersion)
            - Config: \(configHash)
            - Memory: \(memoryUsage)
            - Buffer: \(bufferStatus)
            - Mode: \(operationMode)
            - Uptime: \(String(format: "%.1f", uptime))s
            - Recent Errors: \(lastErrors.joined(separator: ", "))
            """
        }
    }
    
    public struct LogEntry {
        public let timestamp: Date
        public let level: LogLevel
        public let message: String
        public let metadata: [String: Any]?
    }
    
    public enum LogLevel {
        case debug, info, warning, error
    }
    
    public enum OperationMode: String {
        case normal, safe, offline, degraded
    }
    
    public struct Diagnostics {
        public var mode: OperationMode = .normal
        public var hasCrashed = false
        public var uptime: TimeInterval = 0
        public var memoryUsage: (steadyState: Int, peak: Int) = (0, 0)
        public var lastErrors: [Error] = []
        
        public mutating func recordError(_ error: Error) {
            lastErrors.append(error)
            if lastErrors.count > 10 {
                lastErrors.removeFirst()
            }
        }
    }
    
    // MARK: - Computed Properties
    public var performanceMetrics: PerformanceMetrics {
        get { _performanceMetrics }
        set { _performanceMetrics = newValue }
    }
    
    public var startupMetrics: StartupMetrics {
        get { _startupMetrics }
        set { _startupMetrics = newValue }
    }
    
    public var diagnostics: Diagnostics {
        get { _diagnostics }
        set { _diagnostics = newValue }
    }
    
    public var structuredLogs: [LogEntry] {
        get { _structuredLogs }
        set { _structuredLogs = newValue }
    }
    
    // MARK: - Private Storage (Using Associated Objects)
    private var _performanceMetrics: PerformanceMetrics {
        get {
            if let metrics = objc_getAssociatedObject(self, &AssociatedKeys.performanceMetrics) as? PerformanceMetrics {
                return metrics
            }
            let metrics = PerformanceMetrics()
            objc_setAssociatedObject(self, &AssociatedKeys.performanceMetrics, metrics, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return metrics
        }
        set {
            objc_setAssociatedObject(self, &AssociatedKeys.performanceMetrics, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    
    private var _startupMetrics: StartupMetrics {
        get {
            if let metrics = objc_getAssociatedObject(self, &AssociatedKeys.startupMetrics) as? StartupMetrics {
                return metrics
            }
            let metrics = StartupMetrics()
            objc_setAssociatedObject(self, &AssociatedKeys.startupMetrics, metrics, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return metrics
        }
        set {
            objc_setAssociatedObject(self, &AssociatedKeys.startupMetrics, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    
    private var _diagnostics: Diagnostics {
        get {
            if let diagnostics = objc_getAssociatedObject(self, &AssociatedKeys.diagnostics) as? Diagnostics {
                return diagnostics
            }
            let diagnostics = Diagnostics()
            objc_setAssociatedObject(self, &AssociatedKeys.diagnostics, diagnostics, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return diagnostics
        }
        set {
            objc_setAssociatedObject(self, &AssociatedKeys.diagnostics, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    
    private var _structuredLogs: [LogEntry] {
        get {
            if let logs = objc_getAssociatedObject(self, &AssociatedKeys.structuredLogs) as? [LogEntry] {
                return logs
            }
            let logs = [LogEntry]()
            objc_setAssociatedObject(self, &AssociatedKeys.structuredLogs, logs, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return logs
        }
        set {
            objc_setAssociatedObject(self, &AssociatedKeys.structuredLogs, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    
    private var _killSwitchEnabled: Bool {
        get {
            if let enabled = objc_getAssociatedObject(self, &AssociatedKeys.killSwitchEnabled) as? Bool {
                return enabled
            }
            return false
        }
        set {
            objc_setAssociatedObject(self, &AssociatedKeys.killSwitchEnabled, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    
    private var _privacyControls: PrivacyControls {
        get {
            if let controls = objc_getAssociatedObject(self, &AssociatedKeys.privacyControls) as? PrivacyControls {
                return controls
            }
            let controls = PrivacyControls()
            objc_setAssociatedObject(self, &AssociatedKeys.privacyControls, controls, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return controls
        }
        set {
            objc_setAssociatedObject(self, &AssociatedKeys.privacyControls, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }
    
    // MARK: - Associated Object Keys
    private struct AssociatedKeys {
        static var performanceMetrics = "performanceMetrics"
        static var startupMetrics = "startupMetrics"
        static var diagnostics = "diagnostics"
        static var structuredLogs = "structuredLogs"
        static var killSwitchEnabled = "killSwitchEnabled"
        static var privacyControls = "privacyControls"
    }
    
    // MARK: - Public API Methods
    public func generateDiagnosticsReport() -> DiagnosticsReport {
        DiagnosticsReport(
            sdkVersion: Self.sdkVersion,
            configHash: String(describing: ObjectIdentifier(self)).hashValue.description,
            memoryUsage: "\(diagnostics.memoryUsage.steadyState) bytes",
            bufferStatus: "N/A", // Would need to implement event buffer tracking
            lastErrors: diagnostics.lastErrors.map { $0.localizedDescription },
            operationMode: diagnostics.mode.rawValue,
            uptime: diagnostics.uptime
        )
    }
    
    public func getStructuredLogs() -> [LogEntry] {
        return structuredLogs.suffix(100)
    }
    
    public func enableKillSwitch() {
        _killSwitchEnabled = true
        _diagnostics.mode = .safe
        log(level: .warning, message: "Kill switch enabled", metadata: ["reason": "user_request"])
    }
    
    public func updatePrivacyControls(_ controls: PrivacyControls) {
        _privacyControls = controls
        log(level: .info, message: "Privacy controls updated", metadata: ["controls": controls])
    }
    
    // MARK: - Private Methods
    private func startResourceMonitor() {
        Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.updateResourceMetrics()
        }
    }
    
    private func updateResourceMetrics() {
        _diagnostics.uptime += 5.0
        
        // Mock resource monitoring (in production, use actual system APIs)
        let currentMemory = Int.random(in: 8_000_000...12_000_000) // 8-12 MB
        _diagnostics.memoryUsage = (steadyState: currentMemory, peak: max(_diagnostics.memoryUsage.peak, currentMemory))
        
        _performanceMetrics.updateMemory(current: currentMemory)
        
        // Simulate CPU monitoring
        let cpuUsage = Double.random(in: 0.5...2.5)
        _performanceMetrics.updateCPU(usage: cpuUsage)
    }
    
    private func log(level: LogLevel, message: String, metadata: [String: Any]? = nil) {
        let entry = LogEntry(timestamp: Date(), level: level, message: message, metadata: metadata)
        _structuredLogs.append(entry)
        if _structuredLogs.count > 1000 {
            _structuredLogs.removeFirst(100)
        }
    }
    
}

// MARK: - Supporting Types
public protocol NetworkProvider {
    func send(_ event: UnifiedEvent, completion: @escaping (Result<Void, Error>) -> Void)
}

public protocol EventStorable {
    var currentSize: Int { get }
    var maxSize: Int { get }
    mutating func store(event: UnifiedEvent) -> Bool
}

public struct PrivacyControls {
    public var disableAnalytics: Bool = false
    public var dataResidencyRegion: ResidencyRegion = .global
    
    public init(disableAnalytics: Bool = false, dataResidencyRegion: ResidencyRegion = .global) {
        self.disableAnalytics = disableAnalytics
        self.dataResidencyRegion = dataResidencyRegion
    }
}

public enum ResidencyRegion {
    case global, us, eu, asia
}

// MARK: - Mock Event Buffer for Testing
public struct EventBuffer: EventStorable {
    public var events: [UnifiedEvent] = []
    public let maxSize: Int
    public var currentSize: Int {
        events.reduce(0) { $0 + $1.estimatedSize }
    }
    
    public init(maxSize: Int) {
        self.maxSize = maxSize
    }
    
    public mutating func store(event: UnifiedEvent) -> Bool {
        guard currentSize + event.estimatedSize <= maxSize else { return false }
        events.append(event)
        return true
    }
}

extension UnifiedEvent {
    var estimatedSize: Int {
        // Rough estimate: 1KB per event
        return 1024
    }
}

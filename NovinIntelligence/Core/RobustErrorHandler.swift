import Foundation

/// Robust error handling system that gracefully handles all edge cases
/// Prevents crashes and provides meaningful error recovery
public class RobustErrorHandler {
    
    // MARK: - Error Recovery
    
    /// Safely processes any input without crashing
    public static func safeProcess<T>(_ operation: () throws -> T, fallback: T) -> T {
        do {
            return try operation()
        } catch {
            print("⚠️ Error in safeProcess: \(error)")
            return fallback
        }
    }
    
    /// Safely processes JSON serialization
    public static func safeJSONSerialization(_ object: Any) -> String? {
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: object)
            return String(data: jsonData, encoding: .utf8)
        } catch {
            print("⚠️ JSON serialization error: \(error)")
            return nil
        }
    }
    
    /// Safely processes JSON deserialization
    public static func safeJSONDeserialization(_ jsonString: String) -> [String: Any]? {
        guard let data = jsonString.data(using: .utf8) else {
            print("⚠️ Invalid UTF-8 string")
            return nil
        }
        
        do {
            return try JSONSerialization.jsonObject(with: data) as? [String: Any]
        } catch {
            print("⚠️ JSON deserialization error: \(error)")
            return nil
        }
    }
    
    // MARK: - Value Sanitization
    
    /// Sanitizes any value to prevent crashes
    public static func sanitizeValue(_ value: Any) -> Any {
        switch value {
        case let doubleValue as Double:
            return sanitizeDouble(doubleValue)
        case let floatValue as Float:
            return sanitizeDouble(Double(floatValue))
        case let intValue as Int:
            return sanitizeDouble(Double(intValue))
        case let stringValue as String:
            return sanitizeString(stringValue)
        case let arrayValue as [Any]:
            return sanitizeArray(arrayValue)
        case let dictValue as [String: Any]:
            return sanitizeDictionary(dictValue)
        case let boolValue as Bool:
            return boolValue
        default:
            return String(describing: value)
        }
    }
    
    /// Sanitizes Double values to prevent NaN/Infinity issues
    private static func sanitizeDouble(_ value: Double) -> Double {
        if value.isNaN {
            return 0.0
        } else if value.isInfinite {
            return value > 0 ? 1.0 : -1.0
        } else if value > Double.greatestFiniteMagnitude {
            return Double.greatestFiniteMagnitude
        } else if value < -Double.greatestFiniteMagnitude {
            return -Double.greatestFiniteMagnitude
        } else {
            return value
        }
    }
    
    /// Sanitizes String values to prevent encoding issues
    private static func sanitizeString(_ value: String) -> String {
        // Remove null bytes and control characters
        let sanitized = value.replacingOccurrences(of: "[\u{0000}-\u{001F}]", with: "", options: .regularExpression)
        
        // Limit length to prevent memory issues
        if sanitized.count > 10000 {
            return String(sanitized.prefix(10000))
        }
        
        return sanitized
    }
    
    /// Sanitizes Array values
    private static func sanitizeArray(_ value: [Any]) -> [Any] {
        // Limit array size
        let maxSize = 1000
        let limitedArray = Array(value.prefix(maxSize))
        
        return limitedArray.map { sanitizeValue($0) }
    }
    
    /// Sanitizes Dictionary values
    private static func sanitizeDictionary(_ value: [String: Any]) -> [String: Any] {
        // Limit dictionary size
        let maxSize = 100
        let limitedDict = Dictionary(uniqueKeysWithValues: Array(value.prefix(maxSize)))
        
        var sanitizedDict: [String: Any] = [:]
        for (key, val) in limitedDict {
            let sanitizedKey = sanitizeString(key)
            let sanitizedValue = sanitizeValue(val)
            sanitizedDict[sanitizedKey] = sanitizedValue
        }
        
        return sanitizedDict
    }
    
    // MARK: - Input Size Management
    
    /// Safely handles large inputs by chunking
    public static func processLargeInput<T>(_ input: [T], chunkSize: Int = 100, processor: ([T]) throws -> Void) {
        for i in stride(from: 0, to: input.count, by: chunkSize) {
            let endIndex = min(i + chunkSize, input.count)
            let chunk = Array(input[i..<endIndex])
            
            do {
                try processor(chunk)
            } catch {
                print("⚠️ Error processing chunk \(i/chunkSize + 1): \(error)")
                continue
            }
        }
    }
    
    /// Safely handles large strings by truncating
    public static func safeStringTruncation(_ string: String, maxLength: Int = 1000) -> String {
        if string.count <= maxLength {
            return string
        }
        
        let truncated = String(string.prefix(maxLength))
        return truncated + "...[truncated]"
    }
    
    // MARK: - Memory Management
    
    /// Safely processes data with memory constraints
    public static func processWithMemoryConstraints<T>(_ data: [T], maxMemoryMB: Int = 100, processor: ([T]) throws -> Void) {
        let chunkSize = maxMemoryMB * 1024 * 1024 / MemoryLayout<T>.size
        processLargeInput(data, chunkSize: chunkSize, processor: processor)
    }
    
    /// Monitors memory usage and triggers cleanup if needed
    public static func monitorMemoryUsage() -> Bool {
        let memoryUsage = getCurrentMemoryUsage()
        let maxMemoryMB: Double = 500 // 500MB limit
        
        if memoryUsage > maxMemoryMB {
            print("⚠️ High memory usage: \(memoryUsage)MB")
            return false
        }
        
        return true
    }
    
    private static func getCurrentMemoryUsage() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size)/4
        
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_,
                         task_flavor_t(MACH_TASK_BASIC_INFO),
                         $0,
                         &count)
            }
        }
        
        if kerr == KERN_SUCCESS {
            return Double(info.resident_size) / 1024.0 / 1024.0
        }
        
        return 0.0
    }
    
    // MARK: - Rate Limiting Removal
    
    /// Processes requests without artificial rate limiting
    public static func processWithoutRateLimit<T>(_ requests: [T], processor: (T) throws -> Void) {
        for request in requests {
            do {
                try processor(request)
            } catch {
                print("⚠️ Error processing request: \(error)")
                continue
            }
        }
    }
    
    /// Processes requests with controlled concurrency
    public static func processWithConcurrency<T>(_ requests: [T], maxConcurrency: Int = 10, processor: @escaping (T) async throws -> Void) async {
        await withTaskGroup(of: Void.self) { group in
            var requestIndex = 0
            var activeTasks = 0
            let maxTasks = min(maxConcurrency, requests.count)
            
            while requestIndex < requests.count || activeTasks > 0 {
                // Start new tasks up to the limit
                while activeTasks < maxTasks && requestIndex < requests.count {
                    let request = requests[requestIndex]
                    requestIndex += 1
                    activeTasks += 1
                    
                    group.addTask {
                        do {
                            try await processor(request)
                        } catch {
                            print("⚠️ Error processing request: \(error)")
                        }
                    }
                }
                
                // Wait for a task to complete
                if activeTasks > 0 {
                    await group.next()
                    activeTasks -= 1
                }
            }
        }
    }
    
    // MARK: - Fallback Mechanisms
    
    /// Provides fallback processing when primary method fails
    public static func withFallback<T>(primary: () throws -> T, fallback: () throws -> T) -> T {
        do {
            return try primary()
        } catch {
            print("⚠️ Primary method failed: \(error), trying fallback")
            do {
                return try fallback()
            } catch {
                print("⚠️ Fallback method also failed: \(error)")
                fatalError("Both primary and fallback methods failed")
            }
        }
    }
    
    /// Provides safe default values for critical operations
    public static func safeDefault<T>(_ operation: () throws -> T, defaultValue: T) -> T {
        do {
            return try operation()
        } catch {
            print("⚠️ Operation failed: \(error), using default value")
            return defaultValue
        }
    }
    
    // MARK: - Error Logging
    
    /// Logs errors with context for debugging
    public static func logError(_ error: Error, context: String, additionalInfo: [String: Any] = [:]) {
        print("🚨 Error in \(context): \(error)")
        for (key, value) in additionalInfo {
            print("   \(key): \(value)")
        }
    }
    
    /// Logs warnings with context
    public static func logWarning(_ message: String, context: String, additionalInfo: [String: Any] = [:]) {
        print("⚠️ Warning in \(context): \(message)")
        for (key, value) in additionalInfo {
            print("   \(key): \(value)")
        }
    }
}

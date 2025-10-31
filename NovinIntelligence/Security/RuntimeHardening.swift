//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
//

import Foundation

#if os(iOS)
import UIKit
#endif

/// Runtime hardening controls and environment validation
@available(iOS 15.0, macOS 12.0, *)
public final class RuntimeHardening {
    
    private static var isSecureEnvironmentCached: Bool?
    private static let cacheQueue = DispatchQueue(label: "com.novin.security.cache", attributes: .concurrent)
    
    // MARK: - Environment Validation
    
    public static func validateEnvironment() -> EnvironmentValidationResult {
        var checks: [String: Bool] = [:]
        var warnings: [String] = []
        var criticalIssues: [String] = []
        
        // Check 1: Device not compromised
        let deviceSecure = !BinaryIntegrity.isDeviceCompromised()
        checks["device_secure"] = deviceSecure
        if !deviceSecure {
            criticalIssues.append("Device is jailbroken/rooted")
        }
        
        // Check 2: No debugger
        let noDebugger = !BinaryIntegrity.isDebuggerAttached()
        checks["no_debugger"] = noDebugger
        if !noDebugger {
            warnings.append("Debugger is attached")
        }
        
        // Check 3: Binary integrity
        let integrityValid = BinaryIntegrity.verifyIntegrity()
        checks["binary_integrity"] = integrityValid
        if !integrityValid {
            criticalIssues.append("Binary integrity check failed")
        }
        
        // Check 4: No hooking
        let noHooking = !BinaryIntegrity.detectHooking()
        checks["no_hooking"] = noHooking
        if !noHooking {
            criticalIssues.append("Method hooking detected")
        }
        
        // Check 5: Secure memory
        let secureMemory = validateMemorySecurity()
        checks["secure_memory"] = secureMemory
        if !secureMemory {
            warnings.append("Memory security concerns detected")
        }
        
        // Check 6: Runtime environment
        let runtimeSecure = !isSuspiciousRuntime()
        checks["runtime_secure"] = runtimeSecure
        if !runtimeSecure {
            criticalIssues.append("Suspicious runtime environment")
        }
        
        // Determine overall security level
        let securityLevel: SecurityLevel
        if !criticalIssues.isEmpty {
            securityLevel = .critical
        } else if !warnings.isEmpty {
            securityLevel = .degraded
        } else {
            securityLevel = .secure
        }
        
        return EnvironmentValidationResult(
            isSecure: criticalIssues.isEmpty,
            securityLevel: securityLevel,
            checks: checks,
            warnings: warnings,
            criticalIssues: criticalIssues
        )
    }
    
    // MARK: - Memory Security
    
    private static func validateMemorySecurity() -> Bool {
        // Check for memory manipulation
        var info = task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<task_basic_info>.size / MemoryLayout<natural_t>.size)
        
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(TASK_BASIC_INFO), $0, &count)
            }
        }
        
        // If we can't get task info, assume insecure
        guard result == KERN_SUCCESS else {
            return false
        }
        
        // Check for suspicious memory patterns
        // In a real implementation, check for code injection signatures
        return true
    }
    
    private static func isSuspiciousRuntime() -> Bool {
        // Check for emulator on real device
        #if targetEnvironment(simulator)
        return false // Expected in simulator
        #else
        
        #if os(iOS)
        // Check device model
        var systemInfo = utsname()
        uname(&systemInfo)
        let machineMirror = Mirror(reflecting: systemInfo.machine)
        let identifier = machineMirror.children.reduce("") { identifier, element in
            guard let value = element.value as? Int8, value != 0 else { return identifier }
            return identifier + String(UnicodeScalar(UInt8(value)))
        }
        
        // x86_64 on non-simulator = emulator
        if identifier.contains("x86") || identifier.contains("i386") {
            return true
        }
        #endif
        
        // Check for proxy tools
        if ProcessInfo.processInfo.environment["PROXY_ENABLED"] != nil {
            return true
        }
        
        return false
        #endif
    }
    
    // MARK: - Secure Sandbox
    
    public static func enforceSecureSandbox() -> Bool {
        // Verify we're running in proper sandbox
        #if os(iOS)
        // Check container path
        guard let containerPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.path else {
            return false
        }
        
        // Verify it's in proper location
        if !containerPath.contains("Containers") && !containerPath.contains("Data/Application") {
            return false
        }
        #endif
        
        // Check file permissions
        let testFile = FileManager.default.temporaryDirectory.appendingPathComponent("novin_test.tmp")
        do {
            try "test".write(to: testFile, atomically: true, encoding: .utf8)
            let attributes = try FileManager.default.attributesOfItem(atPath: testFile.path)
            try FileManager.default.removeItem(at: testFile)
            
            // Verify we can't create world-readable files
            if let permissions = attributes[.posixPermissions] as? NSNumber {
                let perms = permissions.uint16Value
                // Check if world-readable (others have read permission)
                if (perms & 0o004) != 0 {
                    return false
                }
            }
        } catch {
            // If we can't create temp files, something is wrong
            return false
        }
        
        return true
    }
    
    // MARK: - Feature Gating
    
    public static func shouldDisableFeature(_ feature: SecureFeature, inEnvironment env: EnvironmentValidationResult) -> Bool {
        switch feature {
        case .networkRequests:
            // Disable network if device is compromised
            return !env.isSecure
            
        case .localLearning:
            // Disable learning if integrity is compromised
            return !env.checks["binary_integrity", default: false]
            
        case .dataExport:
            // Disable all data export if device is compromised
            return !env.isSecure
            
        case .advancedInference:
            // Allow advanced inference even with warnings, but not critical issues
            return env.securityLevel == .critical
        }
    }
    
    // MARK: - Crash Sanitization
    
    public static func sanitizeCrashReport(_ error: Error) -> String {
        var description = error.localizedDescription
        
        // Remove any potential PII
        let piiPatterns = [
            "\\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Z|a-z]{2,}\\b", // Email
            "\\b\\d{3}[-.]?\\d{3}[-.]?\\d{4}\\b", // Phone
            "\\b\\d{1,3}\\.\\d{1,3}\\.\\d{1,3}\\.\\d{1,3}\\b", // IP address
            "\\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\\b" // UUID (user IDs)
        ]
        
        for pattern in piiPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(description.startIndex..., in: description)
                description = regex.stringByReplacingMatches(
                    in: description,
                    range: range,
                    withTemplate: "[REDACTED]"
                )
            }
        }
        
        // Remove file paths
        description = description.replacingOccurrences(of: "/Users/[^/]+/", with: "/Users/[USER]/")
        description = description.replacingOccurrences(of: "/home/[^/]+/", with: "/home/[USER]/")
        
        return description
    }
    
    // MARK: - Timing Attack Prevention
    
    public static func constantTimeCompare(_ a: String, _ b: String) -> Bool {
        guard a.count == b.count else {
            return false
        }
        
        var result: UInt8 = 0
        for (charA, charB) in zip(a.utf8, b.utf8) {
            result |= charA ^ charB
        }
        
        return result == 0
    }
    
    public static func constantTimeCompare(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else {
            return false
        }
        
        var result: UInt8 = 0
        for i in 0..<a.count {
            result |= a[i] ^ b[i]
        }
        
        return result == 0
    }
}

// MARK: - Supporting Types

public struct EnvironmentValidationResult {
    public let isSecure: Bool
    public let securityLevel: SecurityLevel
    public let checks: [String: Bool]
    public let warnings: [String]
    public let criticalIssues: [String]
}

public enum SecurityLevel {
    case secure       // All checks passed
    case degraded     // Some warnings but no critical issues
    case critical     // Critical security issues detected
}

public enum SecureFeature {
    case networkRequests
    case localLearning
    case dataExport
    case advancedInference
}




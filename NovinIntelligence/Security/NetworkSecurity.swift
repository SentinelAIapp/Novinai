//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
//

import Foundation
import CryptoKit

/// Network security controls including request signing and replay protection
@available(iOS 15.0, macOS 12.0, *)
public final class NetworkSecurity {
    
    private static var recentNonces = Set<String>()
    private static let nonceQueue = DispatchQueue(label: "com.novin.nonces", attributes: .concurrent)
    private static let maxNonceAge: TimeInterval = 60.0 // 60 seconds
    private static var nonceTimestamps: [String: Date] = [:]
    
    // MARK: - Request Signing
    
    public static func signRequest(_ requestData: Data, withKey keyData: Data) -> String {
        let key = SymmetricKey(data: keyData)
        let signature = HMAC<SHA256>.authenticationCode(for: requestData, using: key)
        return Data(signature).base64EncodedString()
    }
    
    public static func verifySignature(_ signature: String, for requestData: Data, withKey keyData: Data) -> Bool {
        guard let signatureData = Data(base64Encoded: signature) else {
            return false
        }
        
        let key = SymmetricKey(data: keyData)
        return HMAC<SHA256>.isValidAuthenticationCode(signatureData, authenticating: requestData, using: key)
    }
    
    // MARK: - Replay Protection
    
    public static func generateNonce() -> String {
        let timestamp = Int(Date().timeIntervalSince1970 * 1000) // Milliseconds
        let random = UUID().uuidString
        let nonce = "\(timestamp)_\(random)"
        
        // Store nonce
        nonceQueue.async(flags: .barrier) {
            recentNonces.insert(nonce)
            nonceTimestamps[nonce] = Date()
            
            // Cleanup old nonces
            cleanupOldNonces()
        }
        
        return nonce
    }
    
    public static func validateNonce(_ nonce: String) -> Bool {
        var isValid = false
        
        nonceQueue.sync {
            // Check if nonce exists
            guard !recentNonces.contains(nonce) else {
                return // Already used
            }
            
            // Extract timestamp from nonce
            let parts = nonce.split(separator: "_")
            guard parts.count > 0, let timestamp = Int(parts[0]) else {
                return
            }
            
            let nonceDate = Date(timeIntervalSince1970: TimeInterval(timestamp) / 1000.0)
            let age = Date().timeIntervalSince(nonceDate)
            
            // Check age
            if age <= maxNonceAge && age >= 0 {
                isValid = true
            }
        }
        
        // Mark as used if valid
        if isValid {
            nonceQueue.async(flags: .barrier) {
                recentNonces.insert(nonce)
                nonceTimestamps[nonce] = Date()
            }
        }
        
        return isValid
    }
    
    private static func cleanupOldNonces() {
        let now = Date()
        var noncesToRemove: [String] = []
        
        for (nonce, timestamp) in nonceTimestamps {
            if now.timeIntervalSince(timestamp) > maxNonceAge {
                noncesToRemove.append(nonce)
            }
        }
        
        for nonce in noncesToRemove {
            recentNonces.remove(nonce)
            nonceTimestamps.removeValue(forKey: nonce)
        }
    }
    
    // MARK: - Certificate Pinning
    
    public static func validateCertificate(_ challenge: URLAuthenticationChallenge) -> Bool {
        guard let serverTrust = challenge.protectionSpace.serverTrust else {
            return false
        }
        
        // Get the server certificate
        guard let certificate = SecTrustGetCertificateAtIndex(serverTrust, 0) else {
            return false
        }
        
        // Get certificate data
        let certificateData = SecCertificateCopyData(certificate) as Data
        
        // Calculate SHA256 hash
        let hash = SHA256.hash(data: certificateData)
        let hashString = hash.compactMap { String(format: "%02x", $0) }.joined()
        
        // Compare against pinned certificates
        // In production, replace with actual certificate hashes
        let pinnedHashes = [
            "YOUR_PRODUCTION_CERT_HASH_HERE",
            "YOUR_BACKUP_CERT_HASH_HERE"
        ]
        
        // For development, allow any valid certificate
        #if DEBUG
        return true
        #else
        return pinnedHashes.contains(hashString)
        #endif
    }
    
    // MARK: - TLS Enforcement
    
    public static func createSecureURLSession() -> URLSession {
        let config = URLSessionConfiguration.default
        
        // Enforce TLS 1.3
        config.tlsMinimumSupportedProtocolVersion = .TLSv13
        
        // No caching of sensitive data
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        
        // Timeout configuration
        config.timeoutIntervalForRequest = 30.0
        config.timeoutIntervalForResource = 60.0
        
        // Network service type
        config.networkServiceType = .responsiveData
        
        return URLSession(configuration: config)
    }
    
    // MARK: - Request/Response Validation
    
    public static func createSignedRequest(
        url: URL,
        body: Data?,
        apiKey: String
    ) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Generate nonce
        let nonce = generateNonce()
        request.setValue(nonce, forHTTPHeaderField: "X-Novin-Nonce")
        
        // Add timestamp
        let timestamp = String(Int(Date().timeIntervalSince1970))
        request.setValue(timestamp, forHTTPHeaderField: "X-Novin-Timestamp")
        
        // Create signature
        if let body = body {
            request.httpBody = body
            
            // Sign: HMAC(nonce + timestamp + body)
            let signatureInput = nonce + timestamp + body.base64EncodedString()
            let keyData = Data(apiKey.utf8)
            let signature = signRequest(Data(signatureInput.utf8), withKey: keyData)
            request.setValue(signature, forHTTPHeaderField: "X-Novin-Signature")
        }
        
        return request
    }
    
    public static func validateResponse(_ response: HTTPURLResponse, body: Data, expectedSignature: String?, apiKey: String) -> Bool {
        guard let signature = expectedSignature else {
            return false
        }
        
        let keyData = Data(apiKey.utf8)
        return verifySignature(signature, for: body, withKey: keyData)
    }
    
    // MARK: - Rate Limiting
    
    private static var requestCounts: [String: (count: Int, resetTime: Date)] = [:]
    private static let rateLimitQueue = DispatchQueue(label: "com.novin.ratelimit", attributes: .concurrent)
    
    public static func checkRateLimit(forEndpoint endpoint: String, limit: Int = 100, window: TimeInterval = 60.0) -> Bool {
        var allowed = false
        
        rateLimitQueue.sync {
            let now = Date()
            
            if let existing = requestCounts[endpoint] {
                // Check if window has expired
                if now > existing.resetTime {
                    // Reset window
                    allowed = true
                } else if existing.count < limit {
                    // Within limit
                    allowed = true
                }
            } else {
                // First request
                allowed = true
            }
        }
        
        // Update count if allowed
        if allowed {
            rateLimitQueue.async(flags: .barrier) {
                let now = Date()
                let resetTime = now.addingTimeInterval(window)
                
                if let existing = requestCounts[endpoint], now <= existing.resetTime {
                    requestCounts[endpoint] = (existing.count + 1, existing.resetTime)
                } else {
                    requestCounts[endpoint] = (1, resetTime)
                }
            }
        }
        
        return allowed
    }
}

// MARK: - Errors

public enum NetworkSecurityError: Error, LocalizedError {
    case invalidSignature
    case nonceReuse
    case requestExpired
    case rateLimitExceeded
    case untrustedCertificate
    case tlsVersionTooOld
    
    public var errorDescription: String? {
        switch self {
        case .invalidSignature:
            return "Request signature is invalid"
        case .nonceReuse:
            return "Nonce has already been used"
        case .requestExpired:
            return "Request timestamp is too old"
        case .rateLimitExceeded:
            return "Rate limit exceeded"
        case .untrustedCertificate:
            return "Server certificate is not trusted"
        case .tlsVersionTooOld:
            return "TLS version is too old"
        }
    }
}




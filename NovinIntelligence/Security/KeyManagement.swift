//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
//

import Foundation
import CryptoKit

/// Advanced key management with rotation and device binding
@available(iOS 15.0, macOS 12.0, *)
public final class KeyManagement {
    
    private static let keyRotationInterval: TimeInterval = 90 * 24 * 60 * 60 // 90 days
    private static let keyQueue = DispatchQueue(label: "com.novin.keymanagement", attributes: .concurrent)
    
    // MARK: - Key Rotation
    
    public static func rotateKeys() throws {
        try keyQueue.sync(flags: .barrier) {
            // Get current key metadata
            let metadata = try getKeyMetadata()
            
            // Check if rotation is needed
            let now = Date()
            if let lastRotation = metadata.lastRotation,
               now.timeIntervalSince(lastRotation) < keyRotationInterval {
                // Not time to rotate yet
                return
            }
            
            // Generate new key
            let newKey = SymmetricKey(size: .bits256)
            let newKeyID = UUID().uuidString
            
            // Retrieve data encrypted with old key
            let oldKeyData = try SecureStorage.retrieve(forKey: "adaptive_parameters")
            
            // Re-encrypt with new key if data exists
            if let oldData = oldKeyData {
                // Decrypt with old key
                let oldKey = try getCurrentKey()
                let decrypted = try decrypt(oldData, with: oldKey)
                
                // Encrypt with new key
                let encrypted = try encrypt(decrypted, with: newKey)
                
                // Store with new key
                try SecureStorage.store(encrypted, forKey: "adaptive_parameters")
            }
            
            // Store new key
            try storeKey(newKey, withID: newKeyID)
            
            // Update metadata
            try updateKeyMetadata(KeyMetadata(
                keyID: newKeyID,
                lastRotation: now,
                version: metadata.version + 1
            ))
            
            GuardianLogger.info("Keys rotated successfully. New version: \(metadata.version + 1)", category: .general)
        }
    }
    
    public static func checkKeyRotation() throws {
        let metadata = try getKeyMetadata()
        let now = Date()
        
        if let lastRotation = metadata.lastRotation {
            let age = now.timeIntervalSince(lastRotation)
            if age > keyRotationInterval {
                GuardianLogger.warning("Keys are overdue for rotation (age: \(Int(age / 86400)) days)", category: .general)
                try rotateKeys()
            }
        }
    }
    
    // MARK: - Device Binding
    
    public static func getDeviceBoundKey(for purpose: String) throws -> Data {
        // Get device-specific identifier
        let deviceID = try SecureStorage.getDeviceBoundKey()
        
        // Combine with purpose and timestamp
        let salt = "novin_\(purpose)_v1"
        let combined = deviceID + salt
        
        // Derive key using HKDF
        let inputKeyMaterial = SHA256.hash(data: Data(combined.utf8))
        let symmetricKey = SymmetricKey(data: inputKeyMaterial)
        
        // Expand to full key
        let info = Data(purpose.utf8)
        let derivedKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: symmetricKey,
            salt: Data(),
            info: info,
            outputByteCount: 32
        )
        
        return derivedKey.withUnsafeBytes { Data($0) }
    }
    
    public static func bindDataToDevice(_ data: Data) throws -> Data {
        let deviceKey = try getDeviceBoundKey(for: "data_binding")
        let symmetricKey = SymmetricKey(data: deviceKey)
        
        // Encrypt with device-bound key
        let nonce = AES.GCM.Nonce()
        let sealedBox = try AES.GCM.seal(data, using: symmetricKey, nonce: nonce)
        
        guard let combined = sealedBox.combined else {
            throw KeyManagementError.bindingFailed
        }
        
        return combined
    }
    
    public static func unbindDataFromDevice(_ boundData: Data) throws -> Data {
        let deviceKey = try getDeviceBoundKey(for: "data_binding")
        let symmetricKey = SymmetricKey(data: deviceKey)
        
        // Decrypt with device-bound key
        let sealedBox = try AES.GCM.SealedBox(combined: boundData)
        return try AES.GCM.open(sealedBox, using: symmetricKey)
    }
    
    // MARK: - Scoped API Tokens
    
    public static func generateScopedToken(scope: TokenScope, expiresIn: TimeInterval = 3600) throws -> String {
        let tokenData = ScopedToken(
            scope: scope,
            issuedAt: Date(),
            expiresAt: Date().addingTimeInterval(expiresIn),
            deviceID: try SecureStorage.getDeviceBoundKey()
        )
        
        // Encode token
        let encoder = JSONEncoder()
        let jsonData = try encoder.encode(tokenData)
        
        // Sign token
        let deviceKey = try getDeviceBoundKey(for: "token_signing")
        let signature = NetworkSecurity.signRequest(jsonData, withKey: deviceKey)
        
        // Combine token + signature
        let combined = jsonData.base64EncodedString() + "." + signature
        
        return combined
    }
    
    public static func validateScopedToken(_ token: String) throws -> ScopedToken {
        // Split token and signature
        let parts = token.split(separator: ".")
        guard parts.count == 2 else {
            throw KeyManagementError.invalidToken
        }
        
        let tokenString = String(parts[0])
        let signature = String(parts[1])
        
        // Decode token
        guard let jsonData = Data(base64Encoded: tokenString) else {
            throw KeyManagementError.invalidToken
        }
        
        // Verify signature
        let deviceKey = try getDeviceBoundKey(for: "token_signing")
        guard NetworkSecurity.verifySignature(signature, for: jsonData, withKey: deviceKey) else {
            throw KeyManagementError.invalidSignature
        }
        
        // Decode token data
        let decoder = JSONDecoder()
        let tokenData = try decoder.decode(ScopedToken.self, from: jsonData)
        
        // Check expiration
        guard tokenData.expiresAt > Date() else {
            throw KeyManagementError.tokenExpired
        }
        
        // Verify device binding
        let currentDeviceID = try SecureStorage.getDeviceBoundKey()
        guard tokenData.deviceID == currentDeviceID else {
            throw KeyManagementError.deviceMismatch
        }
        
        return tokenData
    }
    
    // MARK: - Key Revocation
    
    private static var revokedKeys = Set<String>()
    private static let revocationQueue = DispatchQueue(label: "com.novin.revocation", attributes: .concurrent)
    
    public static func revokeKey(_ keyID: String) {
        revocationQueue.async(flags: .barrier) {
            revokedKeys.insert(keyID)
            
            // Persist revocation list
            let revocationData = try? JSONEncoder().encode(Array(revokedKeys))
            if let data = revocationData {
                try? SecureStorage.store(data, forKey: "revoked_keys")
            }
        }
    }
    
    public static func isKeyRevoked(_ keyID: String) -> Bool {
        var revoked = false
        revocationQueue.sync {
            revoked = revokedKeys.contains(keyID)
        }
        return revoked
    }
    
    public static func loadRevokedKeys() throws {
        if let data = try SecureStorage.retrieve(forKey: "revoked_keys") {
            let keys = try JSONDecoder().decode([String].self, from: data)
            revocationQueue.async(flags: .barrier) {
                revokedKeys = Set(keys)
            }
        }
    }
    
    // MARK: - Private Helpers
    
    private static func getCurrentKey() throws -> SymmetricKey {
        let metadata = try getKeyMetadata()
        return try retrieveKey(withID: metadata.keyID)
    }
    
    private static func storeKey(_ key: SymmetricKey, withID keyID: String) throws {
        let keyData = key.withUnsafeBytes { Data($0) }
        try SecureStorage.store(keyData, forKey: "encryption_key_\(keyID)")
    }
    
    private static func retrieveKey(withID keyID: String) throws -> SymmetricKey {
        guard let keyData = try SecureStorage.retrieve(forKey: "encryption_key_\(keyID)") else {
            throw KeyManagementError.keyNotFound
        }
        return SymmetricKey(data: keyData)
    }
    
    private static func getKeyMetadata() throws -> KeyMetadata {
        if let data = try SecureStorage.retrieve(forKey: "key_metadata") {
            return try JSONDecoder().decode(KeyMetadata.self, from: data)
        }
        
        // Initialize default metadata
        let metadata = KeyMetadata(
            keyID: UUID().uuidString,
            lastRotation: Date(),
            version: 1
        )
        try updateKeyMetadata(metadata)
        return metadata
    }
    
    private static func updateKeyMetadata(_ metadata: KeyMetadata) throws {
        let data = try JSONEncoder().encode(metadata)
        try SecureStorage.store(data, forKey: "key_metadata")
    }
    
    private static func encrypt(_ data: Data, with key: SymmetricKey) throws -> Data {
        let sealedBox = try AES.GCM.seal(data, using: key)
        guard let combined = sealedBox.combined else {
            throw KeyManagementError.encryptionFailed
        }
        return combined
    }
    
    private static func decrypt(_ data: Data, with key: SymmetricKey) throws -> Data {
        let sealedBox = try AES.GCM.SealedBox(combined: data)
        return try AES.GCM.open(sealedBox, using: key)
    }
}

// MARK: - Supporting Types

struct KeyMetadata: Codable {
    let keyID: String
    let lastRotation: Date?
    let version: Int
}

public struct ScopedToken: Codable {
    public let scope: TokenScope
    public let issuedAt: Date
    public let expiresAt: Date
    public let deviceID: String
}

public enum TokenScope: String, Codable {
    case inference = "inference"
    case learning = "learning"
    case telemetry = "telemetry"
    case fullAccess = "full_access"
}

public enum KeyManagementError: Error, LocalizedError {
    case keyNotFound
    case bindingFailed
    case invalidToken
    case invalidSignature
    case tokenExpired
    case deviceMismatch
    case encryptionFailed
    case rotationFailed
    
    public var errorDescription: String? {
        switch self {
        case .keyNotFound: return "Encryption key not found"
        case .bindingFailed: return "Device binding failed"
        case .invalidToken: return "Invalid token format"
        case .invalidSignature: return "Token signature is invalid"
        case .tokenExpired: return "Token has expired"
        case .deviceMismatch: return "Token is bound to a different device"
        case .encryptionFailed: return "Encryption operation failed"
        case .rotationFailed: return "Key rotation failed"
        }
    }
}




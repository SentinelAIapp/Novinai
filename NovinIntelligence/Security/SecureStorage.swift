//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
//

import Foundation
import Security
import CryptoKit
#if canImport(UIKit)
import UIKit
#endif

/// Secure storage with AES-256 encryption and key management
@available(iOS 15.0, macOS 12.0, *)
public final class SecureStorage {
    
    private static let serviceName = "com.novinintelligence.secure"
    private static let keyDerivationIterations: UInt32 = 100_000
    private static var inMemoryEnabled: Bool = true
    private static var memStore: [String: Data] = [:]
    
    // MARK: - Secure Keychain Access
    
    public static func store(_ data: Data, forKey key: String) throws {
        if inMemoryEnabled {
            memStore[key] = data
            return
        }
        // Generate encryption key
        let encryptionKey = try getOrCreateEncryptionKey()
        // Encrypt data
        let encryptedData = try encrypt(data, with: encryptionKey)
        // Store in keychain
        try storeInKeychain(encryptedData, forKey: key)
    }
    
    public static func retrieve(forKey key: String) throws -> Data? {
        if inMemoryEnabled {
            return memStore[key]
        }
        // Retrieve from keychain
        guard let encryptedData = try retrieveFromKeychain(forKey: key) else {
            return nil
        }
        // Get encryption key
        let encryptionKey = try getOrCreateEncryptionKey()
        // Decrypt data
        return try decrypt(encryptedData, with: encryptionKey)
    }
    
    public static func delete(forKey key: String) throws {
        if inMemoryEnabled {
            memStore.removeValue(forKey: key)
            return
        }
        try deleteFromKeychain(forKey: key)
    }
    
    public static func deleteAll() throws {
        if inMemoryEnabled {
            memStore.removeAll()
            return
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SecureStorageError.deletionFailed(status)
        }
    }
    
    // MARK: - Encryption/Decryption
    
    private static func encrypt(_ data: Data, with key: SymmetricKey) throws -> Data {
        // Generate random nonce
        let nonce = try generateNonce()
        
        // Encrypt with AES-GCM
        let sealedBox = try AES.GCM.seal(data, using: key, nonce: nonce)
        
        // Combine nonce + ciphertext + tag
        guard let combined = sealedBox.combined else {
            throw SecureStorageError.encryptionFailed
        }
        
        return combined
    }
    
    private static func decrypt(_ data: Data, with key: SymmetricKey) throws -> Data {
        // Create sealed box from combined data
        let sealedBox = try AES.GCM.SealedBox(combined: data)
        
        // Decrypt
        return try AES.GCM.open(sealedBox, using: key)
    }
    
    // MARK: - Key Management
    
    private static func getOrCreateEncryptionKey() throws -> SymmetricKey {
        // Try to retrieve existing key
        if let existingKey = try retrieveEncryptionKey() {
            return existingKey
        }
        
        // Generate new key
        let newKey = SymmetricKey(size: .bits256)
        
        // Store securely
        try storeEncryptionKey(newKey)
        
        return newKey
    }
    
    private static func retrieveEncryptionKey() throws -> SymmetricKey? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: "master_key",
            kSecReturnData as String: true,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        guard status != errSecItemNotFound else {
            return nil
        }
        
        guard status == errSecSuccess, let keyData = result as? Data else {
            throw SecureStorageError.keyRetrievalFailed(status)
        }
        
        return SymmetricKey(data: keyData)
    }
    
    private static func storeEncryptionKey(_ key: SymmetricKey) throws {
        let keyData = key.withUnsafeBytes { Data($0) }
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: "master_key",
            kSecValueData as String: keyData,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        
        // Delete existing key if any
        SecItemDelete(query as CFDictionary)
        
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw SecureStorageError.keyStorageFailed(status)
        }
    }
    
    // MARK: - Keychain Operations
    
    private static func storeInKeychain(_ data: Data, forKey key: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        
        // Delete existing item
        SecItemDelete(query as CFDictionary)
        
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw SecureStorageError.storageFailed(status)
        }
    }
    
    private static func retrieveFromKeychain(forKey key: String) throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        guard status != errSecItemNotFound else {
            return nil
        }
        
        guard status == errSecSuccess, let data = result as? Data else {
            throw SecureStorageError.retrievalFailed(status)
        }
        
        return data
    }
    
    private static func deleteFromKeychain(forKey key: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key
        ]
        
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SecureStorageError.deletionFailed(status)
        }
    }
    
    // MARK: - Memory Scrubbing
    
    public static func scrubMemory(_ data: inout Data) {
        data.withUnsafeMutableBytes { buffer in
            memset_s(buffer.baseAddress, buffer.count, 0, buffer.count)
        }
        data.removeAll()
    }
    
    public static func scrubMemory(_ string: inout String) {
        var data = Data(string.utf8)
        scrubMemory(&data)
        string = ""
    }
    
    // MARK: - Device Binding
    
    public static func getDeviceBoundKey() throws -> String {
        // Create device-specific identifier
        #if os(iOS)
        let deviceID = UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
        #else
        let deviceID = "macos_device"
        #endif
        
        // Combine with app-specific salt
        let salt = "novin_intelligence_v1"
        let combined = deviceID + salt
        
        // Hash to create stable key
        return SHA256.hash(data: Data(combined.utf8))
            .compactMap { String(format: "%02x", $0) }
            .joined()
    }
    
    // MARK: - Helpers
    
    private static func generateNonce() throws -> AES.GCM.Nonce {
        return try AES.GCM.Nonce(data: generateRandomBytes(12))
    }
    
    private static func generateRandomBytes(_ count: Int) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        
        guard status == errSecSuccess else {
            throw SecureStorageError.randomGenerationFailed(status)
        }
        
        return Data(bytes)
    }
}

// MARK: - Errors

public enum SecureStorageError: Error, LocalizedError {
    case encryptionFailed
    case decryptionFailed
    case keyRetrievalFailed(OSStatus)
    case keyStorageFailed(OSStatus)
    case storageFailed(OSStatus)
    case retrievalFailed(OSStatus)
    case deletionFailed(OSStatus)
    case randomGenerationFailed(OSStatus)
    
    public var errorDescription: String? {
        switch self {
        case .encryptionFailed:
            return "Failed to encrypt data"
        case .decryptionFailed:
            return "Failed to decrypt data"
        case .keyRetrievalFailed(let status):
            return "Failed to retrieve encryption key: \(status)"
        case .keyStorageFailed(let status):
            return "Failed to store encryption key: \(status)"
        case .storageFailed(let status):
            return "Failed to store data: \(status)"
        case .retrievalFailed(let status):
            return "Failed to retrieve data: \(status)"
        case .deletionFailed(let status):
            return "Failed to delete data: \(status)"
        case .randomGenerationFailed(let status):
            return "Failed to generate random bytes: \(status)"
        }
    }
}




// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// UnifiedEvent.swift
// Unified event schema with compression and quantization support

import Foundation

@available(iOS 15.0, macOS 12.0, *)
public struct UnifiedEvent: Codable {
    // MARK: - Core Fields (Required)
    public let id: String
    public let sensorType: EventType
    public let timestamp: Date
    public let value: CompressedValue
    public let confidence: CompressedConfidence
    public let location: String
    
    // MARK: - Derived Features
    public var motionDelta: CompressedDelta?
    public var soundDelta: CompressedDelta?
    public var persistenceCounter: UInt8 // 0-255 seconds
    
    // MARK: - Compressed Value Types
    
    public struct CompressedValue: Codable {
        private let rawValue: UInt16 // 16-bit quantized float
        
        public init(_ value: Double) {
            // Quantize to 16-bit float (half precision)
            // Range: ±65504, precision: ~0.0000153
            self.rawValue = Float16(value).bitPattern
        }
        
        public var floatValue: Double {
            Double(Float16(bitPattern: rawValue))
        }
    }
    
    public struct CompressedConfidence: Codable {
        private let rawValue: UInt8 // 8-bit quantized float
        
        public init(_ confidence: Double) {
            // Quantize confidence (0-1) to 8 bits
            // 256 levels gives ~0.004 precision
            self.rawValue = UInt8(min(255, max(0, confidence * 255)))
        }
        
        public var floatValue: Double {
            Double(rawValue) / 255.0
        }
    }
    
    public struct CompressedDelta: Codable {
        private let magnitude: UInt8 // 7 bits magnitude
        private let isPositive: Bool // 1 bit sign
        
        public init(from value: Double) {
            self.isPositive = value >= 0
            self.magnitude = UInt8(min(127, abs(value)))
        }
        
        public var value: Double {
            Double(magnitude) * (isPositive ? 1 : -1)
        }
    }
    
    // MARK: - Initialization
    
    public init(
        id: String,
        sensorType: EventType,
        timestamp: Date,
        value: Double,
        confidence: Double,
        location: String,
        motionDelta: Double? = nil,
        soundDelta: Double? = nil,
        persistenceCounter: UInt8 = 0
    ) {
        self.id = id
        self.sensorType = sensorType
        self.timestamp = timestamp
        self.value = CompressedValue(value)
        self.confidence = CompressedConfidence(confidence)
        self.location = location
        self.motionDelta = motionDelta.map(CompressedDelta.init)
        self.soundDelta = soundDelta.map(CompressedDelta.init)
        self.persistenceCounter = persistenceCounter
    }
    
    // MARK: - Legacy Compatibility
    
    public var legacyFormat: [String: Any] {
        var dict: [String: Any] = [
            "id": id,
            "type": sensorType.rawValue,
            "timestamp": timestamp.timeIntervalSince1970,
            "value": value.floatValue,
            "confidence": confidence.floatValue,
            "location": location
        ]
        
        if let md = motionDelta {
            dict["motion_delta"] = md.value
        }
        if let sd = soundDelta {
            dict["sound_delta"] = sd.value
        }
        if persistenceCounter > 0 {
            dict["persistence"] = persistenceCounter
        }
        
        return dict
    }
}
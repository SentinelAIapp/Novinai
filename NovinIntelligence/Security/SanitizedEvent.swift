//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
// SanitizedEvent.swift
// A clean, safe, and validated representation of an event.
// The rest of the SDK should ONLY interact with this struct, not raw dictionaries.

import Foundation
import Dispatch

@available(iOS 15.0, macOS 12.0, *)
public struct SanitizedEvent {
    public let id: String
    public let type: String
    public let timestamp: Date
    public let confidence: Double
    public let source: String
    public let location: String?
    public let metadata: [String: Any]
    
    /// A unique signature for this event type and source for pattern analysis
    public var signature: String {
        "\(source):\(type)"
    }
}

public struct EventSummary {
    public let type: String
    public let confidence: Double
    public let location: String
    public let duration: Double
    public let presence: String?
    public let chainName: String?
    public let progression: Double
    public let metadata: [String: Any]
}

/// Represents the fully validated and sanitized input request
@available(iOS 15.0, macOS 12.0, *)
public struct SanitizedRequest {
    public let requestId: String
    public let events: [SanitizedEvent]
    public let homeMode: String
    public let rawMetadata: [String: Any]
}

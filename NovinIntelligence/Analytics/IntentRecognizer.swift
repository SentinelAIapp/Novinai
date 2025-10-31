//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//

import Foundation

/// Advanced behavioral intent recognition system
/// Distinguishes between similar actions with different intents
/// Example: "checking if door locked" vs "trying to break in"
@available(iOS 15.0, macOS 12.0, *)
public struct IntentRecognizer {
    
    /// Recognizes the intent behind a sequence of events
    /// - Parameters:
    ///   - events: Array of security events
    ///   - metadata: Additional context metadata
    /// - Returns: The recognized intent with confidence score
    public static func recognizeIntent(events: [SecurityEvent], metadata: [String: Any]?) -> IntentRecognition {
        // Extract key behavioral indicators
        let indicators = extractBehavioralIndicators(from: events, metadata: metadata)
        
        // Check for criminal intent first (highest priority)
        if let criminalIntent = recognizeCriminalIntent(indicators: indicators, metadata: metadata) {
            if criminalIntent.confidence > 0.60 {
                return criminalIntent
            }
        }
        
        // Check for delivery intent
        if let deliveryIntent = recognizeDeliveryIntent(indicators: indicators, metadata: metadata) {
            // Only return if high confidence
            if deliveryIntent.confidence > 0.80 {
                return deliveryIntent
            }
        }
        
        // Check for security check intent (higher priority than social/maintenance)
        if let securityIntent = recognizeSecurityCheckIntent(indicators: indicators, metadata: metadata) {
            return securityIntent
        }
        
        // Check for maintenance intent
        if let maintenanceIntent = recognizeMaintenanceIntent(indicators: indicators, metadata: metadata) {
            // Only return if tools are present
            if indicators.hasTools {
                return maintenanceIntent
            }
        }
        
        // Check for social intent
        if let socialIntent = recognizeSocialIntent(indicators: indicators, metadata: metadata) {
            return socialIntent
        }
        
        // Get all intents and return the highest confidence one
        var allIntents: [IntentRecognition] = []
        
        if let criminalIntent = recognizeCriminalIntent(indicators: indicators, metadata: metadata) {
            allIntents.append(criminalIntent)
        }
        
        if let deliveryIntent = recognizeDeliveryIntent(indicators: indicators, metadata: metadata) {
            allIntents.append(deliveryIntent)
        }
        
        if let maintenanceIntent = recognizeMaintenanceIntent(indicators: indicators, metadata: metadata) {
            allIntents.append(maintenanceIntent)
        }
        
        if let socialIntent = recognizeSocialIntent(indicators: indicators, metadata: metadata) {
            allIntents.append(socialIntent)
        }
        
        if let securityIntent = recognizeSecurityCheckIntent(indicators: indicators, metadata: metadata) {
            allIntents.append(securityIntent)
        }
        
        if let bestIntent = allIntents.max(by: { $0.confidence < $1.confidence }) {
            return bestIntent
        }
        
        // Default to unknown intent with low confidence
        return IntentRecognition(
            intent: .unknown,
            confidence: 0.30,
            reasoning: "Insufficient behavioral indicators to determine intent"
        )
    }
    
    // MARK: - Intent Recognition Methods
    
    private static func recognizeDeliveryIntent(indicators: BehavioralIndicators, metadata: [String: Any]?) -> IntentRecognition? {
        // 🔧 FIX: REQUIRE specific delivery signals (package, vehicle, OR uniform)
        // Don't assume delivery just from doorbell + daytime
        let hasPackage = indicators.isCarryingObject
        let quickApproach = indicators.duration < 60
        let frontDoorFocus = indicators.focusZones.contains("front_door") || indicators.focusZones.contains("porch")
        let daytime = indicators.timeOfDay >= 8 && indicators.timeOfDay <= 20
        let vehicleNearby = indicators.hasVehicle
        let uniform = indicators.hasUniform
        
        // 🔧 FIX: MUST have at least ONE strong delivery indicator
        let hasStrongIndicator = hasPackage || vehicleNearby || uniform
        
        if !hasStrongIndicator {
            // Without package, vehicle, or uniform, don't classify as delivery
            return nil
        }
        
        // Weighted scoring (stricter requirements)
        var score = 0.0
        if hasPackage { score += 0.5 }  // Increased from 0.4
        if quickApproach { score += 0.15 }  // Decreased from 0.2
        if frontDoorFocus { score += 0.15 }  // Decreased from 0.2
        if daytime { score += 0.05 }  // Decreased from 0.1
        if vehicleNearby { score += 0.3 }  // Increased from 0.2
        if uniform { score += 0.4 }  // Increased from 0.3
        
        // Confidence calculation
        let confidence = min(0.95, score)
        
        // 🔧 FIX: Raise threshold from 0.60 to 0.70 (more conservative)
        if confidence > 0.70 {
            var reasoning = "Intent appears to be package delivery: "
            if hasPackage { reasoning += "carrying package, " }
            if quickApproach { reasoning += "brief visit, " }
            if frontDoorFocus { reasoning += "focused on front door, " }
            if vehicleNearby { reasoning += "delivery vehicle nearby, " }
            if uniform { reasoning += "wearing uniform, " }
            
            reasoning = String(reasoning.dropLast(2)) // Remove trailing comma and space
            
            return IntentRecognition(
                intent: .delivery,
                confidence: confidence,
                reasoning: reasoning
            )
        }
        
        return nil
    }
    
    private static func recognizeMaintenanceIntent(indicators: BehavioralIndicators, metadata: [String: Any]?) -> IntentRecognition? {
        // Maintenance intent indicators
        let hasTools = indicators.isCarryingObject || indicators.hasTools
        let longDuration = indicators.duration > 300
        let multiZoneActivity = indicators.focusZones.count > 2
        let daytime = indicators.timeOfDay >= 8 && indicators.timeOfDay <= 18
        let weekday = indicators.dayOfWeek >= 1 && indicators.dayOfWeek <= 5
        let uniform = indicators.hasUniform
        let regularPattern = indicators.isRegularOccurrence
        
        // Weighted scoring
        var score = 0.0
        if hasTools { score += 0.3 }
        if longDuration { score += 0.3 }
        if multiZoneActivity { score += 0.2 }
        if daytime { score += 0.1 }
        if weekday { score += 0.1 }
        if uniform { score += 0.2 }
        if regularPattern { score += 0.3 }
        
        // Confidence calculation
        let confidence = min(0.95, score)
        
        // Lower threshold for maintenance recognition
        if confidence > 0.40 {
            var reasoning = "Intent appears to be maintenance/service: "
            if hasTools { reasoning += "carrying tools, " }
            if longDuration { reasoning += "extended duration, " }
            if multiZoneActivity { reasoning += "activity in multiple zones, " }
            if uniform { reasoning += "service uniform, " }
            if regularPattern { reasoning += "follows regular pattern, " }
            
            reasoning = String(reasoning.dropLast(2)) // Remove trailing comma and space
            
            return IntentRecognition(
                intent: .maintenance,
                confidence: confidence,
                reasoning: reasoning
            )
        }
        
        return nil
    }
    
    private static func recognizeSocialIntent(indicators: BehavioralIndicators, metadata: [String: Any]?) -> IntentRecognition? {
        // Social visit intent indicators
        let knownPerson = indicators.isKnownPerson
        let frontDoorApproach = indicators.focusZones.contains("front_door")
        let usedDoorbell = indicators.usedDoorbell
        let daytime = indicators.timeOfDay >= 9 && indicators.timeOfDay <= 22
        let weekend = indicators.dayOfWeek == 0 || indicators.dayOfWeek == 6
        let groupActivity = indicators.personCount > 1
        let noTools = !indicators.hasTools
        let noUniform = !indicators.hasUniform
        
        // Weighted scoring
        var score = 0.0
        if knownPerson { score += 0.4 }
        if frontDoorApproach { score += 0.1 }
        if usedDoorbell { score += 0.3 }
        if daytime { score += 0.1 }
        if weekend { score += 0.1 }
        if groupActivity { score += 0.2 }
        if noTools { score += 0.1 }  // Less likely to be social if carrying tools
        if noUniform { score += 0.1 } // Less likely to be social if in uniform
        
        // Confidence calculation
        let confidence = min(0.95, score)
        
        // Check if delivery is more likely
        let hasVehicle = indicators.hasVehicle
        let hasPackage = indicators.isCarryingObject
        let isDeliveryLikely = hasVehicle && hasPackage
        
        if confidence > 0.50 && !isDeliveryLikely {
            var reasoning = "Intent appears to be social visit: "
            if knownPerson { reasoning += "known person, " }
            if frontDoorApproach { reasoning += "approached front door, " }
            if usedDoorbell { reasoning += "used doorbell, " }
            if groupActivity { reasoning += "multiple people, " }
            
            reasoning = String(reasoning.dropLast(2)) // Remove trailing comma and space
            
            return IntentRecognition(
                intent: .socialVisit,
                confidence: confidence,
                reasoning: reasoning
            )
        }
        
        return nil
    }
    
    private static func recognizeSecurityCheckIntent(indicators: BehavioralIndicators, metadata: [String: Any]?) -> IntentRecognition? {
        // Security check intent indicators
        let knownPerson = indicators.isKnownPerson
        let checkingDoors = indicators.checkingEntryPoints
        let quickDuration = indicators.duration < 180
        let noEntry = !indicators.enteredProperty
        let homeMode = metadata?["home_mode"] as? String == "away" || metadata?["home_mode"] as? String == "vacation"
        let multipleZones = indicators.focusZones.count >= 2  // Checking multiple zones is common for security check
        
        // Weighted scoring
        var score = 0.0
        if knownPerson { score += 0.3 }
        if checkingDoors { score += 0.4 }  // This is the most important indicator
        if quickDuration { score += 0.1 }
        if noEntry { score += 0.2 }
        if homeMode { score += 0.2 }
        if multipleZones { score += 0.2 }
        
        // Confidence calculation
        let confidence = min(0.95, score)
        
        // Lower threshold and prioritize over social visit for known person checking doors
        if (confidence > 0.40 && checkingDoors) || (knownPerson && checkingDoors && confidence > 0.30) {
            var reasoning = "Intent appears to be security check: "
            if knownPerson { reasoning += "known person, " }
            if checkingDoors { reasoning += "checking entry points, " }
            if quickDuration { reasoning += "brief duration, " }
            if noEntry { reasoning += "didn't enter property, " }
            if homeMode { reasoning += "while home is in away mode, " }
            if multipleZones { reasoning += "checking multiple zones, " }
            
            reasoning = String(reasoning.dropLast(2)) // Remove trailing comma and space
            
            return IntentRecognition(
                intent: .securityCheck,
                confidence: confidence,
                reasoning: reasoning
            )
        }
        
        return nil
    }
    
    private static func recognizeCriminalIntent(indicators: BehavioralIndicators, metadata: [String: Any]?) -> IntentRecognition? {
        // Criminal intent indicators
        let unknownPerson = !indicators.isKnownPerson
        let avoidingCamera = indicators.avoidingDetection
        let testingSensors = indicators.testingSensors
        let nighttime = indicators.timeOfDay < 6 || indicators.timeOfDay > 22
        let homeAway = metadata?["home_mode"] as? String == "away" || metadata?["home_mode"] as? String == "vacation"
        let multipleZones = indicators.focusZones.count >= 3
        let hasTools = indicators.hasTools
        let forcedEntry = indicators.forcedEntry
        let wearingMask = indicators.wearingMask
        let stealthyMovement = indicators.stealthyMovement
        let checkingEntryPoints = indicators.checkingEntryPoints
        let peering = indicators.focusZones.contains { $0.contains("window") }
        
        // Strong criminal indicators that should heavily boost score
        let strongIndicators = forcedEntry || testingSensors || avoidingCamera || wearingMask
        
        // Weighted scoring
        var score = 0.0
        if unknownPerson { score += 0.2 }
        if avoidingCamera { score += 0.3 }
        if testingSensors { score += 0.3 }
        if nighttime { score += 0.1 }
        if homeAway { score += 0.1 }
        if multipleZones { score += 0.2 }
        if hasTools { score += 0.2 }
        if forcedEntry { score += 0.5 }
        if wearingMask { score += 0.2 }
        if stealthyMovement { score += 0.2 }
        if checkingEntryPoints && unknownPerson { score += 0.3 }  // Unknown person checking entry points is suspicious
        if peering && nighttime { score += 0.3 }  // Peering in windows at night is suspicious
        
        // Boost for multiple suspicious behaviors
        let suspiciousCount = [avoidingCamera, testingSensors, wearingMask, stealthyMovement, 
                              (checkingEntryPoints && unknownPerson), (peering && nighttime)].filter { $0 }.count
        if suspiciousCount >= 2 {
            score += 0.2  // Multiple suspicious behaviors
        }
        
        // Confidence calculation
        let confidence = min(0.98, score)
        
        // Lower threshold for criminal intent when strong indicators are present
        let threshold = strongIndicators ? 0.30 : 0.40
        
        if confidence > threshold {
            var reasoning = "Intent appears to be criminal: "
            if unknownPerson { reasoning += "unknown person, " }
            if avoidingCamera { reasoning += "avoiding cameras, " }
            if testingSensors { reasoning += "testing sensors, " }
            if nighttime { reasoning += "at night, " }
            if homeAway { reasoning += "while home is empty, " }
            if multipleZones { reasoning += "moving through multiple zones, " }
            if hasTools { reasoning += "carrying tools, " }
            if forcedEntry { reasoning += "forced entry, " }
            if wearingMask { reasoning += "wearing mask/disguise, " }
            if stealthyMovement { reasoning += "moving stealthily, " }
            if checkingEntryPoints && unknownPerson { reasoning += "unknown person checking entry points, " }
            if peering && nighttime { reasoning += "peering in windows at night, " }
            
            reasoning = String(reasoning.dropLast(2)) // Remove trailing comma and space
            
            return IntentRecognition(
                intent: .criminal,
                confidence: confidence,
                reasoning: reasoning
            )
        }
        
        return nil
    }
    
    // MARK: - Helper Methods
    
    private static func extractBehavioralIndicators(from events: [SecurityEvent], metadata: [String: Any]?) -> BehavioralIndicators {
        // Initialize indicators
        var indicators = BehavioralIndicators()
        
        // Extract time information
        if let timestamp = events.first?.timestamp {
            let calendar = Calendar.current
            let components = calendar.dateComponents([.hour, .weekday], from: timestamp)
            indicators.timeOfDay = components.hour ?? 12
            indicators.dayOfWeek = components.weekday ?? 1
        }
        
        // Extract duration
        if let firstEvent = events.first?.timestamp, let lastEvent = events.last?.timestamp {
            indicators.duration = lastEvent.timeIntervalSince(firstEvent)
        }
        
        // Extract zones
        var zones = Set<String>()
        for event in events {
            if let location = event.metadata["location"] as? String {
                zones.insert(location)
                indicators.focusZones.insert(location)
            }
        }
        
        // Check for carrying objects
        for event in events {
            if (event.metadata["carrying_package"] as? Bool) == true ||
               (event.metadata["carrying_object"] as? Bool) == true {
                indicators.isCarryingObject = true
            }
        }
        
        // Check for known person
        for event in events {
            if event.type == "person" && 
               ((event.metadata["face"] as? String) == "known" ||
                (event.metadata["isKnown"] as? Bool) == true) {
                indicators.isKnownPerson = true
                break
            }
        }
        
        // Check for doorbell usage
        for event in events {
            if event.type == "doorbell" || event.type == "doorbellChime" {
                indicators.usedDoorbell = true
                break
            }
        }
        
        // Check for uniform
        for event in events {
            if (event.metadata["uniform"] as? Bool) == true {
                indicators.hasUniform = true
                break
            }
        }
        
        // Check for vehicle
        for event in events {
            if event.type == "vehicle" {
                indicators.hasVehicle = true
                break
            }
        }
        
        // Check for tools
        for event in events {
            if (event.metadata["tool"] as? String) != nil ||
               (event.metadata["tools"] as? Bool) == true {
                indicators.hasTools = true
                break
            }
        }
        
        // Check for entry point checking
        for event in events {
            if (event.metadata["checking_locks"] as? Bool) == true ||
               (event.metadata["testing_handle"] as? Bool) == true ||
               (event.metadata["handle_jiggle"] as? Bool) == true {
                indicators.checkingEntryPoints = true
                break
            }
        }
        
        // Check for property entry
        for event in events {
            let location = event.metadata["location"] as? String ?? ""
            if location.contains("inside") || 
               location.contains("living") || 
               location.contains("kitchen") || 
               location.contains("bedroom") || 
               location.contains("hallway") {
                indicators.enteredProperty = true
                break
            }
        }
        
        // Check for avoiding detection
        for event in events {
            if (event.metadata["avoiding_cameras"] as? Bool) == true ||
               (event.metadata["hiding"] as? Bool) == true {
                indicators.avoidingDetection = true
                break
            }
        }
        
        // Check for testing sensors
        for event in events {
            if (event.metadata["testing_sensors"] as? Bool) == true {
                indicators.testingSensors = true
                break
            }
        }
        
        // Check for forced entry
        for event in events {
            if (event.metadata["forced"] as? Bool) == true ||
               event.type == "glassbreak" ||
               event.type == "glassBreak" {
                indicators.forcedEntry = true
                break
            }
        }
        
        // Check for mask/disguise
        for event in events {
            if (event.metadata["masked"] as? Bool) == true ||
               (event.metadata["disguise"] as? Bool) == true {
                indicators.wearingMask = true
                break
            }
        }
        
        // Check for stealthy movement
        for event in events {
            if (event.metadata["stealthy"] as? Bool) == true ||
               (event.metadata["slow"] as? Bool) == true && event.type.contains("motion") {
                indicators.stealthyMovement = true
                break
            }
        }
        
        // Check for person count
        var personCount = 0
        for event in events {
            if event.type == "person" {
                personCount += 1
            }
        }
        indicators.personCount = personCount
        
        // Check for regular occurrence (simplified - would use historical data in real implementation)
        indicators.isRegularOccurrence = false
        
        return indicators
    }
    
    // MARK: - Data Structures
    
    /// Recognized behavioral intent
    public enum Intent: String {
        case delivery = "delivery"
        case maintenance = "maintenance"
        case socialVisit = "social_visit"
        case securityCheck = "security_check"
        case criminal = "criminal"
        case unknown = "unknown"
    }
    
    /// Intent recognition result
    public struct IntentRecognition {
        public let intent: Intent
        public let confidence: Double
        public let reasoning: String
    }
    
    /// Security event representation
    public struct SecurityEvent {
        public let type: String
        public let timestamp: Date
        public let metadata: [String: Any]
        
        public init(type: String, timestamp: Date, metadata: [String: Any]) {
            self.type = type
            self.timestamp = timestamp
            self.metadata = metadata
        }
    }
    
    /// Behavioral indicators extracted from events
    private struct BehavioralIndicators {
        var timeOfDay: Int = 12
        var dayOfWeek: Int = 1
        var duration: TimeInterval = 0
        var focusZones: Set<String> = []
        var isCarryingObject: Bool = false
        var isKnownPerson: Bool = false
        var usedDoorbell: Bool = false
        var hasUniform: Bool = false
        var hasVehicle: Bool = false
        var hasTools: Bool = false
        var checkingEntryPoints: Bool = false
        var enteredProperty: Bool = false
        var avoidingDetection: Bool = false
        var testingSensors: Bool = false
        var forcedEntry: Bool = false
        var wearingMask: Bool = false
        var stealthyMovement: Bool = false
        var personCount: Int = 0
        var isRegularOccurrence: Bool = false
    }
}

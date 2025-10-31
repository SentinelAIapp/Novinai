//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//

import Foundation
import CoreLocation

/// Notification names for geofence events
public extension Notification.Name {
    static let residentArrived = Notification.Name("NovinResidentArrived")
    static let residentDeparted = Notification.Name("NovinResidentDeparted")
    static let geofenceStatusChanged = Notification.Name("NovinGeofenceStatusChanged")
}

/// Geofence permission status
public enum GeofencePermissionStatus {
    case granted
    case denied
    case restricted
    case notDetermined
    case unknown
}

/// Resident location status
public enum ResidentLocationStatus {
    case home
    case approaching(eta: TimeInterval)
    case away
    case unknown
}

/// Geofence zone type
public enum GeofenceZone: String {
    case home = "home"
    case approaching = "approaching"
    case extended = "extended"
    case custom = "custom"
}

/// Resident information
public struct Resident {
    public let id: String
    public let name: String
    public let type: ResidentType
    
    public init(id: String, name: String, type: ResidentType) {
        self.id = id
        self.name = name
        self.type = type
    }
}

/// Resident type
public enum ResidentType: String {
    case owner
    case adult
    case teen
    case child
    case pet
    case guest
}

/// Geofence context information
public struct GeofenceContext {
    public let residentsAtHome: [Resident]
    public let residentsApproaching: [(resident: Resident, eta: TimeInterval)]
    public let residentsAway: [Resident]
    public let recentEntries: [(resident: Resident, timestamp: Date)]
    public let recentExits: [(resident: Resident, timestamp: Date)]
    public let allResidentsAway: Bool
    
    public func hasRecentEntry(within seconds: TimeInterval) -> Bool {
        guard let mostRecent = recentEntries.first else { return false }
        return Date().timeIntervalSince(mostRecent.timestamp) < seconds
    }
    
    public func hasApproachingResident(eta: TimeInterval) -> Bool {
        return residentsApproaching.contains { $0.eta <= eta }
    }
}

/// Main geofence manager class
@available(iOS 14.0, macOS 11.0, *)
public class GeofenceManager: NSObject {
    // MARK: - Singleton
    
    /// Shared instance
    public static let shared = GeofenceManager()
    
    // MARK: - Properties
    
    private let locationManager = CLLocationManager()
    private var isInitialized = false
    private var permissionCallback: ((GeofencePermissionStatus) -> Void)?
    
    // Resident tracking
    private var residents: [String: Resident] = [:]
    private var residentsAtHome: Set<String> = []
    private var residentsApproaching: [String: TimeInterval] = [:]
    private var recentEntries: [(residentId: String, timestamp: Date)] = []
    private var recentExits: [(residentId: String, timestamp: Date)] = []
    
    // Regions
    private var homeRegion: CLCircularRegion?
    private var approachingRegion: CLCircularRegion?
    private var extendedRegion: CLCircularRegion?
    private var customRegions: [String: CLCircularRegion] = [:]
    
    // Configuration
    private let recentEventRetention: TimeInterval = 600 // 10 minutes
    private let approachingRadius: CLLocationDistance = 1000 // 1km
    private let extendedRadius: CLLocationDistance = 5000 // 5km
    
    // MARK: - Initialization
    
    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        // Only enable background location APIs when running as a bundled app
        // This prevents CoreLocation from throwing in CLI/test environments
        let isRunningAsApp = Bundle.main.bundlePath.hasSuffix(".app")
        if isRunningAsApp {
            locationManager.allowsBackgroundLocationUpdates = true
            locationManager.pausesLocationUpdatesAutomatically = true
        } else {
            // In headless/test runs we avoid enabling background features
            locationManager.pausesLocationUpdatesAutomatically = true
        }
        
        // Clean up old events periodically
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.cleanupOldEvents()
        }
    }
    
    // MARK: - Public API
    
    /// Initialize the geofence manager
    /// - Parameter permissionHandler: Callback for permission status
    public func initialize(permissionHandler: @escaping (GeofencePermissionStatus) -> Void) {
        permissionCallback = permissionHandler
        
        // Check current status
        let status = locationManager.authorizationStatus
        handleAuthorizationStatus(status)
    }
    
    /// Register a resident
    /// - Parameters:
    ///   - id: Resident ID
    ///   - name: Resident name
    ///   - type: Resident type
    public func registerResident(id: String, name: String, type: ResidentType) {
        let resident = Resident(id: id, name: name, type: type)
        residents[id] = resident
    }
    
    /// Remove a resident
    /// - Parameter id: Resident ID
    public func removeResident(id: String) {
        residents.removeValue(forKey: id)
        residentsAtHome.remove(id)
        residentsApproaching.removeValue(forKey: id)
    }
    
    /// Set up home region
    /// - Parameters:
    ///   - center: Center coordinate
    ///   - radius: Radius in meters
    public func setupHomeRegion(center: CLLocationCoordinate2D, radius: CLLocationDistance) {
        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else {
            return
        }
        
        // Home region
        let home = CLCircularRegion(
            center: center,
            radius: radius,
            identifier: GeofenceZone.home.rawValue
        )
        home.notifyOnEntry = true
        home.notifyOnExit = true
        locationManager.startMonitoring(for: home)
        homeRegion = home
        
        // Approaching region
        let approaching = CLCircularRegion(
            center: center,
            radius: radius + approachingRadius,
            identifier: GeofenceZone.approaching.rawValue
        )
        approaching.notifyOnEntry = true
        approaching.notifyOnExit = false
        locationManager.startMonitoring(for: approaching)
        approachingRegion = approaching
        
        // Extended region
        let extended = CLCircularRegion(
            center: center,
            radius: radius + extendedRadius,
            identifier: GeofenceZone.extended.rawValue
        )
        extended.notifyOnEntry = true
        extended.notifyOnExit = false
        locationManager.startMonitoring(for: extended)
        extendedRegion = extended
    }
    
    /// Request location permissions
    /// Note: This should be called by the host app, not the SDK
    public func requestPermissions() {
        locationManager.requestAlwaysAuthorization()
    }
    
    /// Check if a resident is home
    /// - Parameter residentId: Resident ID
    /// - Returns: True if resident is home
    public func isResidentHome(_ residentId: String) -> Bool {
        return residentsAtHome.contains(residentId)
    }
    
    /// Get resident location status
    /// - Parameter residentId: Resident ID
    /// - Returns: Resident location status
    public func getResidentStatus(_ residentId: String) -> ResidentLocationStatus {
        if residentsAtHome.contains(residentId) {
            return .home
        } else if let eta = residentsApproaching[residentId] {
            return .approaching(eta: eta)
        } else if residents[residentId] != nil {
            return .away
        } else {
            return .unknown
        }
    }
    
    /// Get geofence context for threat assessment
    /// - Returns: Geofence context
    public func getContext() -> GeofenceContext {
        let residentsAtHomeArray = residentsAtHome.compactMap { id -> Resident? in 
            return residents[id] 
        }
        
        var residentsApproachingArray: [(resident: Resident, eta: TimeInterval)] = []
        for (id, eta) in residentsApproaching {
            if let resident = residents[id] {
                residentsApproachingArray.append((resident, eta))
            }
        }
        
        let residentsAwayArray = residents.values.filter { resident in
            !residentsAtHome.contains(resident.id) && !residentsApproaching.keys.contains(resident.id)
        }
        
        var recentEntriesMapped: [(resident: Resident, timestamp: Date)] = []
        for entry in recentEntries {
            if let resident = residents[entry.residentId] {
                recentEntriesMapped.append((resident, entry.timestamp))
            }
        }
        
        var recentExitsMapped: [(resident: Resident, timestamp: Date)] = []
        for exit in recentExits {
            if let resident = residents[exit.residentId] {
                recentExitsMapped.append((resident, exit.timestamp))
            }
        }
        
        return GeofenceContext(
            residentsAtHome: residentsAtHomeArray,
            residentsApproaching: residentsApproachingArray,
            residentsAway: residentsAwayArray,
            recentEntries: recentEntriesMapped,
            recentExits: recentExitsMapped,
            allResidentsAway: residentsAtHome.isEmpty
        )
    }
    
    // MARK: - Private Methods
    
    private func handleAuthorizationStatus(_ status: CLAuthorizationStatus) {
        switch status {
        case .authorizedAlways:
            permissionCallback?(.granted)
            isInitialized = true
            // Start location updates if needed
            startLocationUpdates()
        case .authorizedWhenInUse:
            permissionCallback?(.granted)
            isInitialized = true
            // Start location updates but warn about limitations
            startLocationUpdates()
        case .denied:
            permissionCallback?(.denied)
        case .restricted:
            permissionCallback?(.restricted)
        case .notDetermined:
            permissionCallback?(.notDetermined)
        @unknown default:
            permissionCallback?(.unknown)
        }
        
        NotificationCenter.default.post(
            name: .geofenceStatusChanged,
            object: nil,
            userInfo: ["status": status]
        )
    }
    
    private func startLocationUpdates() {
        locationManager.startUpdatingLocation()
    }
    
    private func cleanupOldEvents() {
        let now = Date()
        recentEntries = recentEntries.filter { now.timeIntervalSince($0.timestamp) < recentEventRetention }
        recentExits = recentExits.filter { now.timeIntervalSince($0.timestamp) < recentEventRetention }
    }
    
    private func getCurrentUserId() -> String? {
        // In a real implementation, this would get the current user ID
        // from the authentication system
        return residents.first?.key
    }
    
    private func estimateETA(from location: CLLocation, to region: CLCircularRegion) -> TimeInterval {
        // Simple estimation based on distance and average speed (5 m/s or 18 km/h)
        let center = CLLocation(latitude: region.center.latitude, longitude: region.center.longitude)
        let distance = location.distance(from: center) - region.radius
        
        // Average speed: 5 m/s (walking/slow driving)
        let averageSpeed = 5.0
        
        return max(0, distance / averageSpeed)
    }
}

// MARK: - CLLocationManagerDelegate

@available(iOS 14.0, macOS 11.0, *)
extension GeofenceManager: CLLocationManagerDelegate {
    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        handleAuthorizationStatus(manager.authorizationStatus)
    }
    
    public func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard region is CLCircularRegion else { return }
        
        if region.identifier == GeofenceZone.home.rawValue {
            // Resident arrived home
            if let userId = getCurrentUserId() {
                residentsAtHome.insert(userId)
                residentsApproaching.removeValue(forKey: userId)
                recentEntries.append((userId, Date()))
                
                NotificationCenter.default.post(
                    name: .residentArrived,
                    object: nil,
                    userInfo: ["userId": userId]
                )
            }
        } else if region.identifier == GeofenceZone.approaching.rawValue {
            // Resident approaching home
            if let userId = getCurrentUserId(), let homeRegion = homeRegion {
                // Get current location to estimate ETA
                if let location = manager.location {
                    let eta = estimateETA(from: location, to: homeRegion)
                    residentsApproaching[userId] = eta
                }
            }
        }
    }
    
    public func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        if region.identifier == GeofenceZone.home.rawValue {
            // Resident left home
            if let userId = getCurrentUserId() {
                residentsAtHome.remove(userId)
                recentExits.append((userId, Date()))
                
                NotificationCenter.default.post(
                    name: .residentDeparted,
                    object: nil,
                    userInfo: ["userId": userId]
                )
            }
        }
    }
    
    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, let userId = getCurrentUserId() else { return }
        
        // Update ETA if approaching
        if !residentsAtHome.contains(userId), let homeRegion = homeRegion {
            let distance = location.distance(from: CLLocation(
                latitude: homeRegion.center.latitude,
                longitude: homeRegion.center.longitude
            ))
            
            if distance <= approachingRadius + homeRegion.radius {
                let eta = estimateETA(from: location, to: homeRegion)
                residentsApproaching[userId] = eta
            } else {
                residentsApproaching.removeValue(forKey: userId)
            }
        }
    }
    
    public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location Manager failed with error: \(error.localizedDescription)")
    }
}

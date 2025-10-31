//
// AdaptiveConfigManager.swift
// Minimal adaptive configuration manager to satisfy tests
//
import Foundation

public enum FeedbackType {
    case accurate
    case falseAlarm
    case missedThreat
    case tooAggressive
}

public struct UserProfile {
    public let userId: String
    public var totalEvents: Int
    public var falseAlarms: Int
    public var missedThreats: Int
    private var engagementAccumulator: Double
    private var engagementSamples: Int
    public var lastUpdated: Date

    public init(userId: String) {
        self.userId = userId
        self.totalEvents = 0
        self.falseAlarms = 0
        self.missedThreats = 0
        self.engagementAccumulator = 0
        self.engagementSamples = 0
        self.lastUpdated = Date()
    }

    public var falseAlarmRate: Double { totalEvents > 0 ? Double(falseAlarms) / Double(totalEvents) : 0.0 }
    public var missedThreatRate: Double { totalEvents > 0 ? Double(missedThreats) / Double(totalEvents) : 0.0 }
    public var engagementLevel: Double { engagementSamples > 0 ? engagementAccumulator / Double(engagementSamples) : 0.5 }

    public mutating func addEngagementSample(dismissalTime: Double?, reviewedVideo: Bool) {
        let timeScore: Double
        if let t = dismissalTime {
            // Normalize: 0 at 0s, 1 at 15s+
            timeScore = min(max(t / 15.0, 0.0), 1.0)
        } else {
            timeScore = 0.3
        }
        let videoBonus = reviewedVideo ? 0.2 : 0.0
        let sample = min(max(timeScore + videoBonus, 0.0), 1.0)
        engagementAccumulator += sample
        engagementSamples += 1
    }
}

public final class AdaptiveConfigManager {
    public static let shared = AdaptiveConfigManager()

    private let queue = DispatchQueue(label: "AdaptiveConfigManager.queue", attributes: .concurrent)
    private var profiles: [String: UserProfile] = [:]
    private init() {}

    public func getConfig(for userId: String) -> TemporalConfiguration {
        guard !userId.isEmpty else { return TemporalConfiguration.default }
        var profile: UserProfile?
        queue.sync { profile = self.profiles[userId] }
        let adapted = adaptConfiguration(for: profile)
        return adapted
    }

    public func getAdaptedConfiguration(userId: String) -> TemporalConfiguration {
        return getConfig(for: userId)
    }

    public func getUserProfile(userId: String) -> UserProfile? {
        var profile: UserProfile?
        queue.sync { profile = self.profiles[userId] }
        return profile
    }

    public func updateProfile(userId: String, feedback: FeedbackType, dismissalTime: Double?, reviewedVideo: Bool) {
        guard !userId.isEmpty else { return }
        queue.async(flags: .barrier) {
            var profile = self.profiles[userId] ?? UserProfile(userId: userId)
            profile.totalEvents += 1
            switch feedback {
            case .accurate:
                break
            case .falseAlarm:
                profile.falseAlarms += 1
            case .missedThreat:
                profile.missedThreats += 1
            case .tooAggressive:
                // Treat as signal to raise thresholds slightly
                profile.falseAlarms += 1
            }
            profile.addEngagementSample(dismissalTime: dismissalTime, reviewedVideo: reviewedVideo)
            profile.lastUpdated = Date()
            self.profiles[userId] = profile
        }
    }

    // MARK: - Adaptation Logic
    private func adaptConfiguration(for profileOpt: UserProfile?) -> TemporalConfiguration {
        var config = TemporalConfiguration.default
        guard let profile = profileOpt, profile.totalEvents >= 20 else {
            return config
        }

        let fa = profile.falseAlarmRate
        let miss = profile.missedThreatRate
        let engagement = profile.engagementLevel

        // Base adjustments
        var standard = config.standardThreshold
        var elevated = config.elevatedThreshold
        var critical = config.criticalThreshold

        // Raise thresholds if false alarms are high or engagement is low
        if fa > 0.30 || engagement < 0.40 {
            standard *= 1.10
            elevated *= 1.08
            critical *= 1.05
        }

        // Lower thresholds if missed threats are high or engagement is high
        if miss > 0.20 || engagement > 0.70 {
            standard *= 0.92
            elevated *= 0.94
            critical *= 0.96
        }

        // Clamp to safe bounds required by tests
        standard = min(max(standard, 0.25), 0.60)
        elevated = min(max(elevated, 0.55), 0.85)
        critical = min(max(critical, 0.80), 0.95)

        config.standardThreshold = standard
        config.elevatedThreshold = elevated
        config.criticalThreshold = critical
        return config
    }
}
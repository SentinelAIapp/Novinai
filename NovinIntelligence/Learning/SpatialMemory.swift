import Foundation

// MARK: - Spatial Memory

struct SpatialMemory: Codable {
    private var sensorQuirks: [String: SensorQuirk] = [:]

    mutating func learn(sensorId: String, context: QuirkContext, wasFalseAlarm: Bool) {
        var quirk = sensorQuirks[sensorId] ?? SensorQuirk(sensorId: sensorId)
        quirk.sampleCount += 1

        if wasFalseAlarm {
            quirk.falseAlarmCount += 1

            // Learn wind sensitivity threshold
            if let wind = context.windSpeed, wind > 10.0 {
                if let existing = quirk.windSensitivity {
                    quirk.windSensitivity = existing * 0.8 + wind * 0.2
                } else {
                    quirk.windSensitivity = wind
                }
            }

            // Learn sunlight hours (camera glare window)
            if let hour = context.hour {
                quirk.sunlightHours.insert(hour)
            }
        }

        // Update suppression factor (cap at 50%)
        let falseAlarmRate = quirk.sampleCount > 0 ? Double(quirk.falseAlarmCount) / Double(quirk.sampleCount) : 0.0
        quirk.learnedSuppression = max(0.5, 1.0 - (falseAlarmRate * 0.5))

        sensorQuirks[sensorId] = quirk
    }

    func checkQuirk(sensorId: String, context: QuirkContext) -> QuirkMatch? {
        guard let quirk = sensorQuirks[sensorId] else { return nil }

        var matchScore = 0.0
        var hasSignal = false

        if let windSpeed = context.windSpeed, let windTrigger = quirk.windSensitivity, windSpeed > windTrigger {
            matchScore += 0.4
            hasSignal = true
        }

        if let hour = context.hour, quirk.sunlightHours.contains(hour) {
            matchScore += 0.4
            hasSignal = true
        }

        guard hasSignal, matchScore > 0.6, quirk.sampleCount >= 5 else { return nil }

        return QuirkMatch(
            description: quirk.description,
            confidence: min(1.0, matchScore * quirk.confidence),
            suppressionFactor: quirk.learnedSuppression
        )
    }

    func getSummary() -> String? {
        let parts = sensorQuirks.values.compactMap { q -> String? in
            guard q.sampleCount >= 5 else { return nil }
            return "\(q.sensorId): \(q.description)"
        }
        return parts.isEmpty ? nil : parts.joined(separator: "; ")
    }
}

struct SensorQuirk: Codable {
    let sensorId: String
    var windSensitivity: Double? = nil
    var sunlightHours: Set<Int> = []
    var falseAlarmCount: Int = 0
    var sampleCount: Int = 0
    var learnedSuppression: Double = 1.0

    var confidence: Double { min(1.0, Double(sampleCount) / 10.0) }

    var description: String {
        var parts: [String] = []
        if let wind = windSensitivity { parts.append("wind-sensitive >\(Int(wind))mph") }
        if !sunlightHours.isEmpty { parts.append("sun glare \(sunlightHours.sorted())") }
        return parts.isEmpty ? "sensor quirk" : parts.joined(separator: ", ")
    }
}



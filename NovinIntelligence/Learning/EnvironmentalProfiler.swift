import Foundation

// MARK: - Environmental Profiler

struct EnvironmentalProfiler: Codable {
    private var sensorProfiles: [String: EnvironmentalProfile] = [:]

    mutating func observe(sensorId: String, timestamp: Date, weatherData: WeatherData?, wasFalseAlarm: Bool) {
        var profile = sensorProfiles[sensorId] ?? EnvironmentalProfile(sensorId: sensorId)
        profile.sampleCount += 1

        if wasFalseAlarm {
            let hour = Calendar.current.component(.hour, from: timestamp)
            profile.sunlightObservations[hour, default: 0] += 1
            if profile.sunlightObservations[hour]! >= 3 {
                profile.sunlightHours.insert(hour)
                let totalAtHour = max(profile.sampleCount, 1)
                profile.sunlightCorrelation = Double(profile.sunlightObservations[hour]!) / Double(totalAtHour)
            }

            if let wind = weatherData?.windSpeed {
                profile.windObservations.append(wind)
                if profile.windObservations.count >= 5 {
                    let avg = profile.windObservations.reduce(0, +) / Double(profile.windObservations.count)
                    profile.windThreshold = avg * 0.8
                    profile.windCorrelation = 0.8
                }
            }

            profile.falseAlarmCount += 1
            let rate = Double(profile.falseAlarmCount) / Double(max(1, profile.sampleCount))
            profile.learnedSuppression = max(0.6, 1.0 - (rate * 0.4))
        }

        sensorProfiles[sensorId] = profile
    }

    func checkEnvironmentalTrigger(sensorId: String, timestamp: Date, weatherData: WeatherData?) -> EnvironmentalMatch? {
        guard let profile = sensorProfiles[sensorId] else { return nil }
        let hour = Calendar.current.component(.hour, from: timestamp)

        var score = 0.0
        var reasons: [String] = []

        if profile.sunlightHours.contains(hour), profile.sunlightCorrelation > 0.7 {
            score += 0.5
            reasons.append("sun glare pattern")
        }
        if let wind = weatherData?.windSpeed, let threshold = profile.windThreshold, wind > threshold, profile.windCorrelation > 0.7 {
            score += 0.5
            reasons.append("wind sensitivity")
        }

        guard score > 0.6, profile.sampleCount >= 5 else { return nil }

        return EnvironmentalMatch(
            reasons: reasons,
            confidence: score * profile.confidence,
            suppressionFactor: profile.learnedSuppression
        )
    }
}

struct EnvironmentalProfile: Codable {
    let sensorId: String
    var sunlightHours: Set<Int> = []
    var sunlightObservations: [Int: Int] = [:]
    var windThreshold: Double? = nil
    var windObservations: [Double] = []
    var windCorrelation: Double = 0.0
    var sunlightCorrelation: Double = 0.0
    var sampleCount: Int = 0
    var falseAlarmCount: Int = 0
    var learnedSuppression: Double = 1.0
    var confidence: Double { min(1.0, Double(sampleCount) / 10.0) }
}

struct WeatherData: Codable {
    let windSpeed: Double
    let temperature: Double?
    let conditions: String?
}



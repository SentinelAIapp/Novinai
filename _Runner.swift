import Foundation
import NovinIntelligence

@main
struct ScenarioRunner {
    static func main() async {
        do {
            // Use NovinIntelligence.shared which doesn't require initialization
            let scenarios = ScenarioRunner.scenarios()
            for (name, json) in scenarios {
                do {
                    let assessment = try await NovinIntelligence.shared.assess(requestJson: json)
                    ScenarioRunner.printResult(name: name, assessment: assessment)
                } catch {
                    fputs("[ERROR] Scenario \(name) failed: \(error)\n", stderr)
                }
            }
        } catch {
            fputs("[FATAL] Failed: \(error)\n", stderr)
        }
    }

    private static func now() -> TimeInterval { Date().timeIntervalSince1970 }

    private static func scenarios() -> [(String, String)] {
        let t = now()
        let s1 = [
            "home_mode": "home",
            "events": [
                [
                    "type": "motion",
                    "timestamp": t,
                    "location": "living_room",
                    "confidence": 0.9,
                    "metadata": [
                        "is_entry_point": false,
                        "time_period": "afternoon",
                        "aggregated_count": 1
                    ]
                ]
            ],
            "crime_context": ["crime_rate_24h": 0.05],
            "weather_alert": ["level": 0.1]
        ] as [String: Any]

        let s2 = [
            "home_mode": "away",
            "events": [
                ["type": "motion", "timestamp": t, "location": "front_door", "confidence": 0.95, "metadata": ["is_entry_point": true, "time_period": "night"]],
                ["type": "door", "timestamp": t + 10, "location": "front_door", "confidence": 0.95, "metadata": ["is_entry_point": true, "time_period": "night"]]
            ],
            "crime_context": ["crime_rate_24h": 0.40, "crime_index": 0.35],
            "weather_alert": ["level": 0.2]
        ] as [String: Any]

        let s3 = [
            "home_mode": "away",
            "events": [
                ["type": "motion", "timestamp": t, "location": "garage", "confidence": 0.9],
                ["type": "motion", "timestamp": t + 20, "location": "garage", "confidence": 0.9],
                ["type": "motion", "timestamp": t + 40, "location": "garage", "confidence": 0.9],
                ["type": "person", "timestamp": t - 10, "location": "garage", "confidence": 0.0, "metadata": ["sensor_reliability": 0.2]]
            ],
            "crime_context": ["crime_rate_24h": 0.20],
            "weather_alert": ["level": 0.1]
        ] as [String: Any]

        let s4 = [
            "home_mode": "home",
            "events": [
                ["type": "motion", "timestamp": t, "location": "backyard", "confidence": 0.9]
            ],
            "crime_context": ["crime_rate_24h": 0.0],
            "weather_alert": ["level": 0.9]
        ] as [String: Any]

        let s5 = [
            "home_mode": "home",
            "events": [
                ["type": "motion", "timestamp": t, "location": "hallway", "confidence": 0.85, "metadata": ["time_period": "night"]]
            ],
            "quiet_hours": ["start": 23, "end": 6],
            "crime_context": ["crime_rate_24h": 0.1],
            "weather_alert": ["level": 0.2]
        ] as [String: Any]

        let s6 = [
            "home_mode": "away",
            "events": [
                ["type": "motion", "timestamp": t, "location": "driveway", "confidence": 0.9],
                ["type": "motion", "timestamp": t + 10, "location": "front_door", "confidence": 0.9],
                ["type": "door", "timestamp": t + 20, "location": "front_door", "confidence": 0.95, "metadata": ["is_entry_point": true]]
            ],
            "crime_context": ["crime_rate_24h": 0.25],
            "weather_alert": ["level": 0.1]
        ] as [String: Any]

        func toJSON(_ dict: [String: Any]) -> String {
            let data = try! JSONSerialization.data(withJSONObject: dict)
            return String(data: data, encoding: .utf8)!
        }

        return [
            ("pet_ambient_daytime_home", toJSON(s1)),
            ("high_crime_night_away", toJSON(s2)),
            ("camera_degraded_blind_fallback", toJSON(s3)),
            ("severe_weather_only", toJSON(s4)),
            ("quiet_hours_suppression", toJSON(s5)),
            ("multi_zone_escalation", toJSON(s6))
        ]
    }

    private static func printResult(name: String, assessment: SecurityAssessment) {
        print("=== \(name) ===")
        print("threat_level=\(assessment.threatLevel.rawValue)")
        print("confidence=\(String(format: "%.2f", assessment.confidence))")
        print("score=\(String(format: "%.3f", assessment.finalScore))")
        if let summary = assessment.summary {
            print("summary=\(summary.prefix(100))")
        }
        print("")
    }
}

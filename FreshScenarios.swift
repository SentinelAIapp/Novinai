// FreshScenarios.swift
// Brand-new scenarios exercising NovinIntelligence without reusing existing tests

import Foundation
import NovinIntelligence

@main
struct FreshScenarios {
    static func main() async {
        do {
            // Configure privacy to avoid keychain consent dependency during local test
            NovinIntelligence.setPrivacySettings(PrivacySettings(requireConsent: false, persistMode: .none, retentionDays: 0, anonymize: true))

            let now = Date().timeIntervalSince1970

            let scenarios: [(String, String)] = [
                (
                    "resident_valid_entry_daytime",
                    Self.json([
                        "home_mode": "home",
                        "events": [
                            [
                                "type": "person",
                                "timestamp": now,
                                "confidence": 0.95,
                                "metadata": [
                                    "location": "front_door",
                                    "face": "known",
                                    "is_known_person": true
                                ]
                            ],
                            [
                                "type": "door",
                                "timestamp": now + 2,
                                "confidence": 0.9,
                                "metadata": [
                                    "location": "front_door",
                                    "key_used": true
                                ]
                            ]
                        ]
                    ])
                ),
                (
                    "home_entry_burst_front_door",
                    Self.json([
                        "home_mode": "home",
                        "events": [
                            [
                                "type": "motion",
                                "timestamp": now + 0,
                                "confidence": 0.7,
                                "metadata": [
                                    "location": "front_door"
                                ]
                            ],
                            [
                                "type": "motion",
                                "timestamp": now + 10,
                                "confidence": 0.7,
                                "metadata": [
                                    "location": "front_door"
                                ]
                            ],
                            [
                                "type": "motion",
                                "timestamp": now + 22,
                                "confidence": 0.7,
                                "metadata": [
                                    "location": "front_door"
                                ]
                            ]
                        ]
                    ])
                ),
                (
                    "home_entry_burst_front_window",
                    Self.json([
                        "home_mode": "home",
                        "events": [
                            [
                                "type": "motion",
                                "timestamp": now + 0,
                                "confidence": 0.7,
                                "metadata": [
                                    "location": "front_window"
                                ]
                            ],
                            [
                                "type": "motion",
                                "timestamp": now + 18,
                                "confidence": 0.7,
                                "metadata": [
                                    "location": "front_window"
                                ]
                            ]
                        ]
                    ])
                ),
                (
                    "public_space_passing_by",
                    Self.json([
                        "home_mode": "away",
                        "events": [
                            [
                                "type": "person",
                                "timestamp": now,
                                "confidence": 0.8,
                                "metadata": [
                                    "location": "sidewalk"
                                ]
                            ]
                        ]
                    ])
                ),
                (
                    "interior_unknown_motion",
                    Self.json([
                        "home_mode": "away",
                        "events": [
                            [
                                "type": "motion",
                                "timestamp": now,
                                "confidence": 0.7,
                                "metadata": [
                                    "location": "kitchen"
                                ]
                            ]
                        ]
                    ])
                ),
                (
                    "forced_entry_breach",
                    Self.json([
                        "home_mode": "away",
                        "events": [
                            [
                                "type": "door",
                                "timestamp": now,
                                "confidence": 0.95,
                                "metadata": [
                                    "location": "back_door",
                                    "forced": true
                                ]
                            ],
                            [
                                "type": "motion",
                                "timestamp": now + 1,
                                "confidence": 0.9,
                                "metadata": [
                                    "location": "hallway"
                                ]
                            ]
                        ]
                    ])
                ),
                (
                    "package_delivery_daytime",
                    Self.json([
                        "home_mode": "home",
                        "events": [
                            [
                                "type": "person",
                                "timestamp": now,
                                "confidence": 0.9,
                                "metadata": [
                                    "location": "front_door",
                                    "uniform": true,
                                    "carrying_package": true
                                ]
                            ],
                            [
                                "type": "doorbell",
                                "timestamp": now + 1,
                                "confidence": 0.8,
                                "metadata": [
                                    "location": "front_door"
                                ]
                            ]
                        ]
                    ])
                ),
                (
                    "pet_environmental_motion",
                    Self.json([
                        "home_mode": "home",
                        "events": [
                            [
                                "type": "motion",
                                "timestamp": now,
                                "confidence": 0.6,
                                "metadata": [
                                    "location": "living_room",
                                    "pet": true,
                                    "environmental": true
                                ]
                            ]
                        ]
                    ])
                )
            ]

            for (name, json) in scenarios {
                do {
                    let result = try await NovinIntelligence.shared.assess(requestJson: json)
                    print("=== \(name) ===")
                    print("Threat: \(result.threatLevel)")
                    print(String(format: "Score: %.3f  Confidence: %.2f", result.finalScore, result.confidence))
                    if let summary = result.summary { print("Summary: \(summary)") }
                    if let rec = result.recommendation { print("Recommendation: \(rec)") }
                    print("")
                } catch {
                    fputs("[ERROR] Scenario \(name) failed: \(error)\n", stderr)
                }
            }
        } catch {
            fputs("[FATAL] Initialization failed: \(error)\n", stderr)
            exit(1)
        }
    }

    private static func json(_ dict: [String: Any]) -> String {
        let data = try! JSONSerialization.data(withJSONObject: dict, options: [])
        return String(data: data, encoding: .utf8)!
    }
}

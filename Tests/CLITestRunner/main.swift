import Foundation
import NovinIntelligence

@main
struct CLITestRunner {

    static func main() async {
        // Configure privacy to disable Keychain
        let settings = PrivacySettings(requireConsent: false, persistMode: .none)
        NovinIntelligence.shared.configure(privacy: settings)

        print("--- NovinIntelligence CLI Test Runner ---")

        await runTest(name: "Routine Daytime Motion (Home)", homeMode: "home", events: [
            makeEvent(type: "motion", metadata: ["location": "living_room"])
        ])

        await runTest(name: "Glass Break at 2 AM (Home)", homeMode: "home", events: [
            makeEvent(type: "glassbreak", metadata: ["location": "front_window"], hour: 2)
        ])

        await runTest(name: "Forced Door Entry (Away)", homeMode: "away", events: [
            makeEvent(type: "door", metadata: ["location": "back_door", "forced": true])
        ])

        await runTest(name: "Motion Burst at Front Door (Home)", homeMode: "home", events: [
            makeEvent(type: "motion", metadata: ["location": "front_door"], offsetSeconds: 0),
            makeEvent(type: "motion", metadata: ["location": "front_door"], offsetSeconds: 5),
            makeEvent(type: "motion", metadata: ["location": "front_door"], offsetSeconds: 10)
        ])
        
        await runTest(name: "Suspicious Loitering (Away)", homeMode: "away", events: [
            makeEvent(type: "person", metadata: ["location": "driveway"], offsetSeconds: 0),
            makeEvent(type: "motion", metadata: ["location": "driveway"], offsetSeconds: 60),
            makeEvent(type: "motion", metadata: ["location": "porch"], offsetSeconds: 120)
        ])

        print("--- Test Run Complete ---")
    }

    static func runTest(name: String, homeMode: String, events: [[String: Any]]) async {
        print("\n======================================================")
        print("🎬 TEST: \(name)")
        print("======================================================")

        let request: [String: Any] = [
            "timestamp": Date().timeIntervalSince1970,
            "home_mode": homeMode,
            "events": events
        ]

        do {
            let jsonData = try JSONSerialization.data(withJSONObject: request, options: .prettyPrinted)
            let jsonString = String(data: jsonData, encoding: .utf8)!

            print("\n--- ➡️ SDK Input ---")
            print(jsonString)

            let result = try await NovinIntelligence.shared.assess(requestJson: jsonString)

            print("\n--- ⬅️ SDK Output ---")
            print("Threat Level: \(result.threatLevel.rawValue)")
            print("Score: \(String(format: "%.3f", result.finalScore))")
            print("Confidence: \(String(format: "%.2f", result.confidence))")
            print("\nSummary:")
            print(result.summary ?? "N/A")
            print("\nDetailed Reasoning:")
            print(result.detailedReasoning ?? "N/A")

        } catch {
            print("\n--- ❌ ERROR ---")
            print(error.localizedDescription)
        }
    }

    static func makeEvent(type: String, metadata: [String: Any], hour: Int? = nil, offsetSeconds: Int = 0) -> [String: Any] {
        var event: [String: Any] = [
            "type": type,
            "metadata": metadata
        ]

        let now = Date()
        var timestamp = now.addingTimeInterval(TimeInterval(offsetSeconds))

        if let hour = hour {
            let calendar = Calendar.current
            var components = calendar.dateComponents([.year, .month, .day], from: now)
            components.hour = hour
            components.minute = 0
            components.second = 0
            timestamp = calendar.date(from: components) ?? now
        }
        
        event["timestamp"] = timestamp.timeIntervalSince1970

        return event
    }
}

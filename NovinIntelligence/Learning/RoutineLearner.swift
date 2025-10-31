import Foundation

// MARK: - Routine Learner

struct RoutineLearner: Codable {
    private var routines: [RoutinePattern] = []

    func matchRoutine(eventType: EventType, timestamp: Date, location: String?) -> RoutineMatch? {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: timestamp)
        let weekday = calendar.component(.weekday, from: timestamp)

        for routine in routines {
            guard (routine.confidence ?? 0.0) > 0.7 else { continue }
            if let days = routine.daysOfWeek, !days.contains(weekday) { continue }
            if abs(routine.hourOfDay - hour) > 1 { continue }
            if !routine.eventTypes.contains(eventType) { continue }

            return RoutineMatch(
                description: routine.description,
                confidence: routine.confidence ?? 0.0,
                dampeningFactor: routine.learnedDampening
            )
        }
        return nil
    }

    mutating func observe(eventType: EventType, timestamp: Date, location: String?, userDismissed: Bool) {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: timestamp)
        let weekday = calendar.component(.weekday, from: timestamp)

        if let idx = routines.firstIndex(where: { r in
            r.hourOfDay == hour && (r.daysOfWeek?.contains(weekday) ?? true) && r.eventTypes.contains(eventType)
        }) {
            var routine = routines[idx]
            routine.occurrences += 1
            if userDismissed { routine.dismissalCount += 1 }
            let confidence = Double(routine.dismissalCount) / Double(max(1, routine.occurrences))
            routine.confidence = confidence
            routine.learnedDampening = max(0.5, 1.0 - (confidence * 0.6))
            routines[idx] = routine
        } else if userDismissed {
            let desc = "Routine at \(hour):00 on \(weekdayName(weekday))"
            let newRoutine = RoutinePattern(
                description: desc,
                hourOfDay: hour,
                daysOfWeek: [weekday],
                eventTypes: [eventType],
                occurrences: 1,
                dismissalCount: 1,
                confidence: 1.0 / 1.0,
                learnedDampening: 0.7
            )
            routines.append(newRoutine)
        }

        routines.removeAll { $0.occurrences < 3 || ($0.confidence ?? 0.0) < 0.5 }
    }
}

private func weekdayName(_ i: Int) -> String {
    let names = ["?", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    return (i >= 1 && i <= 7) ? names[i] : "?"
}

struct RoutinePattern: Codable {
    var description: String
    let hourOfDay: Int
    let daysOfWeek: Set<Int>?
    var eventTypes: Set<EventType>
    var occurrences: Int
    var dismissalCount: Int
    var confidence: Double?
    var learnedDampening: Double
}



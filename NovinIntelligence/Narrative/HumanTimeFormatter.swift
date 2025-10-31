//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
// Licensed for commercial use only. Unauthorized copying, distribution,
// modification, or use is strictly prohibited.
//
import Foundation

/// Converts timestamps into human-readable relative time phrases
@available(iOS 15.0, macOS 12.0, *)
public struct HumanTimeFormatter {
    
    /// Format timestamp as natural language relative to current time
    /// - Parameters:
    ///   - timestamp: The event timestamp
    ///   - now: Reference time (defaults to current time)
    ///   - includeTimeOfDay: Whether to add "this morning/afternoon/evening"
    /// - Returns: Human-readable time phrase (e.g., "10 AM this morning", "2 minutes ago")
    public static func format(timestamp: Date, relativeTo now: Date = Date(), includeTimeOfDay: Bool = true) -> String {
        var calendar = Calendar.current
        calendar.timeZone = TimeZone.current  // Use device timezone, not UTC
        let components = calendar.dateComponents([.hour, .minute], from: timestamp)
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        
        // Check if today (in local timezone)
        if calendar.isDateInToday(timestamp) {
            // Very recent (within 5 minutes)
            if now.timeIntervalSince(timestamp) < 300 {
                return "moments ago"
            }
            // Within last hour
            else if now.timeIntervalSince(timestamp) < 3600 {
                let mins = Int(now.timeIntervalSince(timestamp) / 60)
                return "\(mins) minute\(mins == 1 ? "" : "s") ago"
            }
            // Earlier today
            else {
                let timeStr = formatTime(hour: hour, minute: minute)
                if includeTimeOfDay {
                    let period = timeOfDay(hour: hour)
                    return "\(timeStr) \(period)"
                } else {
                    return timeStr
                }
            }
        }
        // Yesterday
        else if calendar.isDateInYesterday(timestamp) {
            return formatTime(hour: hour, minute: minute) + " yesterday"
        }
        // Older
        else {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            return formatter.string(from: timestamp)
        }
    }
    
    /// Format time as 12-hour clock (e.g., "10 AM", "2:30 PM")
    private static func formatTime(hour: Int, minute: Int) -> String {
        let period = hour < 12 ? "AM" : "PM"
        let displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour)
        if minute == 0 {
            return "\(displayHour) \(period)"
        } else {
            return String(format: "%d:%02d %@", displayHour, minute, period)
        }
    }
    
    /// Get time of day phrase
    private static func timeOfDay(hour: Int) -> String {
        switch hour {
        case 0..<6:
            return "early this morning"
        case 6..<12:
            return "this morning"
        case 12..<17:
            return "this afternoon"
        case 17..<21:
            return "this evening"
        default:
            return "tonight"
        }
    }
    
    /// Format duration in human-readable format
    /// - Parameter seconds: Duration in seconds
    /// - Returns: Human phrase (e.g., "45 seconds", "2 minutes", "about 3 hours")
    public static func formatDuration(_ seconds: Double) -> String {
        switch seconds {
        case ..<60:
            let s = Int(seconds)
            return "\(s) second\(s == 1 ? "" : "s")"
        case 60..<3600:
            let mins = Int(seconds / 60)
            return "\(mins) minute\(mins == 1 ? "" : "s")"
        case 3600..<86400:
            let hours = Int(seconds / 3600)
            return "about \(hours) hour\(hours == 1 ? "" : "s")"
        default:
            let days = Int(seconds / 86400)
            return "\(days) day\(days == 1 ? "" : "s")"
        }
    }
    
    /// Is this timestamp during delivery hours? (9 AM - 7 PM)
    public static func isDeliveryHours(_ timestamp: Date) -> Bool {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: timestamp)
        return hour >= 9 && hour < 19
    }
    
    /// Is this timestamp at night? (9 PM - 6 AM)
    public static func isNightTime(_ timestamp: Date) -> Bool {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: timestamp)
        return hour >= 21 || hour < 6
    }
}


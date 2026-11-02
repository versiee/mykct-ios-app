//
//  ChatFormat.swift
//  college-ios-app
//

import Foundation

nonisolated enum ChatFormat {

    static func time(_ date: Date) -> String {
        let parts = ScheduleCalendar.calendar.dateComponents([.hour, .minute], from: date)
        return ScheduleFormat.time((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    static func day(_ date: Date, now: Date) -> String {
        let calendar = ScheduleCalendar.calendar
        if calendar.isDate(date, inSameDayAs: now) { return "Сегодня" }
        if calendar.isDate(date, inSameDayAs: ScheduleCalendar.adding(days: -1, to: now)) { return "Вчера" }
        guard !calendar.isDate(date, equalTo: now, toGranularity: .year) else {
            return ScheduleFormat.dayMonth(date)
        }
        return "\(ScheduleFormat.dayMonth(date)) \(calendar.component(.year, from: date))"
    }

    static func listTime(_ date: Date, now: Date) -> String {
        let calendar = ScheduleCalendar.calendar
        if calendar.isDate(date, inSameDayAs: now) { return time(date) }
        if calendar.isDate(date, inSameDayAs: ScheduleCalendar.adding(days: -1, to: now)) { return "Вчера" }
        if date >= ScheduleCalendar.adding(days: -6, to: ScheduleCalendar.day(of: now)) {
            return ScheduleFormat.weekdayShort(date)
        }
        let parts = calendar.dateComponents([.day, .month, .year], from: date)
        return String(format: "%02d.%02d.%02d", parts.day ?? 0, parts.month ?? 0, (parts.year ?? 0) % 100)
    }

    static func shortName(_ name: String) -> String {
        name.split(separator: " ").prefix(2).joined(separator: " ")
    }

    static func snippet(_ message: ChatMessage) -> String {
        let text = message.content.split(whereSeparator: \.isNewline).joined(separator: " ")
        if !text.isEmpty || message.attachments.isEmpty { return text }
        return "Вложение"
    }
}

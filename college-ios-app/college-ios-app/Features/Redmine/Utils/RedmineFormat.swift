//
//  RedmineFormat.swift
//  college-ios-app
//

import Foundation

nonisolated enum RedmineTone: Equatable, Sendable {
    case idle
    case working
    case review
    case done
    case closed
}

nonisolated enum RedmineFormat {

    static let subjectLimit = 255
    static let textLimit = 65_535

    private static let doneWords = ["done", "готов", "выполн", "решен", "решён"]
    private static let reviewWords = ["review", "провер", "discussion", "обсужд"]
    private static let workingWords = ["progress", "работ", "correction", "исправ", "feedback", "обратн"]
    private static let closedWords = ["archive", "архив", "закрыт", "closed", "отклон", "rejected", "frozen", "заморож"]

    static func length(_ text: String) -> Int {
        text.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count
    }

    static func tone(of status: RedmineStatus) -> RedmineTone {
        guard !status.isClosed else { return .closed }
        let name = status.name.lowercased()
        func has(_ words: [String]) -> Bool { words.contains { name.contains($0) } }

        if has(doneWords) { return .done }
        if has(reviewWords) { return .review }
        if has(workingWords) { return .working }
        if has(closedWords) { return .closed }
        return .idle
    }

    static func isOverdue(_ issue: RedmineIssue, today: Date) -> Bool {
        guard let due = issue.dueDate, due < today else { return false }
        let tone = tone(of: issue.status)
        return tone == .idle || tone == .working
    }

    static func due(_ date: Date, today: Date) -> String {
        let calendar = ScheduleCalendar.calendar
        let days = calendar.dateComponents([.day], from: today, to: ScheduleCalendar.day(of: date)).day ?? 0
        switch days {
        case 0: return "Сегодня"
        case 1: return "Завтра"
        case -1: return "Вчера"
        default: return day(date, today: today)
        }
    }

    static func timestamp(_ date: Date, now: Date) -> String {
        let today = ScheduleCalendar.day(of: now)
        let time = ScheduleFormat.time(ScheduleCalendar.minutes(of: date))
        let days = ScheduleCalendar.calendar.dateComponents([.day], from: today, to: ScheduleCalendar.day(of: date)).day
        switch days {
        case 0: return "Сегодня, \(time)"
        case -1: return "Вчера, \(time)"
        default: return "\(day(date, today: today)), \(time)"
        }
    }

    static func size(_ bytes: Int) -> String {
        Int64(bytes).formatted(.byteCount(style: .file).locale(ScheduleCalendar.locale))
    }

    static func issuesCount(_ count: Int) -> String {
        let word: String
        switch (count % 100, count % 10) {
        case (11...14, _): word = "задач"
        case (_, 1): word = "задача"
        case (_, 2...4): word = "задачи"
        default: word = "задач"
        }
        return "\(count) \(word)"
    }

    static func notApplied(_ fields: [String], sent: Set<String>) -> String? {
        guard !fields.isEmpty else { return nil }
        let names = fields.map(field).joined(separator: ", ")
        let rest = sent.subtracting(fields).isEmpty ? "" : " Остальное сохранено."
        return "Redmine не применил: \(names).\(rest)"
    }

    static func fields(of change: IssueChange) -> Set<String> {
        var fields: Set<String> = []
        if change.statusID != nil { fields.insert("status_id") }
        if change.description != nil { fields.insert("description") }
        if change.assigneeID != nil { fields.insert("assigned_to_id") }
        if length(change.notes ?? "") > 0 { fields.insert("notes") }
        return fields
    }

    static func field(_ name: String) -> String {
        switch name {
        case "status_id": "статус"
        case "description": "описание"
        case "assigned_to_id": "исполнитель"
        case "notes": "комментарий"
        default: name
        }
    }

    private static func day(_ date: Date, today: Date) -> String {
        let calendar = ScheduleCalendar.calendar
        guard !calendar.isDate(date, equalTo: today, toGranularity: .year) else {
            return ScheduleFormat.dayMonth(date)
        }
        return "\(ScheduleFormat.dayMonth(date)) \(calendar.component(.year, from: date))"
    }
}

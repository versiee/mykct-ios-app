//
//  ChatFormat.swift
//  college-ios-app
//

import Foundation

nonisolated enum ChatFormat {

    nonisolated(unsafe) private static let detector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.link.rawValue
    )

    static func links(in text: String) -> [(range: Range<String.Index>, url: URL)] {
        guard let detector else { return [] }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let url = match.url, let range = Range(match.range, in: text) else { return nil }
            return (range, url)
        }
    }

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

    static func length(_ text: String) -> Int {
        text.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count
    }

    static func prefix(_ text: String, scalars limit: Int) -> String {
        var result = ""
        var count = 0
        for character in text {
            count += character.unicodeScalars.count
            guard count <= limit else { break }
            result.append(character)
        }
        return result
    }

    static func shortName(_ name: String) -> String {
        name.split(separator: " ").prefix(2).joined(separator: " ")
    }

    static func snippet(_ message: ChatMessage) -> String {
        let text = message.content.split(whereSeparator: \.isNewline).joined(separator: " ")
        guard text.isEmpty, let first = message.attachments.first else { return text }
        return label(of: first.kind)
    }

    static func label(of kind: ChatAttachmentKind) -> String {
        switch kind {
        case .image: "Фото"
        case .video: "Видео"
        case .file: "Файл"
        }
    }

    static func spoken(_ media: BubbleMedia) -> String {
        switch media.kind {
        case .image:
            return "Фото"
        case .video:
            return media.durationMs.map { "Видео, \(duration(milliseconds: $0))" } ?? "Видео"
        case .file:
            return "Файл \(media.name), \(size(media.size))"
        }
    }

    static func size(_ bytes: Int) -> String {
        let megabytes = Double(bytes) / 1_048_576
        if megabytes >= 1 {
            return megabytes.formatted(.number.precision(.fractionLength(1)).locale(ScheduleCalendar.locale)) + " МБ"
        }
        return "\(max(bytes / 1024, 1)) КБ"
    }

    static func duration(milliseconds: Int) -> String {
        let seconds = milliseconds / 1000
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

//
//  RedmineFormatTests.swift
//  college-ios-appTests
//

import Foundation
import Testing
@testable import college_ios_app

private func day(_ value: String) -> Date {
    ScheduleParsing.date(from: value)!
}

@Suite("Форматирование задач Redmine")
struct RedmineFormatTests {

    @Test(
        "Статусы Redmine колледжа красятся по смыслу, закрытый - всегда приглушённо",
        arguments: [
            ("ToDo", false, RedmineTone.idle),
            ("InProgress", false, .working),
            ("Discussion", false, .review),
            ("Review", false, .review),
            ("Frozen", false, .closed),
            ("Correction", false, .working),
            ("Done", false, .done),
            ("Archive", true, .closed),
            ("Новая", false, .idle),
            ("Готово", true, .closed),
        ]
    )
    func tone(name: String, isClosed: Bool, expected: RedmineTone) {
        #expect(RedmineFormat.tone(of: RedmineStatus(id: 1, name: name, isClosed: isClosed)) == expected)
    }

    @Test("Счётчик задач склоняется")
    func issuesCount() {
        #expect(RedmineFormat.issuesCount(1) == "1 задача")
        #expect(RedmineFormat.issuesCount(3) == "3 задачи")
        #expect(RedmineFormat.issuesCount(11) == "11 задач")
        #expect(RedmineFormat.issuesCount(24) == "24 задачи")
        #expect(RedmineFormat.issuesCount(0) == "0 задач")
    }

    @Test("Неприменённые поля по-русски, «Остальное сохранено» - только если было что-то ещё")
    func notApplied() {
        #expect(RedmineFormat.notApplied([], sent: ["notes"]) == nil)
        #expect(RedmineFormat.notApplied(["status_id", "notes"], sent: ["status_id", "notes", "description"])
            == "Redmine не применил: статус, комментарий. Остальное сохранено.")
        #expect(RedmineFormat.notApplied(["notes"], sent: ["notes"]) == "Redmine не применил: комментарий.")
        #expect(RedmineFormat.fields(of: IssueChange(statusID: 3, notes: "  ")) == ["status_id"])
        #expect(RedmineFormat.fields(of: IssueChange(assigneeID: 0, notes: "Ок")) == ["assigned_to_id", "notes"])
    }

    @Test("Время комментария: сегодня, вчера, дата и год для другого года")
    func timestamp() {
        let now = ScheduleCalendar.date(day("2026-11-05"), atMinutes: 15 * 60)
        func at(_ value: String, _ minutes: Int) -> Date {
            ScheduleCalendar.date(day(value), atMinutes: minutes)
        }

        #expect(RedmineFormat.timestamp(at("2026-11-05", 9 * 60 + 5), now: now) == "Сегодня, 9:05")
        #expect(RedmineFormat.timestamp(at("2026-11-04", 23 * 60 + 59), now: now) == "Вчера, 23:59")
        #expect(RedmineFormat.timestamp(at("2026-10-30", 15 * 60 + 21), now: now) == "30 октября, 15:21")
        #expect(RedmineFormat.timestamp(at("2025-12-31", 10 * 60), now: now) == "31 декабря 2025, 10:00")
    }

    @Test("Размер файла по-русски")
    func size() {
        #expect(RedmineFormat.size(512) == "512 байт")
        #expect(RedmineFormat.size(734_003) == "734 кБ")
        #expect(RedmineFormat.size(2_480_133) == "2,5 МБ")
    }

    @Test("Срок: сегодня, завтра, вчера, дата и год для другого года")
    func due() {
        let today = day("2026-11-05")

        #expect(RedmineFormat.due(day("2026-11-05"), today: today) == "Сегодня")
        #expect(RedmineFormat.due(day("2026-11-06"), today: today) == "Завтра")
        #expect(RedmineFormat.due(day("2026-11-04"), today: today) == "Вчера")
        #expect(RedmineFormat.due(day("2026-12-31"), today: today) == "31 декабря")
        #expect(RedmineFormat.due(day("2027-01-10"), today: today) == "10 января 2027")
    }
}

//
//  PushPayloadTests.swift
//  college-ios-appTests
//

import Foundation
import Testing
@testable import college_ios_app

@Suite("Разбор пуша")
struct PushPayloadTests {

    private func day(_ value: String) -> Date {
        ScheduleParsing.date(from: value)!
    }

    @Test("Уведомление о публикации превращается в маршрут недели")
    func publishedRoute() {
        let route = PushPayload.route(from: [
            "type": "schedule_published",
            "week_start": "2026-09-21"
        ])

        #expect(route == .week(day("2026-09-21")))
    }

    @Test("Дата недели приводится к понедельнику")
    func weekStartNormalized() {
        let route = PushPayload.route(from: [
            "type": "schedule_changed",
            "week_start": "2026-09-24"
        ])

        #expect(route == .week(day("2026-09-21")))
    }

    @Test("Неизвестный тип уведомления маршрута не даёт")
    func unknownKind() {
        let route = PushPayload.route(from: [
            "type": "lesson_reminder",
            "week_start": "2026-09-21"
        ])

        #expect(route == nil)
    }

    @Test("Дата не в формате бэкенда маршрута не даёт")
    func brokenDate() {
        let route = PushPayload.route(from: [
            "type": "schedule_changed",
            "week_start": "21.09.2026"
        ])

        #expect(route == nil)
    }

    @Test("Уведомление без данных маршрута не даёт")
    func emptyPayload() {
        #expect(PushPayload.route(from: ["aps": ["alert": "Расписание"]]) == nil)
    }

    @Test("Сообщение в чате ведёт в чат")
    func chatRoute() {
        let payload: [AnyHashable: Any] = [
            "type": "chat_message",
            "chat_id": "C2AF3778-DBAF-47E2-A1EC-7014983635CF",
            "seq": "5",
        ]

        #expect(PushPayload.route(from: payload) == .chat("c2af3778-dbaf-47e2-a1ec-7014983635cf"))
        #expect(PushPayload.route(from: payload.merging(["aps": ["alert": ["title": "ИТ24-11", "body": "Анна: Привет"]]]) { $1 })
            == .chat("c2af3778-dbaf-47e2-a1ec-7014983635cf", title: "ИТ24-11"))
        #expect(PushPayload.chatID(of: payload) == "c2af3778-dbaf-47e2-a1ec-7014983635cf")
        #expect(PushPayload.route(from: ["type": "chat_message"]) == nil)
    }

    @Test("Задача Redmine ведёт в карточку: issue_id строкой превращается в число")
    func redmineIssueRoute() {
        let payload: [AnyHashable: Any] = [
            "type": "redmine_issue",
            "issue_id": "9962",
            "event": "comment",
            "aps": ["alert": ["title": "#9962 Загрузить сайт на GitHub", "body": "Иванов Иван: Готово"]],
        ]

        #expect(PushPayload.route(from: payload) == .issue(9962))
        #expect(PushPayload.issueID(of: payload) == 9962)
        #expect(PushPayload.chatID(of: payload) == nil)
        #expect(PushPayload.issueThread(9962) == "redmine:9962")
    }

    @Test("Задача без номера или с номером не числом маршрута не даёт")
    func brokenRedmineIssue() {
        #expect(PushPayload.route(from: ["type": "redmine_issue"]) == nil)
        #expect(PushPayload.route(from: ["type": "redmine_issue", "issue_id": "abc"]) == nil)
        #expect(PushPayload.route(from: ["type": "redmine_issue", "issue_id": "0"]) == nil)
        #expect(PushPayload.route(from: ["type": "redmine_issue", "issue_id": 9962]) == nil)
    }
}

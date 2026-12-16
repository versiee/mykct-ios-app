//
//  RedmineParsingTests.swift
//  college-ios-appTests
//

import Foundation
import Testing
@testable import college_ios_app

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

private func day(_ value: String) -> Date {
    ScheduleParsing.date(from: value)!
}

@Suite("Разбор ответов Redmine")
struct RedmineParsingTests {

    private let card = #"""
        {
          "id": 9962,
          "project": {"id": 593, "name": "Учебный проект"},
          "tracker": {"id": 1, "name": "Main"},
          "status": {"id": 3, "name": "Review", "is_closed": false},
          "priority": {"id": 6, "name": "Средний"},
          "subject": "Загрузить сайт на GitHub",
          "author": {"id": 479, "name": "Иванов Иван"},
          "assigned_to": {"id": 479, "name": "Иванов Иван"},
          "start_date": "2026-10-29",
          "due_date": "2026-10-31",
          "overdue": true,
          "done_ratio": 100,
          "created_at": "2026-10-29T16:46:13Z",
          "updated_at": "2026-11-05T05:17:50Z",
          "description": "Текст описания",
          "web_url": "https://pm.students.it-college.ru/issues/9962",
          "allowed_statuses": [
            {"id": 1, "name": "ToDo", "is_closed": false},
            {"id": 5, "name": "Done", "is_closed": false},
            {"id": 6, "name": "Archive", "is_closed": true}
          ],
          "attachments": [
            {"id": 101, "name": "report.pdf", "size": 12345, "content_type": "application/pdf",
             "author": {"id": 479, "name": "Иванов Иван"}, "created_at": "2026-10-30T15:21:51Z"}
          ],
          "comments": [
            {"id": 55603, "user": {"id": 479, "name": "Иванов Иван"}, "notes": "Проверил переходы",
             "private": false, "status_change": {"from": "ToDo", "to": "Review"},
             "created_at": "2026-10-30T15:21:51Z"}
          ]
        }
        """#

    @Test("Карточка задачи со всеми полями из контракта")
    func fullCard() throws {
        let details = try #require(RedmineParsing.details(from: decode(RedmineIssueDTO.self, card)))
        let issue = details.issue

        #expect(issue.id == 9962)
        #expect(issue.project == RedmineRef(id: 593, name: "Учебный проект"))
        #expect(issue.tracker.name == "Main")
        #expect(issue.status == RedmineStatus(id: 3, name: "Review", isClosed: false))
        #expect(issue.priority.name == "Средний")
        #expect(issue.subject == "Загрузить сайт на GitHub")
        #expect(issue.author.id == 479)
        #expect(issue.assignee?.name == "Иванов Иван")
        #expect(issue.startDate == day("2026-10-29"))
        #expect(issue.dueDate == day("2026-10-31"))
        #expect(issue.isOverdue)
        #expect(issue.doneRatio == 100)
        #expect(issue.createdAt == Date(timeIntervalSince1970: 1_793_292_373))
        #expect(issue.updatedAt == Date(timeIntervalSince1970: 1_793_855_870))

        #expect(details.description == "Текст описания")
        #expect(details.webURL?.absoluteString == "https://pm.students.it-college.ru/issues/9962")
        #expect(details.allowedStatuses.map(\.name) == ["ToDo", "Done", "Archive"])
        #expect(details.attachments.first?.size == 12_345)
        #expect(details.attachments.first?.contentType == "application/pdf")

        let comment = try #require(details.comments.first)
        #expect(comment.notes == "Проверил переходы")
        #expect(comment.statusChange == RedmineStatusChange(from: "ToDo", to: "Review"))
        #expect(comment.isPrivate == false)
        #expect(comment.createdAt == Date(timeIntervalSince1970: 1_793_373_711))
    }

    @Test("null в исполнителе, датах, описании и смене статуса не роняет разбор")
    func nulls() throws {
        let dto = try decode(RedmineIssueDTO.self, #"""
            {"id": 7, "project": {"id": 1, "name": "П"}, "status": {"id": 1, "name": "ToDo"},
             "subject": "Тема", "assigned_to": null, "start_date": null, "due_date": null,
             "description": null, "web_url": null, "allowed_statuses": null, "attachments": null,
             "comments": [
               {"id": 1, "user": {"id": 2, "name": "А"}, "notes": "Текст", "status_change": null},
               {"id": 2, "user": null, "notes": "", "status_change": {"from": "ToDo", "to": "Done"}}
             ]}
            """#)
        let details = try #require(RedmineParsing.details(from: dto))

        #expect(details.issue.assignee == nil)
        #expect(details.issue.startDate == nil)
        #expect(details.issue.dueDate == nil)
        #expect(details.issue.isOverdue == false)
        #expect(details.issue.createdAt == nil)
        #expect(details.issue.tracker == RedmineRef(id: 0, name: ""))
        #expect(details.description == "")
        #expect(details.webURL == nil)
        #expect(details.allowedStatuses.isEmpty)
        #expect(details.attachments.isEmpty)
        #expect(details.comments.map(\.statusChange) == [nil, RedmineStatusChange(from: "ToDo", to: "Done")])
        #expect(details.comments[1].user == nil)
    }

    @Test("Пустые записи истории, задачи без id и ссылки не на веб отбрасываются")
    func brokenParts() throws {
        let dto = try decode(RedmineIssueDTO.self, #"""
            {"id": 7, "web_url": "javascript:alert(1)", "done_ratio": 140,
             "comments": [{"id": 3, "notes": ""}, {"notes": "без id"}],
             "attachments": [{"name": "без id"}],
             "allowed_statuses": [{"id": 0, "name": "Пусто"}, {"id": 2, "name": "In Progress"}]}
            """#)
        let details = try #require(RedmineParsing.details(from: dto))

        #expect(details.webURL == nil)
        #expect(details.issue.doneRatio == 100)
        #expect(details.comments.isEmpty)
        #expect(details.attachments.isEmpty)
        #expect(details.allowedStatuses.map(\.id) == [2])
        #expect(RedmineParsing.details(from: try decode(RedmineIssueDTO.self, #"{"subject": "x"}"#)) == nil)
    }

    @Test("Страница списка: задачи без id выпадают, has_more и total как есть")
    func page() throws {
        let dto = try decode(RedmineIssueListDTO.self, #"""
            {"issues": [{"id": 2, "subject": "a"}, {"subject": "без id"}, {"id": 1, "subject": "b"}],
             "total": 42, "has_more": true}
            """#)
        let page = RedmineParsing.page(from: dto)

        #expect(page.issues.map(\.id) == [2, 1])
        #expect(page.total == 42)
        #expect(page.hasMore)
        #expect(RedmineParsing.page(from: try decode(RedmineIssueListDTO.self, "{}")).issues.isEmpty)
    }

    @Test("Ответ PATCH: карточка и неприменённые поля, без перечитанной задачи - не ошибка")
    func update() throws {
        let dto = try decode(RedmineIssueUpdateDTO.self, #"""
            {"issue": {"id": 9962, "subject": "a"}, "not_applied": ["status_id", "notes"]}
            """#)
        let saved = try decode(RedmineIssueUpdateDTO.self, #"{"issue": null, "not_applied": []}"#)

        #expect(RedmineParsing.update(from: dto).notApplied == ["status_id", "notes"])
        #expect(RedmineParsing.update(from: dto).details?.issue.id == 9962)
        #expect(RedmineParsing.update(from: saved) == IssueUpdate(details: nil, notApplied: []))
    }

    @Test("Аккаунт, проекты и проект с трекерами и участниками")
    func accountAndProjects() throws {
        let linked = try decode(RedmineAccountDTO.self, #"{"linked": true, "redmine_user": {"id": 282, "name": "Иванов Иван"}}"#)
        let unlinked = try decode(RedmineAccountDTO.self, #"{"linked": false, "redmine_user": null}"#)
        #expect(RedmineParsing.account(from: linked) == RedmineAccount(isLinked: true, user: RedmineRef(id: 282, name: "Иванов Иван")))
        #expect(RedmineParsing.account(from: unlinked) == RedmineAccount(isLinked: false, user: nil))

        let list = try decode(RedmineProjectListDTO.self, #"{"projects": [{"id": 593, "name": "Учебный проект"}, {"name": "x"}]}"#)
        #expect(RedmineParsing.projects(from: list) == [RedmineRef(id: 593, name: "Учебный проект")])

        let project = try #require(RedmineParsing.project(from: try decode(RedmineProjectDTO.self, #"""
            {"id": 593, "name": "Учебный проект", "trackers": [{"id": 1, "name": "Main"}],
             "members": [{"id": 479, "name": "Иванов Иван"}, {"id": 0, "name": "Группа"}]}
            """#)))
        #expect(project.trackers == [RedmineRef(id: 1, name: "Main")])
        #expect(project.members == [RedmineRef(id: 479, name: "Иванов Иван")])
    }

    @Test("Запросы: пустое не уходит, комментарий и тема обрезаются, срок - днём")
    func requests() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys

        let create = RedmineParsing.createRequest(from: IssueDraft(
            projectID: 593,
            trackerID: nil,
            subject: "  Сверстать главную \n",
            description: "   ",
            assigneeID: 479,
            dueDate: day("2026-11-20")
        ))
        #expect(String(decoding: try encoder.encode(create), as: UTF8.self)
            == #"{"assigned_to_id":479,"due_date":"2026-11-20","project_id":593,"subject":"Сверстать главную"}"#)

        let status = RedmineParsing.updateRequest(from: IssueChange(statusID: 3, notes: "  Готово, проверьте "))
        #expect(String(decoding: try encoder.encode(status), as: UTF8.self)
            == #"{"notes":"Готово, проверьте","status_id":3}"#)

        let unassign = RedmineParsing.updateRequest(from: IssueChange(assigneeID: IssueChange.unassigned, notes: " "))
        #expect(String(decoding: try encoder.encode(unassign), as: UTF8.self) == #"{"assigned_to_id":0}"#)

        let clear = RedmineParsing.updateRequest(from: IssueChange(description: ""))
        #expect(String(decoding: try encoder.encode(clear), as: UTF8.self) == #"{"description":""}"#)
    }
}

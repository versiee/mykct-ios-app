//
//  IssueViewModelTests.swift
//  college-ios-appTests
//

import Foundation
import Testing
@testable import college_ios_app

private let todo = RedmineStatus(id: 1, name: "ToDo", isClosed: false)
private let review = RedmineStatus(id: 3, name: "Review", isClosed: false)
private let me = RedmineRef(id: 479, name: "Иванов Иван")
private let teacher = RedmineRef(id: 12, name: "Преподаватель")

private func card(status: RedmineStatus = todo, comments: [RedmineComment] = []) -> RedmineIssueDetails {
    RedmineIssueDetails(
        issue: RedmineIssue(
            id: 9962,
            project: RedmineRef(id: 593, name: "Учебный проект"),
            tracker: RedmineRef(id: 1, name: "Main"),
            status: status,
            priority: RedmineRef(id: 6, name: "Средний"),
            subject: "Загрузить сайт на GitHub",
            author: teacher,
            assignee: me,
            doneRatio: 0
        ),
        description: "Старое описание",
        webURL: nil,
        allowedStatuses: [todo, review],
        attachments: [],
        comments: comments
    )
}

private actor FakeIssues: RedmineRepositoryProtocol {
    private var current = card()
    private var notApplied: [String] = []
    private var dropsIssue = false
    private var failure: APIError?
    private var failureSaves = false
    private var loadFailure: APIError?
    private(set) var changes: [IssueChange] = []
    private(set) var loads = 0

    func configure(
        notApplied: [String] = [],
        dropsIssue: Bool = false,
        failure: APIError? = nil,
        failureSaves: Bool = false,
        loadFailure: APIError? = nil
    ) {
        self.notApplied = notApplied
        self.dropsIssue = dropsIssue
        self.failure = failure
        self.failureSaves = failureSaves
        self.loadFailure = loadFailure
    }

    func setDescription(_ description: String) {
        current.description = description
    }

    func link(password: String) async throws -> RedmineAccount { RedmineAccount(isLinked: true, user: me) }
    func unlink() async throws {}
    func projects() async throws -> [RedmineRef] { [] }

    func project(id: Int) async throws -> RedmineProject {
        RedmineProject(id: id, name: "Учебный проект", trackers: [], members: [me, teacher])
    }

    func issues(scope: IssueScope, status: IssueStatusFilter, offset: Int, limit: Int) async throws -> RedmineIssuePage {
        RedmineIssuePage(issues: [], total: 0, hasMore: false)
    }

    func issue(id: Int) async throws -> RedmineIssueDetails {
        loads += 1
        if let loadFailure { throw loadFailure }
        return current
    }

    func create(_ draft: IssueDraft) async throws -> RedmineIssueDetails { current }

    func update(id: Int, change: IssueChange) async throws -> IssueUpdate {
        changes.append(change)
        if let failure, !failureSaves { throw failure }
        if let statusID = change.statusID, !notApplied.contains("status_id") {
            current.issue.status = [todo, review].first { $0.id == statusID } ?? current.issue.status
        }
        if let description = change.description { current.description = description }
        if let assigneeID = change.assigneeID {
            current.issue.assignee = [me, teacher].first { $0.id == assigneeID }
        }
        if let notes = change.notes {
            current.comments.append(RedmineComment(
                id: current.comments.count + 1,
                user: me,
                notes: notes,
                isPrivate: false,
                statusChange: nil,
                createdAt: nil
            ))
        }
        if let failure { throw failure }
        return IssueUpdate(details: dropsIssue ? nil : current, notApplied: notApplied)
    }
}

@MainActor
private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<400 where !condition() {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@MainActor
private func opened(_ repository: FakeIssues, onChange: @escaping (RedmineIssue) -> Void = { _ in }) async -> IssueViewModel {
    let viewModel = IssueViewModel(issueID: 9962, repository: repository, onChange: onChange)
    viewModel.appear()
    await eventually { viewModel.state.details != nil }
    return viewModel
}

@Suite("Карточка задачи Redmine")
@MainActor
struct IssueViewModelTests {
#if DEBUG
    @Test("В демо-задаче доступны Done и Archive, архивирование закрывает задачу")
    func demoCompletionAndArchive() async throws {
        let repository = MockRedmineRepository(delay: .zero, isLinked: true) { nil }
        let initial = try await repository.issue(id: 9930)
        #expect(initial.allowedStatuses.contains { $0.name == "Done" })
        #expect(initial.allowedStatuses.contains { $0.name == "Archive" })

        _ = try await repository.update(id: 9930, change: IssueChange(statusID: 5))
        let done = try await repository.issue(id: 9930)
        #expect(done.issue.status.name == "Done")
        #expect(!done.issue.status.isClosed)
        #expect(done.allowedStatuses.contains { $0.name == "Archive" })

        _ = try await repository.update(id: 9930, change: IssueChange(statusID: 6))
        let archived = try await repository.issue(id: 9930)
        #expect(archived.issue.status.name == "Archive")
        #expect(archived.issue.status.isClosed)
        #expect(archived.allowedStatuses == [archived.issue.status])
    }
#endif


    @Test("Смена статуса с комментарием уходит одним PATCH, шит закрывается, список узнаёт новый статус")
    func statusWithComment() async {
        let repository = FakeIssues()
        var changed: [RedmineIssue] = []
        let viewModel = await opened(repository) { changed.append($0) }

        viewModel.edit(.status(review))
        viewModel.save(description: "", notes: "Готово, проверьте")
        #expect(viewModel.state.isSaving)
        await eventually { viewModel.sheet == nil }

        #expect(await repository.changes == [IssueChange(statusID: 3, notes: "Готово, проверьте")])
        #expect(viewModel.state.details?.issue.status == review)
        #expect(viewModel.state.isSaving == false)
        #expect(changed.last?.status == review)
    }

    @Test("Непринятые поля показываются после закрытия шита, а не поверх него")
    func notAppliedAfterSheet() async {
        let repository = FakeIssues()
        await repository.configure(notApplied: ["status_id"])
        let viewModel = await opened(repository)

        viewModel.edit(.status(review))
        viewModel.save(description: "", notes: "")
        await eventually { viewModel.sheet == nil }
        #expect(viewModel.state.notice == nil)

        viewModel.sheetDismissed()
        #expect(viewModel.state.notice == "Redmine не применил: статус.")
        #expect(viewModel.state.details?.issue.status == todo)
    }

    @Test("Ответ без задачи не повторяет PATCH, а перечитывает карточку")
    func reloadWhenIssueDropped() async {
        let repository = FakeIssues()
        await repository.configure(dropsIssue: true)
        let viewModel = await opened(repository)
        #expect(await repository.loads == 1)

        viewModel.comment = "Проверил переходы"
        viewModel.sendComment()
        await eventually { viewModel.comment.isEmpty }
        await eventually { viewModel.state.details?.comments.count == 1 }

        #expect(await repository.changes.count == 1)
        #expect(await repository.loads == 2)
        #expect(viewModel.state.notice == nil)
    }

    @Test("Ошибка отправки комментария оставляет текст и показывает причину")
    func commentFailure() async {
        let repository = FakeIssues()
        await repository.configure(failure: APIError.rateLimited(message: "Слишком часто", retryAfter: 3))
        let viewModel = await opened(repository)

        viewModel.comment = "  Поправил  "
        viewModel.sendComment()
        await eventually { viewModel.state.notice != nil }

        #expect(viewModel.comment == "  Поправил  ")
        #expect(viewModel.state.notice == "Слишком часто")
        #expect(viewModel.state.isSending == false)

        viewModel.comment = "   "
        #expect(viewModel.canSendComment == false)
    }

    @Test("Неизменённое описание не отправляется, уходит только комментарий")
    func descriptionUnchanged() async {
        let repository = FakeIssues()
        let viewModel = await opened(repository)

        viewModel.edit(.description)
        viewModel.save(description: "Старое описание", notes: "Только комментарий")
        await eventually { viewModel.sheet == nil }
        viewModel.edit(.description)
        viewModel.save(description: "", notes: "")
        await eventually { viewModel.sheet == nil }

        #expect(await repository.changes == [
            IssueChange(notes: "Только комментарий"),
            IssueChange(description: "", notes: ""),
        ])
        #expect(viewModel.state.details?.description == "")
    }

    @Test("Исполнитель из участников проекта уходит с комментарием одним PATCH, ноль снимает его")
    func assignee() async {
        let repository = FakeIssues()
        let viewModel = await opened(repository)

        viewModel.edit(.assignee)
        await eventually { viewModel.state.members != nil }
        #expect(viewModel.state.members == [me, teacher])

        viewModel.assign(teacher.id, notes: "Передаю на проверку")
        #expect(viewModel.state.isSaving)
        await eventually { viewModel.sheet == nil }
        #expect(viewModel.state.details?.issue.assignee == teacher)

        viewModel.edit(.assignee)
        viewModel.assign(teacher.id, notes: "")
        #expect(viewModel.sheet == nil)

        viewModel.edit(.assignee)
        viewModel.assign(IssueChange.unassigned, notes: "")
        await eventually { viewModel.sheet == nil }
        #expect(viewModel.state.details?.issue.assignee == nil)
        #expect(await repository.changes == [
            IssueChange(assigneeID: 12, notes: "Передаю на проверку"),
            IssueChange(assigneeID: 0, notes: ""),
        ])
    }

    @Test("Не перечиталась после сохранения - сообщение видно, PATCH не повторяется")
    func reloadFailureIsVisible() async {
        let repository = FakeIssues()
        let viewModel = await opened(repository)
        await repository.configure(dropsIssue: true, loadFailure: RedmineMocks.unavailable)

        viewModel.comment = "Проверил переходы"
        viewModel.sendComment()
        await eventually { viewModel.state.error != nil }

        #expect(viewModel.state.error?.hasPrefix("Изменения сохранены, но обновить карточку не удалось") == true)
        #expect(viewModel.state.details != nil)
        #expect(viewModel.comment.isEmpty)
        #expect(await repository.changes.count == 1)
    }

    @Test("Комментарий при 503: дошёл - поле очищается молча, не дошёл - предупреждение и текст на месте")
    func uncertainComment() async {
        let saved = FakeIssues()
        let savedCard = await opened(saved)
        await saved.configure(failure: RedmineMocks.unavailable, failureSaves: true)
        savedCard.comment = "Готово"
        savedCard.sendComment()
        await eventually { savedCard.comment.isEmpty }
        #expect(savedCard.state.notice == nil)
        #expect(savedCard.state.details?.comments.map(\.notes) == ["Готово"])
        #expect(await saved.changes.count == 1)

        let lost = FakeIssues()
        let lostCard = await opened(lost)
        await lost.configure(failure: APIError.server(code: 502))
        lostCard.comment = "Готово"
        lostCard.sendComment()
        await eventually { lostCard.state.notice != nil }
        #expect(lostCard.comment == "Готово")
        #expect(lostCard.state.notice?.contains("комментарий мог сохраниться") == true)
        #expect(await lost.loads == 2)
    }

    @Test("Смена статуса при 503 оставляет шит с предупреждением и перечитывает карточку")
    func uncertainSheetSave() async {
        let repository = FakeIssues()
        let viewModel = await opened(repository)
        await repository.configure(failure: RedmineMocks.unavailable)

        viewModel.edit(.status(review))
        viewModel.save(description: "", notes: "Готово")
        await eventually { viewModel.state.saveError != nil }

        #expect(viewModel.sheet == .status(review))
        #expect(viewModel.state.saveError?.hasPrefix("Изменения могли сохраниться") == true)
        var loads = await repository.loads
        for _ in 0..<200 where loads < 2 {
            try? await Task.sleep(for: .milliseconds(5))
            loads = await repository.loads
        }
        #expect(loads == 2)
    }

    @Test("Описание сравнивается с текстом на момент открытия шита, а не с перечитанным")
    func descriptionBase() async {
        let repository = FakeIssues()
        let viewModel = await opened(repository)

        viewModel.edit(.description)
        await repository.setDescription("Правка преподавателя")
        await viewModel.load().value
        #expect(viewModel.state.details?.description == "Правка преподавателя")
        #expect(viewModel.descriptionBase == "Старое описание")

        viewModel.save(description: "Старое описание", notes: "Только комментарий")
        await eventually { viewModel.sheet == nil }
        #expect(await repository.changes == [IssueChange(notes: "Только комментарий")])
    }

    @Test("Ответ на комментарий не закрывает шит, открытый во время отправки")
    func commentKeepsSheet() async {
        let repository = FakeIssues()
        let viewModel = await opened(repository)

        viewModel.comment = "Готово"
        viewModel.sendComment()
        viewModel.edit(.status(review))
        await eventually { viewModel.comment.isEmpty }

        #expect(viewModel.sheet == .status(review))
        #expect(viewModel.state.details?.comments.count == 1)
    }

    @Test("Не принятый Redmine комментарий остаётся в поле, без «Остальное сохранено»")
    func notesNotApplied() async {
        let repository = FakeIssues()
        let viewModel = await opened(repository)
        await repository.configure(notApplied: ["notes"])

        viewModel.comment = "Мой длинный текст"
        viewModel.sendComment()
        await eventually { viewModel.state.notice != nil }

        #expect(viewModel.comment == "Мой длинный текст")
        #expect(viewModel.state.notice == "Redmine не применил: комментарий.")
    }
}

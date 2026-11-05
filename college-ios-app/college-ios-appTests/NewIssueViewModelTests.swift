//
//  NewIssueViewModelTests.swift
//  college-ios-appTests
//

import Foundation
import Testing
@testable import college_ios_app

private let main = RedmineRef(id: 1, name: "Main")
private let bug = RedmineRef(id: 2, name: "Bug")
private let me = RedmineRef(id: 479, name: "Иванов Иван")

private actor FakeCreation: RedmineRepositoryProtocol {
    private let projectList: [RedmineRef]
    private var failure: APIError?
    private var gate: CheckedContinuation<Void, Never>?
    private(set) var drafts: [IssueDraft] = []
    private(set) var projectLoads: [Int] = []

    init(projects: [RedmineRef], failure: APIError? = nil) {
        projectList = projects
        self.failure = failure
    }

    func open() {
        gate?.resume()
        gate = nil
    }

    func link(password: String) async throws -> RedmineAccount { RedmineAccount(isLinked: true, user: me) }
    func unlink() async throws {}
    func projects() async throws -> [RedmineRef] { projectList }

    func project(id: Int) async throws -> RedmineProject {
        projectLoads.append(id)
        return RedmineProject(id: id, name: "Проект \(id)", trackers: [bug, main], members: [me])
    }

    func issues(scope: IssueScope, status: IssueStatusFilter, offset: Int, limit: Int) async throws -> RedmineIssuePage {
        RedmineIssuePage(issues: [], total: 0, hasMore: false)
    }

    func issue(id: Int) async throws -> RedmineIssueDetails {
        throw APIError.cancelled
    }

    func create(_ draft: IssueDraft) async throws -> RedmineIssueDetails {
        drafts.append(draft)
        await withCheckedContinuation { gate = $0 }
        if let failure { throw failure }
        return RedmineIssueDetails(
            issue: RedmineIssue(
                id: 10_001,
                project: RedmineRef(id: draft.projectID, name: ""),
                tracker: RedmineRef(id: 0, name: ""),
                status: RedmineStatus(id: 0, name: "", isClosed: false),
                priority: RedmineRef(id: 0, name: ""),
                subject: draft.subject,
                author: RedmineRef(id: 0, name: ""),
                doneRatio: 0
            ),
            description: "",
            webURL: nil,
            allowedStatuses: [],
            attachments: [],
            comments: []
        )
    }

    func update(id: Int, change: IssueChange) async throws -> IssueUpdate {
        throw APIError.cancelled
    }
}

@MainActor
private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<400 where !condition() {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@Suite("Создание задачи Redmine")
@MainActor
struct NewIssueViewModelTests {

    @Test("Единственный проект выбирается сам, трекер - первый из проекта")
    func singleProject() async {
        let repository = FakeCreation(projects: [RedmineRef(id: 593, name: "Учебный проект")])
        let viewModel = NewIssueViewModel(repository: repository)

        viewModel.appear()
        await eventually { viewModel.state.project != nil }

        #expect(viewModel.projectID == 593)
        #expect(viewModel.trackerID == bug.id)
        #expect(await repository.projectLoads == [593])
    }

    @Test("Кнопка заблокирована на время запроса, после успеха открывается созданная задача")
    func submitOnce() async throws {
        let repository = FakeCreation(projects: [RedmineRef(id: 1, name: "А"), RedmineRef(id: 2, name: "Б")])
        var created: [Int] = []
        let viewModel = NewIssueViewModel(
            repository: repository,
            now: ScheduleParsing.date(from: "2026-11-05")!,
            onCreated: { created.append($0) }
        )
        viewModel.appear()
        await eventually { viewModel.state.projects != nil }
        #expect(viewModel.projectID == nil)

        viewModel.subject = "   "
        viewModel.projectID = 2
        #expect(viewModel.canSubmit == false)
        viewModel.subject = "  Сверстать главную "
        viewModel.hasDueDate = true
        #expect(viewModel.canSubmit)

        viewModel.submit()
        viewModel.submit()
        #expect(viewModel.canSubmit == false)
        while await repository.drafts.isEmpty {
            try? await Task.sleep(for: .milliseconds(5))
        }
        await repository.open()
        await eventually { !created.isEmpty }

        #expect(created == [10_001])
        let draft = try #require(await repository.drafts.first)
        #expect(await repository.drafts.count == 1)
        #expect(draft.projectID == 2)
        #expect(draft.dueDate == ScheduleParsing.date(from: "2026-11-12"))
    }

    @Test(
        "Обрыв, 503 и 5xx предупреждают, что задача могла создаться, и перечитывают список",
        arguments: [
            APIError.url(URLError(.timedOut)),
            RedmineMocks.unavailable,
            APIError.server(code: 502),
        ]
    )
    func connectivityWarning(failure: APIError) async {
        let repository = FakeCreation(projects: [RedmineRef(id: 1, name: "А")], failure: failure)
        var uncertain = 0
        let viewModel = NewIssueViewModel(repository: repository, onUncertain: { uncertain += 1 })
        viewModel.appear()
        await eventually { viewModel.projectID == 1 }
        viewModel.subject = "Тема"

        viewModel.submit()
        while await repository.drafts.isEmpty {
            try? await Task.sleep(for: .milliseconds(5))
        }
        await repository.open()
        await eventually { viewModel.state.error != nil }

        #expect(viewModel.state.error?.contains("могла успеть создаться") == true)
        #expect(viewModel.state.isSubmitting == false)
        #expect(viewModel.canSubmit)
        #expect(uncertain == 1)
    }

    @Test("Ошибка проверки данных - обычная, без предупреждения о возможном дубле")
    func validationError() async {
        let repository = FakeCreation(
            projects: [RedmineRef(id: 1, name: "А")],
            failure: APIError.api(code: "REDMINE_VALIDATION_FAILED", message: "Исполнитель не из проекта", status: 422)
        )
        var uncertain = 0
        let viewModel = NewIssueViewModel(repository: repository, onUncertain: { uncertain += 1 })
        viewModel.appear()
        await eventually { viewModel.projectID == 1 }
        viewModel.subject = "Тема"

        viewModel.submit()
        while await repository.drafts.isEmpty {
            try? await Task.sleep(for: .milliseconds(5))
        }
        await repository.open()
        await eventually { viewModel.state.error != nil }

        #expect(viewModel.state.error == "Исполнитель не из проекта")
        #expect(uncertain == 0)
    }
}

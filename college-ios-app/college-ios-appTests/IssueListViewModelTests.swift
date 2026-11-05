//
//  IssueListViewModelTests.swift
//  college-ios-appTests
//

import Foundation
import Testing
@testable import college_ios_app

private let todo = RedmineStatus(id: 1, name: "ToDo", isClosed: false)

private func issue(_ id: Int) -> RedmineIssue {
    RedmineIssue(
        id: id,
        project: RedmineRef(id: 593, name: "Учебный проект"),
        tracker: RedmineRef(id: 1, name: "Main"),
        status: todo,
        priority: RedmineRef(id: 6, name: "Средний"),
        subject: "Задача \(id)",
        author: RedmineRef(id: 12, name: "Преподаватель"),
        assignee: RedmineRef(id: 479, name: "Иванов Иван"),
        doneRatio: 0
    )
}

private func details(_ id: Int) -> RedmineIssueDetails {
    RedmineIssueDetails(issue: issue(id), description: "", webURL: nil, allowedStatuses: [], attachments: [], comments: [])
}

private let notLinked = APIError.forbidden(code: RedmineErrors.notLinked, message: "Не привязан")

private func user(_ id: String = "i25s0001") -> User {
    User(id: id, username: id, role: "student", academicGroup: "ИТ25-11", profile: nil, subgroup: nil, englishGroup: nil)
}

private actor FakeRedmine: RedmineRepositoryProtocol {
    private var issues: [IssueScope: [RedmineIssue]]
    private var notLinkedLeft: Int
    private var failure: APIError?
    private var cardFailure: APIError?
    private(set) var requests: [String] = []
    private(set) var cardLoads: [Int] = []
    private(set) var unlinks = 0

    init(
        issues: [IssueScope: [RedmineIssue]] = [:],
        notLinkedLeft: Int = 0,
        failure: APIError? = nil,
        cardFailure: APIError? = nil
    ) {
        self.issues = issues
        self.notLinkedLeft = notLinkedLeft
        self.failure = failure
        self.cardFailure = cardFailure
    }

    func set(notLinkedLeft: Int) {
        self.notLinkedLeft = notLinkedLeft
    }

    func link(password: String) async throws -> RedmineAccount {
        guard password == "верный" else {
            throw APIError.forbidden(code: RedmineErrors.invalidCredentials, message: "Пароль не подошёл")
        }
        notLinkedLeft = 0
        return RedmineAccount(isLinked: true, user: RedmineRef(id: 479, name: "Иванов Иван"))
    }

    func unlink() async throws {
        unlinks += 1
        notLinkedLeft = .max
    }

    func projects() async throws -> [RedmineRef] { [] }

    func project(id: Int) async throws -> RedmineProject {
        RedmineProject(id: id, name: "Проект", trackers: [], members: [])
    }

    func issues(scope: IssueScope, status: IssueStatusFilter, offset: Int, limit: Int) async throws -> RedmineIssuePage {
        requests.append("\(scope.rawValue)/\(status.rawValue)/\(offset)")
        if let failure { throw failure }
        if notLinkedLeft > 0 {
            notLinkedLeft -= 1
            throw notLinked
        }
        let all = issues[scope] ?? []
        let page = Array(all.dropFirst(offset).prefix(limit))
        return RedmineIssuePage(issues: page, total: all.count, hasMore: offset + page.count < all.count)
    }

    func issue(id: Int) async throws -> RedmineIssueDetails {
        cardLoads.append(id)
        if let cardFailure { throw cardFailure }
        return details(id)
    }

    func create(_ draft: IssueDraft) async throws -> RedmineIssueDetails {
        throw APIError.cancelled
    }

    func update(id: Int, change: IssueChange) async throws -> IssueUpdate {
        throw APIError.cancelled
    }
}

@MainActor
private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<600 where !condition() {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@MainActor
private func waitUntil(_ condition: () async -> Bool) async {
    for _ in 0..<600 {
        if await condition() { return }
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@Suite("Список задач Redmine")
@MainActor
struct IssueListViewModelTests {

    @Test("Список грузится при первом показе вкладки, а не при входе")
    func lazyLoad() async {
        let repository = FakeRedmine(issues: [.assigned: [issue(1), issue(2)]])
        let viewModel = IssueListViewModel(repository: repository)

        viewModel.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await repository.requests.isEmpty)

        viewModel.appear()
        await eventually { viewModel.state.isLoaded }
        #expect(viewModel.state.issues.map(\.id) == [1, 2])
        #expect(viewModel.state.isReady)
        #expect(await repository.requests == ["assigned/open/0"])

        viewModel.appear()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await repository.requests.count == 1)
    }

    @Test("Подгрузка по has_more дописывает следующую страницу без дублей")
    func pagination() async {
        let repository = FakeRedmine(issues: [.assigned: (1...30).map(issue)])
        let viewModel = IssueListViewModel(repository: repository)
        viewModel.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        viewModel.appear()
        await eventually { viewModel.state.isLoaded }
        #expect(viewModel.state.issues.count == 25)
        #expect(viewModel.state.hasMore)

        viewModel.loadMore()
        viewModel.loadMore()
        await eventually { viewModel.state.issues.count == 30 && !viewModel.state.isLoadingMore }

        #expect(viewModel.state.issues.map(\.id) == Array(1...30))
        #expect(viewModel.state.hasMore == false)
        #expect(await repository.requests == ["assigned/open/0", "assigned/open/25"])
    }

    @Test("Смена вкладки и фильтра перезагружает список с новыми параметрами")
    func scopeAndFilter() async {
        let repository = FakeRedmine(issues: [.assigned: [issue(1)], .created: [issue(7), issue(8)]])
        let viewModel = IssueListViewModel(repository: repository)
        viewModel.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        viewModel.appear()
        await eventually { viewModel.state.isLoaded }

        viewModel.scope = .created
        #expect(viewModel.state.isLoaded == false)
        await eventually { viewModel.state.issues.map(\.id) == [7, 8] }
        viewModel.filter = .all
        await eventually { viewModel.state.isLoaded }

        #expect(await repository.requests == ["assigned/open/0", "created/open/0", "created/all/0"])
        #expect(viewModel.state.total == 2)
    }

    @Test("REDMINE_NOT_LINKED ведёт к привязке, неверный пароль - ошибка под полем, верный - список")
    func linking() async {
        let repository = FakeRedmine(issues: [.assigned: [issue(1)]], notLinkedLeft: .max)
        let viewModel = IssueListViewModel(repository: repository)
        viewModel.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        viewModel.appear()
        await eventually { !viewModel.state.isLinked }
        #expect(await repository.requests.count == 1)

        viewModel.password = "неверный"
        viewModel.link()
        await eventually { viewModel.state.linkError != nil }
        #expect(viewModel.state.linkError == "Пароль не подошёл")
        #expect(viewModel.state.isLinked == false)

        viewModel.password = "верный"
        viewModel.link()
        await eventually { viewModel.state.isReady }
        #expect(viewModel.state.issues.map(\.id) == [1])
        #expect(viewModel.password.isEmpty)
        #expect(viewModel.state.linkError == nil)
    }

    @Test("После входа паролем, в том числе с экрана приветствия, список ждёт фоновую привязку")
    func linkGraceAfterSignIn() async {
        let fresh = FakeRedmine(issues: [.assigned: [issue(1)]], notLinkedLeft: 1)
        let signedIn = IssueListViewModel(repository: fresh)
        signedIn.sync(user: user(), isBootstrapping: false, hasStoredSession: true, signedInAt: .now)
        signedIn.appear()
        await eventually { signedIn.state.isReady }
        #expect(signedIn.state.isLinked)
        #expect(await fresh.requests.count == 2)

        let restored = FakeRedmine(issues: [.assigned: [issue(1)]], notLinkedLeft: 1)
        let bootstrapped = IssueListViewModel(repository: restored)
        bootstrapped.appear()
        bootstrapped.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        await eventually { !bootstrapped.state.isLinked }
        #expect(await restored.requests.count == 1)

        let stale = FakeRedmine(issues: [.assigned: [issue(1)]], notLinkedLeft: 1)
        let late = IssueListViewModel(repository: stale)
        late.appear()
        late.sync(user: user(), isBootstrapping: false, hasStoredSession: true, signedInAt: .now - 60)
        await eventually { !late.state.isLinked }
        #expect(await stale.requests.count == 1)
    }

    @Test("Пароль из формы стирается, когда список загрузился без привязки паролем")
    func passwordClearedWhenLinkedElsewhere() async {
        let repository = FakeRedmine(issues: [.assigned: [issue(1)]], notLinkedLeft: .max)
        let viewModel = IssueListViewModel(repository: repository)
        viewModel.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        viewModel.appear()
        await eventually { !viewModel.state.isLinked }

        viewModel.password = "неверный"
        viewModel.link()
        await eventually { viewModel.state.linkError != nil }
        await repository.set(notLinkedLeft: 0)
        await viewModel.refresh()

        #expect(viewModel.state.isReady)
        #expect(viewModel.password.isEmpty)
        #expect(viewModel.state.linkError == nil)
    }

    @Test("Выход и смена пользователя стирают задачи, карточки, путь и пароль")
    func signOutClearsUserData() async {
        let viewModel = IssueListViewModel(repository: FakeRedmine(issues: [.assigned: [issue(1)]]))
        viewModel.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        viewModel.appear()
        await eventually { viewModel.state.isReady }
        viewModel.open(1)
        let card = viewModel.issue(for: 1)
        viewModel.password = "черновик"
        viewModel.startNewIssue()
        #expect(viewModel.newIssue != nil)

        viewModel.sync(user: user("i25s0002"), isBootstrapping: false, hasStoredSession: true)
        #expect(viewModel.newIssue == nil)
        #expect(viewModel.path.isEmpty)
        #expect(viewModel.password.isEmpty)
        #expect(viewModel.state.issues.isEmpty)
        #expect(viewModel.issue(for: 1) !== card)

        viewModel.open(1)
        let other = viewModel.issue(for: 1)
        viewModel.password = "черновик"
        viewModel.startNewIssue()
        viewModel.sync(user: nil, isBootstrapping: false)
        #expect(viewModel.newIssue == nil)
        #expect(viewModel.path.isEmpty)
        #expect(viewModel.password.isEmpty)
        #expect(viewModel.state.issues.isEmpty)
        #expect(viewModel.issue(for: 1) !== other)
    }

    @Test("Закрытая карточка при повторном открытии перечитывается, при смене вкладки - остаётся")
    func reopenedCardReloads() async {
        let repository = FakeRedmine(issues: [.assigned: [issue(1)]])
        let viewModel = IssueListViewModel(repository: repository)
        viewModel.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        viewModel.appear()
        await eventually { viewModel.state.isReady }

        viewModel.open(1)
        let card = viewModel.issue(for: 1)
        card.appear()
        await eventually { card.state.details != nil }
        card.disappear()
        #expect(viewModel.issue(for: 1) === card)
        card.appear()

        viewModel.path = []
        card.disappear()
        let again = viewModel.issue(for: 1)
        #expect(again !== card)
        again.appear()
        await eventually { again.state.details != nil }
        #expect(await repository.cardLoads == [1, 1])
    }

    @Test("FEATURE_DISABLED - без повтора, REDMINE_UNAVAILABLE - с повтором")
    func failures() async {
        let disabled = IssueListViewModel(repository: FakeRedmine(failure: RedmineMocks.disabled))
        disabled.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        disabled.appear()
        await eventually { disabled.state.isLoaded }
        #expect(disabled.state.isDisabled)
        #expect(disabled.state.error == "Задачи Redmine временно выключены")

        let unavailable = IssueListViewModel(repository: FakeRedmine(failure: RedmineMocks.unavailable))
        unavailable.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        unavailable.appear()
        await eventually { unavailable.state.isLoaded }
        #expect(unavailable.state.isDisabled == false)
        #expect(unavailable.state.error?.hasPrefix("Redmine колледжа сейчас не отвечает") == true)
    }

    @Test("Отключение Redmine показывает форму привязки и сбрасывает навигацию")
    func unlink() async {
        let repository = FakeRedmine(issues: [.assigned: [issue(1)]])
        let viewModel = IssueListViewModel(repository: repository)
        viewModel.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        viewModel.appear()
        await eventually { viewModel.state.isReady }
        viewModel.open(1)

        viewModel.unlink()
        await eventually { !viewModel.state.isLinked }
        #expect(viewModel.path.isEmpty)
        #expect(viewModel.state.issues.isEmpty)
        #expect(await repository.unlinks == 1)
    }

    @Test("Карточка с REDMINE_NOT_LINKED уводит список на привязку")
    func cardUnlinks() async {
        let viewModel = IssueListViewModel(
            repository: FakeRedmine(issues: [.assigned: [issue(1)]], cardFailure: notLinked)
        )
        viewModel.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        viewModel.appear()
        await eventually { viewModel.state.isReady }

        viewModel.open(1)
        let card = viewModel.issue(for: 1)
        #expect(viewModel.issue(for: 1) === card)
        card.appear()
        #expect(viewModel.visibleIssueID == 1)

        await eventually { !viewModel.state.isLinked }
        #expect(viewModel.path.isEmpty)
    }

    @Test("Напоминание о комментарии обещается только студенту с группой")
    func reminderPromise() {
        let student = IssueListViewModel(repository: FakeRedmine())
        student.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        #expect(student.issue(for: 1).remindsAboutComment)

        let teacher = IssueListViewModel(repository: FakeRedmine())
        let teacherUser = User(
            id: "t1", username: "t1", role: "teacher",
            academicGroup: nil, profile: nil, subgroup: nil, englishGroup: nil
        )
        teacher.sync(user: teacherUser, isBootstrapping: false, hasStoredSession: true)
        #expect(teacher.issue(for: 1).remindsAboutComment == false)
    }

    @Test("Push и возврат из фона перечитывают открытую карточку, список - при следующем показе")
    func pushAndResumeReload() async {
        let repository = FakeRedmine(issues: [.assigned: [issue(1), issue(2)]])
        let viewModel = IssueListViewModel(repository: repository)
        viewModel.sync(user: user(), isBootstrapping: false, hasStoredSession: true)
        viewModel.appear()
        await eventually { viewModel.state.isReady }

        viewModel.open(1)
        let card = viewModel.issue(for: 1)
        card.appear()
        await waitUntil { await repository.cardLoads.count == 1 }

        viewModel.open(1)
        await waitUntil { await repository.cardLoads.count == 2 }
        viewModel.resume()
        await waitUntil { await repository.cardLoads.count == 3 }
        viewModel.pushArrived(for: 1)
        await waitUntil { await repository.cardLoads.count == 4 }
        viewModel.pushArrived(for: 2)

        card.disappear()
        viewModel.resume()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await repository.cardLoads == [1, 1, 1, 1])

        let listLoads = await repository.requests.count
        viewModel.appear()
        await waitUntil { await repository.requests.count == listLoads + 1 }
        #expect(await repository.requests.count == listLoads + 1)
    }
}

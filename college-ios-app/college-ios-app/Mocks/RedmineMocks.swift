//
//  RedmineMocks.swift
//  college-ios-app
//

#if DEBUG
import Foundation

actor MockRedmineRepository: RedmineRepositoryProtocol {

    private let currentUser: @Sendable () async -> User?
    private let delay: Duration
    private let failure: APIError?
    private var issues: [RedmineIssueDetails]
    private var isLinked: Bool?
    private var failed: Set<String> = []

    init(
        delay: Duration = .milliseconds(350),
        now: Date = .now,
        isLinked: Bool? = nil,
        failure: APIError? = nil,
        currentUser: @escaping @Sendable () async -> User?
    ) {
        self.delay = delay
        self.failure = failure
        self.isLinked = isLinked
        self.currentUser = currentUser
        issues = RedmineMocks.issues(now: now)
    }

    func link(password: String) async throws -> RedmineAccount {
        try? await Task.sleep(for: delay * 2)
        if let failure { throw failure }
        if password.lowercased().contains("лимит") {
            throw APIError.rateLimited(message: "Слишком много попыток, подождите минуту", retryAfter: 60)
        }
        guard password.count >= 6, !password.lowercased().contains("неверный") else {
            throw RedmineMocks.invalidCredentials
        }
        isLinked = true
        return RedmineAccount(isLinked: true, user: RedmineMocks.me)
    }

    func unlink() async throws {
        try? await Task.sleep(for: delay)
        isLinked = false
    }

    func projects() async throws -> [RedmineRef] {
        try await gate()
        return RedmineMocks.projects.map { RedmineRef(id: $0.id, name: $0.name) }
    }

    func project(id: Int) async throws -> RedmineProject {
        try await gate()
        guard let project = RedmineMocks.projects.first(where: { $0.id == id }) else {
            throw RedmineMocks.projectNotFound(id)
        }
        return project
    }

    func issues(scope: IssueScope, status: IssueStatusFilter, offset: Int, limit: Int) async throws -> RedmineIssuePage {
        try await gate()
        let matching = issues
            .map(\.issue)
            .filter { RedmineMocks.matches($0, scope: scope, status: status) }
            .sorted { ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast) }
        let page = Array(matching.dropFirst(offset).prefix(limit))
        return RedmineIssuePage(issues: page, total: matching.count, hasMore: offset + page.count < matching.count)
    }

    func issue(id: Int) async throws -> RedmineIssueDetails {
        try await gate()
        guard let details = issues.first(where: { $0.issue.id == id }) else { throw RedmineMocks.issueNotFound(id) }
        return details
    }

    func create(_ draft: IssueDraft) async throws -> RedmineIssueDetails {
        try await gate(delay * 2)
        try failOnce(draft.subject)
        guard let project = RedmineMocks.projects.first(where: { $0.id == draft.projectID }) else {
            throw RedmineMocks.projectNotFound(draft.projectID)
        }
        let assignee = try draft.assigneeID.map { try RedmineMocks.member($0, of: project) }
        let now = Date.now
        let issue = RedmineIssue(
            id: (issues.map(\.issue.id).max() ?? 0) + 1,
            project: RedmineRef(id: project.id, name: project.name),
            tracker: project.trackers.first { $0.id == draft.trackerID } ?? project.trackers[0],
            status: RedmineMocks.statuses[0],
            priority: RedmineMocks.priorities[1],
            subject: draft.subject.trimmingCharacters(in: .whitespacesAndNewlines),
            author: RedmineMocks.me,
            assignee: assignee,
            startDate: ScheduleCalendar.day(of: now),
            dueDate: draft.dueDate,
            doneRatio: 0,
            createdAt: now,
            updatedAt: now
        )
        let details = RedmineMocks.details(of: issue, description: draft.description, comments: [])
        issues.append(details)
        return details
    }

    func update(id: Int, change: IssueChange) async throws -> IssueUpdate {
        try await gate(delay * 2)
        try failOnce(change.notes ?? "")
        guard let index = issues.firstIndex(where: { $0.issue.id == id }) else { throw RedmineMocks.issueNotFound(id) }

        var details = issues[index]
        var notApplied: [String] = []
        var statusChange: RedmineStatusChange?

        if let assigneeID = change.assigneeID {
            guard let project = RedmineMocks.projects.first(where: { $0.id == details.issue.project.id }) else {
                throw RedmineMocks.projectNotFound(details.issue.project.id)
            }
            details.issue.assignee = assigneeID == IssueChange.unassigned
                ? nil
                : try RedmineMocks.member(assigneeID, of: project)
        }
        if let statusID = change.statusID, statusID != details.issue.status.id {
            if let status = details.allowedStatuses.first(where: { $0.id == statusID }) {
                statusChange = RedmineStatusChange(from: details.issue.status.name, to: status.name)
                details.issue.status = status
                details.issue.isOverdue = RedmineMocks.isOverdue(details.issue, today: ScheduleCalendar.day(of: .now))
                details.allowedStatuses = RedmineMocks.allowed(from: status)
            } else {
                notApplied.append("status_id")
            }
        }
        if let description = change.description {
            if details.issue.author == RedmineMocks.me {
                details.description = description
            } else {
                notApplied.append("description")
            }
        }

        let notes = change.notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !notes.isEmpty || statusChange != nil {
            let nextID = (issues.flatMap(\.comments).map(\.id).max() ?? 55_000) + 1
            details.comments.append(RedmineComment(
                id: nextID,
                user: RedmineMocks.me,
                notes: notes,
                isPrivate: false,
                statusChange: statusChange,
                createdAt: .now
            ))
        }
        details.issue.updatedAt = .now
        issues[index] = details
        return IssueUpdate(details: details, notApplied: notApplied)
    }

    // MARK: - Helpers

    private func gate(_ wait: Duration? = nil) async throws {
        try? await Task.sleep(for: wait ?? delay)
        if let failure { throw failure }
        if isLinked == nil {
            isLinked = await currentUser()?.isAdmin != true
        }
        guard isLinked == true else { throw RedmineMocks.notLinked }
    }

    private func failOnce(_ text: String) throws {
        let key = text.lowercased()
        if key.contains("ошибка"), failed.insert(key).inserted {
            throw APIError.url(URLError(.notConnectedToInternet))
        }
        if key.contains("лимит"), failed.insert(key).inserted {
            throw APIError.rateLimited(message: "Слишком часто, подождите пару секунд", retryAfter: 3)
        }
    }
}

nonisolated enum RedmineMocks {

    static let me = RedmineRef(id: 479, name: "Иванов Иван")
    static let teacher = RedmineRef(id: 12, name: "Преподаватель Тестовый")

    static let classmates = [
        RedmineRef(id: 481, name: "Петрова Анна"),
        RedmineRef(id: 486, name: "Смирнов Дмитрий"),
        RedmineRef(id: 490, name: "Кузнецова Мария"),
    ]

    static let statuses = [
        RedmineStatus(id: 1, name: "ToDo", isClosed: false),
        RedmineStatus(id: 2, name: "InProgress", isClosed: false),
        RedmineStatus(id: 3, name: "Review", isClosed: false),
        RedmineStatus(id: 4, name: "Correction", isClosed: false),
        RedmineStatus(id: 5, name: "Done", isClosed: false),
        RedmineStatus(id: 6, name: "Archive", isClosed: true),
    ]

    static let priorities = [
        RedmineRef(id: 5, name: "Низкий"),
        RedmineRef(id: 6, name: "Средний"),
        RedmineRef(id: 7, name: "Высокий"),
    ]

    static let trackers = [
        RedmineRef(id: 1, name: "Main"),
        RedmineRef(id: 2, name: "Bug"),
        RedmineRef(id: 3, name: "Feature"),
    ]

    static let projects = [
        RedmineProject(id: 593, name: "Учебный проект", trackers: trackers, members: [me, teacher] + classmates),
        RedmineProject(
            id: 601,
            name: "Курсовая: интернет-магазин",
            trackers: [trackers[0], trackers[2]],
            members: [me, teacher, classmates[0]]
        ),
        RedmineProject(
            id: 612,
            name: "Сайт колледжа",
            trackers: [trackers[0], trackers[1]],
            members: [me, teacher, classmates[1], classmates[2]]
        ),
    ]

    static let notLinked = APIError.forbidden(
        code: RedmineErrors.notLinked,
        message: "Аккаунт Redmine не привязан"
    )

    static let invalidCredentials = APIError.forbidden(
        code: RedmineErrors.invalidCredentials,
        message: "Неверный пароль или учётной записи нет в Redmine"
    )

    static let unavailable = APIError.api(
        code: "REDMINE_UNAVAILABLE",
        message: "Redmine колледжа сейчас не отвечает. Он доступен только из сети колледжа",
        status: 503
    )

    static let disabled = APIError.api(code: "FEATURE_DISABLED", message: "Задачи Redmine временно выключены", status: 503)

    static func issueNotFound(_ id: Int) -> APIError {
        APIError.api(code: "REDMINE_ISSUE_NOT_FOUND", message: "Задача #\(id) не найдена", status: 404)
    }

    static func projectNotFound(_ id: Int) -> APIError {
        APIError.api(code: "REDMINE_PROJECT_NOT_FOUND", message: "Проект #\(id) не найден", status: 404)
    }

    static func member(_ id: Int, of project: RedmineProject) throws -> RedmineRef {
        guard let member = project.members.first(where: { $0.id == id }) else {
            throw APIError.api(
                code: "REDMINE_VALIDATION_FAILED",
                message: "Исполнитель не является участником проекта",
                status: 422
            )
        }
        return member
    }

    static func matches(_ issue: RedmineIssue, scope: IssueScope, status: IssueStatusFilter) -> Bool {
        let isMine = switch scope {
        case .assigned: issue.assignee == me
        case .created: issue.author == me
        }
        let isShown = switch status {
        case .open: !issue.status.isClosed
        case .closed: issue.status.isClosed
        case .all: true
        }
        return isMine && isShown
    }

    static func isOverdue(_ issue: RedmineIssue, today: Date) -> Bool {
        guard let due = issue.dueDate, due < today, !issue.status.isClosed else { return false }
        return !dueSkipStatusIDs.contains(issue.status.id)
    }

    static func allowed(from status: RedmineStatus) -> [RedmineStatus] {
        status.id >= 5 ? [status] : Array(statuses.prefix(4))
    }

    static func details(of issue: RedmineIssue, description: String, comments: [RedmineComment]) -> RedmineIssueDetails {
        RedmineIssueDetails(
            issue: issue,
            description: description,
            webURL: URL(string: "https://pm.students.it-college.ru/issues/\(issue.id)"),
            allowedStatuses: allowed(from: issue.status),
            attachments: issue.id.isMultiple(of: 4) ? attachments(of: issue) : [],
            comments: comments
        )
    }

    static func issues(now: Date) -> [RedmineIssueDetails] {
        let today = ScheduleCalendar.day(of: now)
        return subjects.enumerated().map { offset, subject in
            let id = 9930 + offset
            let project = projects[offset % projects.count]
            let byMe = offset.isMultiple(of: 7) || offset == 3
            let status = statusOf(offset)
            let created = now.addingTimeInterval(-TimeInterval((offset + 3) * 86_400))
            var issue = RedmineIssue(
                id: id,
                project: RedmineRef(id: project.id, name: project.name),
                tracker: project.trackers[offset % project.trackers.count],
                status: status,
                priority: priorities[offset % 5 == 0 ? 2 : offset % 3 == 0 ? 0 : 1],
                subject: subject,
                author: byMe ? me : teacher,
                assignee: assigneeOf(offset, byMe: byMe),
                startDate: ScheduleCalendar.day(of: created),
                dueDate: dueOffsets[offset % dueOffsets.count].map { ScheduleCalendar.adding(days: $0, to: today) },
                doneRatio: status.id >= 5 ? 100 : status.id == 1 ? 0 : (offset * 10) % 90 + 10,
                createdAt: created,
                updatedAt: now.addingTimeInterval(-TimeInterval(offset * 5_400 + 600))
            )
            issue.isOverdue = isOverdue(issue, today: today)
            return details(of: issue, description: descriptionOf(offset), comments: history(of: issue, now: now))
        }
    }

    // MARK: - Seed

    private static let dueOffsets: [Int?] = [2, -3, 0, nil, 7, 1, -1, 14, nil, 5]
    private static let dueSkipStatusIDs: Set<Int> = [3, 5]

    private static let subjects = [
        "Сверстать главную страницу по макету",
        "Подключить форму обратной связи к API",
        "Загрузить сайт на GitHub",
        "Написать README с инструкцией по запуску",
        "Исправить вёрстку карточек на мобильных",
        "Добавить авторизацию через JWT",
        "Покрыть сервис заказов тестами",
        "Настроить CI для проверки линтера",
        "Нарисовать ER-диаграмму базы данных",
        "Подготовить презентацию к защите",
        "Реализовать корзину товаров",
        "Оптимизировать загрузку изображений",
        "Сделать тёмную тему",
        "Добавить пагинацию в каталог",
        "Описать API в OpenAPI",
        "Исправить падение при пустом поиске",
        "Перевести интерфейс на английский",
        "Настроить Docker Compose для разработки",
        "Провести код-ревью ветки команды",
        "Добавить фильтры по категориям",
        "Собрать отчёт по практике",
        "Сделать страницу 404",
        "Подключить аналитику посещений",
        "Исправить кодировку в выгрузке CSV",
        "Добавить загрузку аватара",
        "Настроить резервное копирование базы",
        "Сверстать письмо для рассылки",
        "Реализовать восстановление пароля",
        "Добавить юнит-тесты для валидации форм",
        "Обновить зависимости проекта",
        "Разобраться с утечкой памяти в списке товаров",
        "Согласовать с преподавателем структуру отчёта",
    ]

    private static func statusOf(_ offset: Int) -> RedmineStatus {
        if offset % 9 == 8 { return statuses[5] }
        if offset % 6 == 5 { return statuses[4] }
        return statuses[offset % 4]
    }

    private static func assigneeOf(_ offset: Int, byMe: Bool) -> RedmineRef? {
        guard byMe else { return me }
        if offset == 14 { return nil }
        return offset == 3 ? me : classmates[offset % classmates.count]
    }

    private static func descriptionOf(_ offset: Int) -> String {
        guard !offset.isMultiple(of: 5) else { return "" }
        return """
            Нужно сделать по заданию из методички, раздел \(offset % 6 + 1).

            Что проверить перед сдачей:
            * всё работает в последних Chrome и Safari;
            * нет ошибок в консоли;
            * код в отдельной ветке, есть описание в pull request.
            """
    }

    private static func attachments(of issue: RedmineIssue) -> [RedmineAttachment] {
        [
            RedmineAttachment(
                id: issue.id * 10,
                name: "Задание.pdf",
                size: 734_003,
                contentType: "application/pdf",
                author: teacher,
                createdAt: issue.createdAt
            ),
            RedmineAttachment(
                id: issue.id * 10 + 1,
                name: "макет-главной.png",
                size: 2_480_133,
                contentType: "image/png",
                author: issue.author,
                createdAt: issue.createdAt
            ),
        ]
    }

    private static func history(of issue: RedmineIssue, now: Date) -> [RedmineComment] {
        guard issue.status.id != 1 else { return [] }
        let base = issue.id * 10
        var comments = [
            RedmineComment(
                id: base,
                user: me,
                notes: "Взял в работу, к пятнице будет первая версия",
                isPrivate: false,
                statusChange: RedmineStatusChange(from: "ToDo", to: "InProgress"),
                createdAt: now.addingTimeInterval(-172_800)
            ),
        ]
        guard issue.status.id >= 3 else { return comments }
        comments.append(RedmineComment(
            id: base + 1,
            user: me,
            notes: "",
            isPrivate: false,
            statusChange: RedmineStatusChange(from: "InProgress", to: "Review"),
            createdAt: now.addingTimeInterval(-86_400)
        ))
        comments.append(RedmineComment(
            id: base + 2,
            user: teacher,
            notes: "Посмотрел. Поправьте отступы в шапке и добавьте ссылку на макет в описание.",
            isPrivate: issue.id.isMultiple(of: 3),
            statusChange: issue.status.id == 4 ? RedmineStatusChange(from: "Review", to: "Correction") : nil,
            createdAt: now.addingTimeInterval(-7_200)
        ))
        return comments
    }
}
#endif

//
//  NewIssueViewModel.swift
//  college-ios-app
//

import Foundation

private let defaultDueDays = 7

@Observable
final class NewIssueViewModel: Identifiable {

    private(set) var state = NewIssueState()
    var trackerID: Int?
    var assigneeID: Int?
    var subject = ""
    var description = ""
    var hasDueDate = false
    var dueDate: Date
    let firstDueDate: Date

    var projectID: Int? {
        didSet { if projectID != oldValue { loadProject() } }
    }

    private let repository: RedmineRepositoryProtocol
    private let onCreated: (Int) -> Void
    private let onUnlinked: () -> Void
    private let onUncertain: () -> Void

    @ObservationIgnored private var projectsTask: Task<Void, Never>?
    @ObservationIgnored private var projectTask: Task<Void, Never>?

    init(
        repository: RedmineRepositoryProtocol = AppDependencies.redmineRepository,
        now: Date = .now,
        onCreated: @escaping (Int) -> Void = { _ in },
        onUnlinked: @escaping () -> Void = {},
        onUncertain: @escaping () -> Void = {}
    ) {
        self.repository = repository
        self.onCreated = onCreated
        self.onUnlinked = onUnlinked
        self.onUncertain = onUncertain
        firstDueDate = ScheduleCalendar.day(of: now)
        dueDate = ScheduleCalendar.adding(days: defaultDueDays, to: firstDueDate)
    }

    var canSubmit: Bool {
        let length = RedmineFormat.length(subject)
        return projectID != nil
            && length > 0
            && length <= RedmineFormat.subjectLimit
            && RedmineFormat.length(description) <= RedmineFormat.textLimit
            && !state.isSubmitting
    }

    // MARK: - Intents

    func appear() {
        guard state.projects == nil, projectsTask == nil else { return }
        loadProjects()
    }

    func loadProjects() {
        state.projectsError = nil
        projectsTask = Task {
            defer { projectsTask = nil }
            do {
                let projects = try await repository.projects()
                state.projects = projects
                if projectID == nil, projects.count == 1 { projectID = projects[0].id }
            } catch {
                guard !ErrorText.isCancellation(error) else { return }
                guard !RedmineErrors.isNotLinked(error) else {
                    onUnlinked()
                    return
                }
                state.projectsError = RedmineErrors.message(for: error, fallback: "Не удалось загрузить проекты")
            }
        }
    }

    func loadProject() {
        projectTask?.cancel()
        state.project = nil
        state.projectError = nil
        trackerID = nil
        assigneeID = nil
        guard let projectID else { return }

        projectTask = Task {
            do {
                let project = try await repository.project(id: projectID)
                try Task.checkCancellation()
                state.project = project
                trackerID = project.trackers.first?.id
            } catch {
                guard !ErrorText.isCancellation(error) else { return }
                guard !RedmineErrors.isNotLinked(error) else {
                    onUnlinked()
                    return
                }
                state.projectError = RedmineErrors.message(for: error, fallback: "Не удалось загрузить проект")
            }
        }
    }

    func submit() {
        guard canSubmit, let projectID else { return }

        let draft = IssueDraft(
            projectID: projectID,
            trackerID: trackerID,
            subject: subject,
            description: description,
            assigneeID: assigneeID,
            dueDate: hasDueDate ? dueDate : nil
        )
        state.isSubmitting = true
        state.error = nil
        Task {
            do {
                let details = try await repository.create(draft)
                onCreated(details.issue.id)
            } catch {
                state.isSubmitting = false
                guard !ErrorText.isCancellation(error) else { return }
                guard !RedmineErrors.isNotLinked(error) else {
                    onUnlinked()
                    return
                }
                guard RedmineErrors.mayBeApplied(error) else {
                    state.error = RedmineErrors.message(for: error, fallback: "Не удалось создать задачу")
                    return
                }
                state.error = "Ответа нет, а задача могла успеть создаться: проверьте список, прежде чем повторять."
                onUncertain()
            }
        }
    }
}

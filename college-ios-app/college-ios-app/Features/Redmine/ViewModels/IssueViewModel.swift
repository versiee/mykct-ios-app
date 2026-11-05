//
//  IssueViewModel.swift
//  college-ios-app
//

import Foundation

@Observable
final class IssueViewModel {

    let issueID: Int
    let remindsAboutComment: Bool
    private(set) var state: IssueState
    private(set) var descriptionBase = ""
    private(set) var assigneeBase: Int?
    var comment = ""

    var sheet: IssueSheet? {
        didSet { if sheet != oldValue { state.saveError = nil } }
    }

    private let repository: RedmineRepositoryProtocol
    private let onChange: (RedmineIssue) -> Void
    private let onVisibility: (Bool) -> Void
    private let onUnlinked: () -> Void

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var membersTask: Task<Void, Never>?
    @ObservationIgnored private var hasLoaded: Bool
    @ObservationIgnored private var pendingNotice: String?

    init(
        issueID: Int,
        details: RedmineIssueDetails? = nil,
        remindsAboutComment: Bool = false,
        repository: RedmineRepositoryProtocol = AppDependencies.redmineRepository,
        onChange: @escaping (RedmineIssue) -> Void = { _ in },
        onVisibility: @escaping (Bool) -> Void = { _ in },
        onUnlinked: @escaping () -> Void = {}
    ) {
        self.issueID = issueID
        self.remindsAboutComment = remindsAboutComment
        self.repository = repository
        self.onChange = onChange
        self.onVisibility = onVisibility
        self.onUnlinked = onUnlinked
        state = IssueState(details: details)
        hasLoaded = details != nil
    }

    var canSendComment: Bool {
        let length = RedmineFormat.length(comment)
        return state.details != nil && !state.isSending && length > 0 && length <= RedmineFormat.textLimit
    }

    // MARK: - Intents

    func appear() {
        onVisibility(true)
        if !hasLoaded { load() }
    }

    func disappear() {
        onVisibility(false)
    }

    func refresh() async {
        await load().value
    }

    @discardableResult
    func load(afterSave: Bool = false) -> Task<Void, Never> {
        loadTask?.cancel()
        state.error = nil
        let task = Task {
            do {
                let details = try await repository.issue(id: issueID)
                try Task.checkCancellation()
                hasLoaded = true
                state.details = details
                onChange(details.issue)
            } catch {
                guard !ErrorText.isCancellation(error) else { return }
                guard !RedmineErrors.isNotLinked(error) else {
                    unlinked()
                    return
                }
                let message = RedmineErrors.message(for: error, fallback: "Не удалось загрузить задачу")
                state.canRetry = ErrorText.isRetryable(error) && !ErrorText.isFeatureDisabled(error)
                state.error = afterSave ? "Изменения сохранены, но обновить карточку не удалось: \(message)" : message
            }
        }
        loadTask = task
        return task
    }

    func edit(_ sheet: IssueSheet) {
        descriptionBase = state.details?.description ?? ""
        assigneeBase = state.details?.issue.assignee?.id
        self.sheet = sheet
        if sheet == .assignee, state.members == nil || state.membersError != nil {
            loadMembers()
        }
    }

    func loadMembers() {
        guard let projectID = state.details?.issue.project.id else { return }

        membersTask?.cancel()
        state.membersError = nil
        membersTask = Task {
            do {
                let project = try await repository.project(id: projectID)
                try Task.checkCancellation()
                state.members = project.members
            } catch {
                guard !ErrorText.isCancellation(error) else { return }
                guard !RedmineErrors.isNotLinked(error) else {
                    unlinked()
                    return
                }
                state.membersError = RedmineErrors.message(for: error, fallback: "Не удалось загрузить участников")
            }
        }
    }

    func sendComment() {
        guard canSendComment else { return }

        let notes = comment
        let known = Set(state.details?.comments.map(\.id) ?? [])
        state.isSending = true
        Task {
            do {
                let update = try await repository.update(id: issueID, change: IssueChange(notes: notes))
                state.isSending = false
                if comment == notes, !update.notApplied.contains("notes") { comment = "" }
                apply(update, sent: ["notes"], closesSheet: false)
            } catch {
                state.isSending = false
                guard !ErrorText.isCancellation(error) else { return }
                guard !RedmineErrors.isNotLinked(error) else {
                    unlinked()
                    return
                }
                guard RedmineErrors.mayBeApplied(error) else {
                    notify(RedmineErrors.message(for: error, fallback: "Не удалось отправить комментарий"))
                    return
                }
                await reconcile(notes, known: known)
            }
        }
    }

    func save(description: String, notes: String) {
        guard let sheet, !state.isSaving else { return }

        switch sheet {
        case .status(let status):
            submit(IssueChange(statusID: status.id, notes: notes))
        case .description:
            let isChanged = description != descriptionBase
            submit(IssueChange(description: isChanged ? description : nil, notes: notes))
        case .assignee:
            break
        }
    }

    func assign(_ assigneeID: Int, notes: String) {
        guard !state.isSaving else { return }
        guard assigneeID != assigneeBase ?? IssueChange.unassigned else {
            sheet = nil
            return
        }
        submit(IssueChange(assigneeID: assigneeID, notes: notes))
    }

    func sheetDismissed() {
        guard let pendingNotice else { return }
        self.pendingNotice = nil
        state.notice = pendingNotice
    }

    func dismissNotice() {
        state.notice = nil
    }

    // MARK: - Saving

    private func submit(_ change: IssueChange) {
        state.isSaving = true
        state.saveError = nil
        Task {
            do {
                let update = try await repository.update(id: issueID, change: change)
                state.isSaving = false
                apply(update, sent: RedmineFormat.fields(of: change), closesSheet: true)
            } catch {
                state.isSaving = false
                guard !ErrorText.isCancellation(error) else { return }
                guard !RedmineErrors.isNotLinked(error) else {
                    unlinked()
                    return
                }
                guard RedmineErrors.mayBeApplied(error) else {
                    report(RedmineErrors.message(for: error, fallback: "Не удалось сохранить"))
                    return
                }
                report("Изменения могли сохраниться: проверьте задачу, прежде чем повторять.")
                load()
            }
        }
    }

    private func apply(_ update: IssueUpdate, sent: Set<String>, closesSheet: Bool) {
        if let details = update.details {
            state.details = details
            onChange(details.issue)
        } else {
            load(afterSave: true)
        }

        let notice = RedmineFormat.notApplied(update.notApplied, sent: sent)
        if closesSheet, sheet != nil {
            if let notice { pendingNotice = notice }
            sheet = nil
        } else {
            notify(notice)
        }
    }

    private func reconcile(_ notes: String, known: Set<Int>) async {
        await load().value
        let sent = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let landed = state.details?.comments.contains { !known.contains($0.id) && $0.notes == sent } == true
        guard landed else {
            notify("Не удалось подтвердить отправку: комментарий мог сохраниться. Проверьте карточку, прежде чем отправлять снова.")
            return
        }
        if comment == notes { comment = "" }
    }

    private func report(_ message: String) {
        if sheet != nil {
            state.saveError = message
        } else {
            state.notice = message
        }
    }

    private func notify(_ message: String?) {
        guard let message else { return }
        if sheet != nil {
            pendingNotice = message
        } else {
            state.notice = message
        }
    }

    private func unlinked() {
        sheet = nil
        onUnlinked()
    }
}

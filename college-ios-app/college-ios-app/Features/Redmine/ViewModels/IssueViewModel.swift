//
//  IssueViewModel.swift
//  college-ios-app
//

import Foundation

@Observable
final class IssueViewModel {

    let issueID: Int
    private(set) var state: IssueState

    private let repository: RedmineRepositoryProtocol
    private let onChange: (RedmineIssue) -> Void
    private let onVisibility: (Bool) -> Void
    private let onUnlinked: () -> Void

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var hasLoaded: Bool

    init(
        issueID: Int,
        details: RedmineIssueDetails? = nil,
        repository: RedmineRepositoryProtocol = AppDependencies.redmineRepository,
        onChange: @escaping (RedmineIssue) -> Void = { _ in },
        onVisibility: @escaping (Bool) -> Void = { _ in },
        onUnlinked: @escaping () -> Void = {}
    ) {
        self.issueID = issueID
        self.repository = repository
        self.onChange = onChange
        self.onVisibility = onVisibility
        self.onUnlinked = onUnlinked
        state = IssueState(details: details)
        hasLoaded = details != nil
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
        load()
        await loadTask?.value
    }

    func load() {
        loadTask?.cancel()
        state.error = nil
        loadTask = Task {
            do {
                let details = try await repository.issue(id: issueID)
                try Task.checkCancellation()
                hasLoaded = true
                state.details = details
                onChange(details.issue)
            } catch {
                guard !ErrorText.isCancellation(error) else { return }
                guard !RedmineErrors.isNotLinked(error) else {
                    onUnlinked()
                    return
                }
                state.canRetry = ErrorText.isRetryable(error) && !ErrorText.isFeatureDisabled(error)
                state.error = RedmineErrors.message(for: error, fallback: "Не удалось загрузить задачу")
            }
        }
    }
}

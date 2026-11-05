//
//  IssueListViewModel.swift
//  college-ios-app
//

import Foundation

private let pageSize = 25
private let staleAfter: TimeInterval = 30
private let linkGrace: TimeInterval = 8
private let linkRetry: Duration = .milliseconds(1500)

@Observable
final class IssueListViewModel {

    private(set) var state = IssueListState()
    private(set) var visibleIssueID: Int?
    var path: [Int] = []
    var newIssue: NewIssueViewModel?
    var password = ""

    var scope: IssueScope = .assigned {
        didSet { if scope != oldValue { restart() } }
    }

    var filter: IssueStatusFilter = .open {
        didSet { if filter != oldValue { restart() } }
    }

    private let repository: RedmineRepositoryProtocol

    @ObservationIgnored private var cards: [Int: IssueViewModel] = [:]
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var moreTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var nextOffset = 0
    @ObservationIgnored private var wantsList = false
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var linkDeadline: Date?

    init(repository: RedmineRepositoryProtocol = AppDependencies.redmineRepository) {
        self.repository = repository
    }

    // MARK: - Session

    func sync(user: User?, isBootstrapping: Bool, hasStoredSession: Bool = false, signedInAt: Date? = nil) {
        let previous = state.user?.id

        state.user = user
        state.isBootstrapping = isBootstrapping
        state.hasStoredSession = hasStoredSession

        guard let user else {
            clear()
            path = []
            return
        }
        guard previous != user.id else { return }

        clear()
        if previous != nil { path = [] }
        if let signedInAt, Date.now.timeIntervalSince(signedInAt) < linkGrace {
            linkDeadline = signedInAt.addingTimeInterval(linkGrace)
        }
        if wantsList { reload() }
    }

    // MARK: - List

    func appear() {
        wantsList = true
        guard state.isAuthenticated, loadTask == nil else { return }
        if let loadedAt, Date.now.timeIntervalSince(loadedAt) < staleAfter { return }
        reload()
    }

    func refresh() async {
        guard state.isAuthenticated else { return }
        reload()
        await loadTask?.value
    }

    func retry() {
        guard state.isAuthenticated else { return }
        state.error = nil
        state.isLoaded = false
        reload()
    }

    func loadMore() {
        guard state.isLoaded, state.hasMore, loadTask == nil, moreTask == nil, state.moreError == nil else { return }

        let generation = generation
        let offset = nextOffset
        state.isLoadingMore = true
        moreTask = Task { [weak self, repository, scope, filter] in
            do {
                let page = try await repository.issues(scope: scope, status: filter, offset: offset, limit: pageSize)
                guard let self, generation == self.generation else { return }
                let known = Set(self.state.issues.map(\.id))
                self.state.issues += page.issues.filter { !known.contains($0.id) }
                self.state.total = page.total
                self.state.hasMore = page.hasMore && !page.issues.isEmpty
                self.nextOffset = offset + page.issues.count
            } catch {
                guard let self, generation == self.generation, !ErrorText.isCancellation(error) else { return }
                if RedmineErrors.isNotLinked(error) {
                    self.unlinkLocally()
                } else {
                    self.state.moreError = RedmineErrors.message(for: error, fallback: "Не удалось загрузить ещё")
                }
            }
            guard let self, generation == self.generation else { return }
            self.state.isLoadingMore = false
            self.moreTask = nil
        }
    }

    func retryMore() {
        state.moreError = nil
        loadMore()
    }

    // MARK: - Account

    func link() {
        let password = password
        let requester = state.user?.id
        guard !password.isEmpty, !state.isLinking, requester != nil else { return }

        state.isLinking = true
        state.linkError = nil
        Task { [repository] in
            do {
                _ = try await repository.link(password: password)
                guard state.user?.id == requester else { return }
                self.password = ""
                state.isLinking = false
                state.isLinked = true
                state.isLoaded = false
                reload()
            } catch {
                guard state.user?.id == requester else { return }
                state.isLinking = false
                guard !ErrorText.isCancellation(error) else { return }
                state.linkError = RedmineErrors.message(for: error, fallback: "Не удалось подключить Redmine")
            }
        }
    }

    func unlink() {
        let requester = state.user?.id
        Task { [repository] in
            do {
                try await repository.unlink()
                guard state.user?.id == requester else { return }
                linkDeadline = nil
                unlinkLocally()
            } catch {
                guard state.user?.id == requester, !ErrorText.isCancellation(error) else { return }
                state.notice = RedmineErrors.message(for: error, fallback: "Не удалось отключить Redmine")
            }
        }
    }

    func dismissNotice() {
        state.notice = nil
    }

    func resume() {
        guard let visibleIssueID else { return }
        cards[visibleIssueID]?.load()
    }

    func pushArrived(for issueID: Int) {
        loadedAt = nil
        cards[issueID]?.load()
    }

    // MARK: - Navigation

    func open(_ issueID: Int) {
        guard path != [issueID] else {
            cards[issueID]?.load()
            return
        }
        path = [issueID]
    }

    func issue(for id: Int) -> IssueViewModel {
        if let card = cards[id] { return card }

        cards = cards.filter { path.contains($0.key) }
        let card = IssueViewModel(
            issueID: id,
            remindsAboutComment: state.user?.isStudent == true && state.user?.academicGroup?.isEmpty == false,
            repository: repository,
            onChange: { [weak self] issue in self?.apply(issue) },
            onVisibility: { [weak self] isVisible in self?.setVisible(id, isVisible) },
            onUnlinked: { [weak self] in self?.unlinkLocally() }
        )
        cards[id] = card
        return card
    }

    func startNewIssue() {
        guard state.isAuthenticated, state.isLinked else { return }
        newIssue = NewIssueViewModel(
            repository: repository,
            onCreated: { [weak self] issueID in self?.created(issueID) },
            onUnlinked: { [weak self] in self?.unlinkLocally() },
            onUncertain: { [weak self] in self?.reload() }
        )
    }

    // MARK: - Loading

    private func restart() {
        guard state.isAuthenticated else { return }
        state.issues = []
        state.total = 0
        state.hasMore = false
        state.isLoaded = false
        state.error = nil
        reload()
    }

    private func reload() {
        loadTask?.cancel()
        moreTask?.cancel()
        moreTask = nil
        generation += 1
        state.isLoadingMore = false
        state.moreError = nil

        let generation = generation
        loadTask = Task { [weak self] in
            await self?.performLoad(generation)
        }
    }

    private func performLoad(_ generation: Int) async {
        do {
            let page = try await firstPage(scope: scope, filter: filter)
            guard generation == self.generation else { return }
            state.issues = page.issues
            state.total = page.total
            state.hasMore = page.hasMore && !page.issues.isEmpty
            state.isLinked = true
            state.isReady = true
            state.isDisabled = false
            state.error = nil
            state.linkError = nil
            password = ""
            nextOffset = page.issues.count
            loadedAt = .now
            linkDeadline = nil
        } catch {
            guard generation == self.generation else { return }
            fail(error)
        }
        state.isLoaded = true
        loadTask = nil
    }

    private func firstPage(scope: IssueScope, filter: IssueStatusFilter) async throws -> RedmineIssuePage {
        while true {
            do {
                return try await repository.issues(scope: scope, status: filter, offset: 0, limit: pageSize)
            } catch {
                guard RedmineErrors.isNotLinked(error), let linkDeadline, Date.now < linkDeadline else { throw error }
                try await Task.sleep(for: linkRetry)
            }
        }
    }

    private func fail(_ error: Error) {
        guard !RedmineErrors.isNotLinked(error) else {
            unlinkLocally()
            return
        }
        state.isDisabled = ErrorText.isFeatureDisabled(error)
        state.error = RedmineErrors.message(for: error, fallback: "Не удалось загрузить задачи")
        if state.isDisabled {
            state.isReady = false
            state.issues = []
            path = []
        }
    }

    // MARK: - Updates

    private func apply(_ issue: RedmineIssue) {
        guard let index = state.issues.firstIndex(where: { $0.id == issue.id }) else { return }
        state.issues[index] = issue
    }

    private func created(_ issueID: Int) {
        newIssue = nil
        path = [issueID]
        reload()
    }

    private func setVisible(_ id: Int, _ isVisible: Bool) {
        if isVisible {
            visibleIssueID = id
            return
        }
        if visibleIssueID == id { visibleIssueID = nil }
        if !path.contains(id) { cards[id] = nil }
    }

    private func unlinkLocally() {
        generation += 1
        loadTask?.cancel()
        loadTask = nil
        moreTask?.cancel()
        moreTask = nil
        cards = [:]
        newIssue = nil
        path = []
        loadedAt = nil
        state.isLinked = false
        state.isReady = false
        state.isLoaded = true
        state.issues = []
        state.total = 0
        state.hasMore = false
        state.isLoadingMore = false
        state.moreError = nil
        state.error = nil
        state.isDisabled = false
    }

    private func clear() {
        generation += 1
        loadTask?.cancel()
        loadTask = nil
        moreTask?.cancel()
        moreTask = nil
        cards = [:]
        newIssue = nil
        visibleIssueID = nil
        password = ""
        loadedAt = nil
        linkDeadline = nil
        nextOffset = 0
        state = IssueListState(
            user: state.user,
            isBootstrapping: state.isBootstrapping,
            hasStoredSession: state.hasStoredSession
        )
    }
}

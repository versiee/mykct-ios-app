//
//  IssueListScreen.swift
//  college-ios-app
//

import SwiftUI

private enum ListPhase: Hashable {
    case loading
    case invite
    case offline
    case link
    case failure
    case content
}

struct IssueListScreen: View {
    @Environment(\.colors) private var colors

    @Bindable var viewModel: IssueListViewModel
    let onLogin: () -> Void
    var onReconnect: () -> Void = {}

    @State private var isUnlinkConfirming = false

    private var state: IssueListState { viewModel.state }

    var body: some View {
        FillScroll(fills: phase != .content || state.issues.isEmpty) {
            Fade(value: phase) { phase in
                body(for: phase)
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .appBackground()
        .navigationTitle("Задачи")
        .refreshable { await viewModel.refresh() }
        .navigationDestination(for: Int.self) { id in
            IssueScreen(viewModel: viewModel.issue(for: id))
                .id(id)
        }
        .toolbar {
            if phase == .content {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        viewModel.startNewIssue()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Новая задача")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Отключить Redmine", systemImage: "xmark.circle", role: .destructive) {
                            isUnlinkConfirming = true
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("Ещё")
                }
            }
        }
        .onAppear(perform: viewModel.appear)
        .sheet(item: $viewModel.newIssue) { newIssue in
            NewIssueSheet(viewModel: newIssue)
                .presentationDragIndicator(.visible)
        }
        .alert("Отключить Redmine?", isPresented: $isUnlinkConfirming) {
            Button("Отмена", role: .cancel) {}
            Button("Отключить", role: .destructive, action: viewModel.unlink)
        } message: {
            Text("Задачи пропадут из приложения, уведомления о них перестанут приходить. Подключить снова можно паролем или новым входом.")
        }
        .alert("Не получилось", isPresented: isNoticePresented) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(state.notice ?? "")
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private func body(for phase: ListPhase) -> some View {
        switch phase {
        case .loading:
            ScreenPlaceholder { Swirl().frame(width: 44, height: 44) }

        case .invite:
            SignInInvite(
                title: "Задачи Redmine",
                message: """
                    Задачи из Redmine колледжа - назначенные на вас и созданные вами - доступны только \
                    вошедшим. Нужен корпоративный логин и пароль.
                    """,
                onLogin: onLogin
            )

        case .offline:
            ScreenFailure(message: "Нет связи с сервером", onRetry: onReconnect)

        case .link:
            RedmineLinkForm(
                password: $viewModel.password,
                isLinking: state.isLinking,
                error: state.linkError,
                onLink: { viewModel.link() }
            )

        case .failure:
            ScreenFailure(
                message: state.error ?? "Не удалось загрузить задачи",
                onRetry: state.isDisabled ? nil : { viewModel.retry() }
            )

        case .content:
            IssueList(viewModel: viewModel)
        }
    }

    private var phase: ListPhase {
        switch state.gate {
        case .loading: return .loading
        case .invite: return .invite
        case .offline: return .offline
        case .content: break
        }
        if !state.isLinked { return .link }
        if state.isReady { return .content }
        return state.isLoaded && state.error != nil ? .failure : .loading
    }

    private var isNoticePresented: Binding<Bool> {
        Binding(
            get: { state.notice != nil },
            set: { presented in if !presented { viewModel.dismissNotice() } }
        )
    }
}

private struct IssueList: View {
    @Environment(\.colors) private var colors

    @Bindable var viewModel: IssueListViewModel

    private var state: IssueListState { viewModel.state }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            IssueListControls(
                scope: $viewModel.scope,
                filter: $viewModel.filter,
                total: state.isLoaded && state.error == nil ? state.total : nil
            )

            Fade(value: phase) { phase in
                switch phase {
                case .loading:
                    ScreenPlaceholder { Swirl().frame(width: 44, height: 44) }

                case .error:
                    ScreenFailure(message: state.error ?? "Не удалось загрузить задачи", onRetry: viewModel.retry)

                case .empty:
                    ScreenPlaceholder {
                        Text(emptyText)
                            .textStyle(AppType.bodyLarge)
                            .foregroundStyle(colors.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                    }

                case .content:
                    rows
                }
            }
        }
    }

    private var rows: some View {
        let today = ScheduleCalendar.day(of: .now)
        let tail = Set(state.issues.suffix(5).map(\.id))

        return GlassGroup(spacing: 8) {
            LazyVStack(spacing: 8) {
                ForEach(state.issues) { issue in
                    NavigationLink(value: issue.id) {
                        IssueRow(issue: issue, today: today)
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        if tail.contains(issue.id) { viewModel.loadMore() }
                    }
                }

                IssueListFooter(isLoading: state.isLoadingMore, error: state.moreError, onRetry: viewModel.retryMore)
            }
        }
    }

    private var phase: Phase {
        phaseOf(
            isLoading: !state.isLoaded,
            error: state.issues.isEmpty ? state.error : nil,
            isEmpty: state.issues.isEmpty
        )
    }

    private var emptyText: String {
        switch (viewModel.scope, viewModel.filter) {
        case (.assigned, .open): "Открытых задач на вас нет"
        case (.assigned, .closed): "Закрытых задач на вас нет"
        case (.assigned, .all): "Задач на вас нет"
        case (.created, .open): "Открытых задач, созданных вами, нет"
        case (.created, .closed): "Закрытых задач, созданных вами, нет"
        case (.created, .all): "Вы ещё не создавали задач"
        }
    }
}

private struct IssueListFooter: View {
    @Environment(\.colors) private var colors

    let isLoading: Bool
    let error: String?
    let onRetry: () -> Void

    var body: some View {
        if isLoading {
            Swirl()
                .frame(width: 24, height: 24)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        } else if let error {
            Button(action: onRetry) {
                Label(error, systemImage: "arrow.clockwise")
                    .textStyle(AppType.labelLarge)
                    .foregroundStyle(colors.accentText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
            .glassSurface(Capsule(), interactive: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }
}

#if DEBUG
#Preview("Список") {
    let viewModel = IssueListViewModel(repository: MockRedmineRepository { PreviewMocks.sampleUser })
    viewModel.sync(user: PreviewMocks.sampleUser, isBootstrapping: false)

    return NavigationStack {
        IssueListScreen(viewModel: viewModel, onLogin: {})
    }
    .environment(\.colors, .dark)
}

#Preview("Привязка") {
    let viewModel = IssueListViewModel(repository: MockRedmineRepository(isLinked: false) { PreviewMocks.sampleUser })
    viewModel.sync(user: PreviewMocks.sampleUser, isBootstrapping: false)

    return NavigationStack {
        IssueListScreen(viewModel: viewModel, onLogin: {})
    }
    .environment(\.colors, .light)
}

#Preview("Redmine недоступен") {
    let viewModel = IssueListViewModel(
        repository: MockRedmineRepository(failure: RedmineMocks.unavailable) { PreviewMocks.sampleUser }
    )
    viewModel.sync(user: PreviewMocks.sampleUser, isBootstrapping: false)

    return NavigationStack {
        IssueListScreen(viewModel: viewModel, onLogin: {})
    }
    .environment(\.colors, .dark)
}

#Preview("Модуль выключен") {
    let viewModel = IssueListViewModel(
        repository: MockRedmineRepository(failure: RedmineMocks.disabled) { PreviewMocks.sampleUser }
    )
    viewModel.sync(user: PreviewMocks.sampleUser, isBootstrapping: false)

    return NavigationStack {
        IssueListScreen(viewModel: viewModel, onLogin: {})
    }
    .environment(\.colors, .dark)
}
#endif

//
//  MainTabView.swift
//  college-ios-app
//
//  Created by pc on 22.09.2025.
//

import SwiftUI

enum MainTab: String {
    case schedule
    case home
    case chat
    case tasks
    case settings
}

struct MainTabView: View {
    @EnvironmentObject private var sessionViewModel: SessionViewModel
    @Environment(PushService.self) private var pushService
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppTheme.storageKey) private var theme: AppTheme = .system
    @State private var selectedTab: MainTab = .schedule
    @State private var homeViewModel = HomeViewModel()
    @State private var scheduleViewModel = ScheduleViewModel()
    @State private var chatListViewModel = AppEnvironment.chatsEnabled ? ChatListViewModel() : nil
    @AppStorage("debug.redmine.mock")
    private var useMockRedmine = true

    @State private var issueListViewModel =
        MainTabView.makeIssueListViewModel()

    private static func makeIssueListViewModel(
        useMock: Bool? = nil
    ) -> IssueListViewModel {
#if DEBUG
        let enabled = useMock ??
            (UserDefaults.standard.object(
                forKey: "debug.redmine.mock"
            ) as? Bool ?? true)

        if enabled {
            let session = AppDependencies.authSession
            return IssueListViewModel(
                repository: MockRedmineRepository {
                    await session.currentUser
                }
            )
        }

        return IssueListViewModel(
            repository: RedmineRepository(
                api: RedmineAPI(
                    client: AppDependencies.authenticatedClient
                )
            )
        )
#else
        return IssueListViewModel()
#endif
    }
    @State private var isLoginPresented = false
    @State private var isStreakPresented = false
    @State private var isAccountPresented = false

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Расписание", systemImage: "calendar", value: MainTab.schedule) {
                NavigationStack {
                    ScheduleScreen(viewModel: scheduleViewModel)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) { streakButton }
                            ToolbarItem(placement: .topBarTrailing) { accountButton }
                        }
                }
            }

            Tab("Главная", systemImage: "house", value: MainTab.home) {
                NavigationStack {
                    HomeScreen(
                        viewModel: homeViewModel,
                        onLogin: { isLoginPresented = true },
                        onReconnect: sessionViewModel.bootstrapAutoLogin
                    )
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { streakButton }
                        ToolbarItem(placement: .topBarTrailing) { accountButton }
                    }
                }
            }

            if let chatListViewModel {
                Tab("Чаты", systemImage: "bubble.left.and.bubble.right", value: MainTab.chat) {
                    @Bindable var model = chatListViewModel
                    NavigationStack(path: $model.path) {
                        ChatListScreen(
                            viewModel: chatListViewModel,
                            onLogin: { isLoginPresented = true },
                            onReconnect: sessionViewModel.bootstrapAutoLogin
                        )
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) { accountButton }
                        }
                    }
                }
                .badge(chatListViewModel.state.unreadTotal)
            }

            Tab("Задачи", systemImage: "checklist", value: MainTab.tasks) {
                NavigationStack(path: $issueListViewModel.path) {
                    IssueListScreen(
                        viewModel: issueListViewModel,
                        onLogin: { isLoginPresented = true },
                        onReconnect: sessionViewModel.bootstrapAutoLogin
                    )
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) { accountButton }
                    }
                }
            }

            Tab("Настройки", systemImage: "gearshape", value: MainTab.settings) {
                NavigationStack {
                    SettingsScreen()
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) { accountButton }
                        }
                }
            }
        }
        .onChange(of: useMockRedmine) { _, enabled in
#if DEBUG
            issueListViewModel =
                Self.makeIssueListViewModel(useMock: enabled)

            issueListViewModel.sync(
                user: session.user,
                isBootstrapping: session.isBootstrapping,
                hasStoredSession: session.hasStoredSession,
                signedInAt: sessionViewModel.signedInAt
            )
#endif
        }
        .onChange(of: session, initial: true) { _, updated in
            homeViewModel.sync(
                user: updated.user,
                isBootstrapping: updated.isBootstrapping,
                hasStoredSession: updated.hasStoredSession
            )
            pushService.sync(
                userID: updated.user?.id,
                group: updated.user?.academicGroup,
                isBootstrapping: updated.isPending
            )
            chatListViewModel?.sync(
                user: updated.user,
                isBootstrapping: updated.isBootstrapping,
                hasStoredSession: updated.hasStoredSession
            )
            issueListViewModel.sync(
                user: updated.user,
                isBootstrapping: updated.isBootstrapping,
                hasStoredSession: updated.hasStoredSession,
                signedInAt: sessionViewModel.signedInAt
            )
            route(pushService.pendingRoute)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                chatListViewModel?.resume()
                if let chatID = chatListViewModel?.visibleChatID { pushService.clearDelivered(chatID: chatID) }
                issueListViewModel.resume()
                if selectedTab == .tasks { issueListViewModel.appear() }
                if let issueID = issueListViewModel.visibleIssueID { pushService.clearDelivered(issueID: issueID) }
            case .background:
                chatListViewModel?.suspend()
            default:
                break
            }
        }
        .onChange(of: pushService.pendingRoute, initial: true) { _, pending in
            route(pending)
        }
        .onChange(of: chatListViewModel?.visibleChatID, initial: true) { _, chatID in
            pushService.activeChatID = chatID
            if let chatID { pushService.clearDelivered(chatID: chatID) }
        }
        .onChange(of: pushService.issueArrival) { _, arrival in
            if let arrival { issueListViewModel.pushArrived(for: arrival.issueID) }
        }
        .onChange(of: issueListViewModel.visibleIssueID, initial: true) { _, issueID in
            pushService.activeIssueID = issueID
            if let issueID { pushService.clearDelivered(issueID: issueID) }
        }
        .sheet(isPresented: $isStreakPresented) {
            StreakSheet(viewModel: homeViewModel)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $isAccountPresented) {
            AccountSheet()
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $isLoginPresented) {
            LoginScreen(onClose: { isLoginPresented = false })
        }
        .environment(\.colors, AppColors.of(colorScheme, theme: theme))
    }

    private func route(_ pending: PushRoute?) {
        guard let pending else { return }

        switch pending {
        case .week(let week):
            dismissOverlays()
            selectedTab = .schedule
            scheduleViewModel.closeLesson()
            scheduleViewModel.show(week: week)
        case .chat(let chatID, let title):
            guard let chatListViewModel else { break }
            guard !session.isPending else { return }
            guard session.user != nil else { break }
            dismissOverlays()
            selectedTab = .chat
            chatListViewModel.open(chatID, title: title)
            pushService.clearDelivered(chatID: chatID)
        case .issue(let issueID):
            guard !session.isPending else { return }
            guard session.user != nil else { break }
            dismissOverlays()
            selectedTab = .tasks
            issueListViewModel.open(issueID)
            pushService.clearDelivered(issueID: issueID)
        }
        pushService.consumeRoute()
    }

    private func dismissOverlays() {
        isStreakPresented = false
        isAccountPresented = false
        isLoginPresented = false
    }

    @ViewBuilder
    private var streakButton: some View {
        if sessionViewModel.isAuthenticated {
            Button {
                isStreakPresented = true
            } label: {
                StreakFlame(diameter: 30, isAnimated: false, isActive: isStreakAlive)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Стрик посещений")
        }
    }

    private var isStreakAlive: Bool {
        (homeViewModel.state.streak?.current ?? 0) > 0
    }

    private var accountButton: some View {
        Button {
            if hasAccount {
                isAccountPresented = true
            } else {
                isLoginPresented = true
            }
        } label: {
            Image(systemName: hasAccount
                  ? "person.circle.fill"
                  : "rectangle.portrait.and.arrow.forward")
                .imageScale(.medium)
        }
        .accessibilityLabel(hasAccount ? "Профиль" : "Войти")
    }

    private var hasAccount: Bool {
        sessionViewModel.isAuthenticated || sessionViewModel.hasStoredSession
    }

    private var session: HomeSession {
        HomeSession(
            user: sessionViewModel.user,
            isBootstrapping: sessionViewModel.isBootstrapping,
            hasStoredSession: sessionViewModel.hasStoredSession
        )
    }
}

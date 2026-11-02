//
//  ChatListScreen.swift
//  college-ios-app
//

import SwiftUI

private enum ListPhase: Hashable {
    case loading
    case invite
    case offline
    case error
    case empty
    case content
}

struct ChatListScreen: View {
    @Environment(\.colors) private var colors

    let viewModel: ChatListViewModel
    let onLogin: () -> Void
    var onReconnect: () -> Void = {}

    private var state: ChatListState { viewModel.state }

    var body: some View {
        FillScroll(fills: phase != .content && phase != .invite) {
            Fade(value: phase) { phase in
                body(for: phase)
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .appBackground()
        .navigationTitle("Чаты")
        .refreshable { await viewModel.refresh() }
        .navigationDestination(for: Chat.ID.self) { id in
            ChatScreen(viewModel: viewModel.conversation(for: id))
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
                title: "Чаты группы",
                message: """
                    Переписка с группой, профилем и курсом доступна только вошедшим. \
                    Нужен корпоративный логин и пароль.
                    """,
                onLogin: onLogin
            )

        case .offline:
            ScreenFailure(message: "Нет связи с сервером", onRetry: onReconnect)

        case .error:
            ScreenFailure(
                message: state.error ?? "Не удалось загрузить чаты",
                onRetry: state.isDisabled ? nil : { Task { await viewModel.refresh() } }
            )

        case .empty:
            ScreenPlaceholder {
                Text("Чатов пока нет. Они появляются сами по группе, профилю и английскому")
                    .textStyle(AppType.bodyLarge)
                    .foregroundStyle(colors.onSurfaceVariant)
                    .multilineTextAlignment(.center)
            }

        case .content:
            list
        }
    }

    private var list: some View {
        GlassGroup(spacing: 8) {
            VStack(spacing: 8) {
                ForEach(state.chats) { chat in
                    NavigationLink(value: chat.id) {
                        ChatListRow(chat: chat, userID: state.user?.id ?? "")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var phase: ListPhase {
        switch state.gate {
        case .loading: return .loading
        case .invite: return .invite
        case .offline: return .offline
        case .content: break
        }

        switch phaseOf(
            isLoading: !state.isLoaded,
            error: state.chats.isEmpty ? state.error : nil,
            isEmpty: state.chats.isEmpty
        ) {
        case .loading: return .loading
        case .error: return .error
        case .empty: return .empty
        case .content: return .content
        }
    }
}

#if DEBUG
#Preview {
    let viewModel = ChatListViewModel(repository: MockChatRepository { PreviewMocks.sampleUser })
    viewModel.sync(user: PreviewMocks.sampleUser, isBootstrapping: false)

    return NavigationStack {
        ChatListScreen(viewModel: viewModel, onLogin: {})
    }
    .environment(\.colors, .dark)
}
#endif

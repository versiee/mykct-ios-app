//
//  ChatScreen.swift
//  college-ios-app
//

import PhotosUI
import QuickLook
import SwiftUI

private let prefetchDistance: CGFloat = 800
private let bottomSlack: CGFloat = 240

struct ChatScreen: View {
    @Environment(\.colors) private var colors

    @Bindable var viewModel: ChatViewModel

    @State private var position = ScrollPosition(edge: .bottom)
    @State private var isNearTop = false
    @State private var isAwayFromBottom = false
    @State private var isPickingMedia = false
    @State private var isPickingFile = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var isMembersPresented = false
    @State private var isConfirmingDelete = false
    @State private var deletingSeq: Int?

    private var state: ChatState { viewModel.state }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .appBackground()
            .navigationTitle(state.chat.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isMembersPresented = true
                        viewModel.loadMembers()
                    } label: {
                        Image(systemName: "person.2")
                    }
                    .accessibilityLabel("Участники")
                }
            }
            .sheet(isPresented: $isMembersPresented) {
                MembersSheet(
                    title: state.chat.title,
                    members: state.members,
                    error: state.membersError,
                    onRetry: viewModel.loadMembers
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .onAppear(perform: viewModel.appear)
            .onDisappear(perform: viewModel.disappear)
            .photosPicker(
                isPresented: $isPickingMedia,
                selection: $picked,
                maxSelectionCount: max(viewModel.remainingAttachments, 1),
                matching: .any(of: [.images, .videos])
            )
            .onChange(of: picked) { _, items in
                guard !items.isEmpty else { return }
                picked = []
                for item in items {
                    viewModel.attach { try await ChatPicking.load(item) }
                }
            }
            .fileImporter(
                isPresented: $isPickingFile,
                allowedContentTypes: ChatMediaPreparer.documentTypes,
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    urls.forEach { viewModel.attach(.file($0)) }
                case .failure(let error):
                    viewModel.report(ErrorText.message(for: error) ?? "Не удалось открыть файл")
                }
            }
            .fullScreenCover(item: $viewModel.viewer) { media in
                MediaViewer(
                    media: media,
                    load: viewModel.preview(media, side: 2560),
                    playback: viewModel.playback(for: media)
                )
            }
            .quickLookPreview($viewModel.document)
            .confirmationDialog(
                "Удалить сообщение для всех?",
                isPresented: $isConfirmingDelete,
                titleVisibility: .visible,
                presenting: deletingSeq
            ) { seq in
                Button("Удалить", role: .destructive) { viewModel.delete(seq) }
            } message: { _ in
                Text("Сообщение пропадёт у всех участников, вернуть его нельзя")
            }
            .alert("Не получилось", isPresented: isNoticePresented) {
                Button("Понятно", role: .cancel) {}
            } message: {
                Text(state.notice ?? "")
            }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            Swirl()
                .frame(width: 44, height: 44)

        case .error:
            ScreenFailure(
                message: state.error ?? "Не удалось загрузить сообщения",
                onRetry: viewModel.load
            )
            .padding(.horizontal, Metrics.screenPadding)

        case .empty, .content:
            feed
                .bottomBar { footer }
        }
    }

    // MARK: - Feed

    private var feed: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(viewModel.items) { item in
                    row(item)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
        .scrollDismissesKeyboard(.interactively)
        .onScrollGeometryChange(for: FeedGeometry.self) { geometry in
            let offset = geometry.contentOffset.y + geometry.contentInsets.top
            return FeedGeometry(
                firstSeq: viewModel.state.messages.first?.seq,
                height: geometry.contentSize.height,
                offset: offset,
                isNearTop: offset < prefetchDistance,
                isAwayFromBottom: geometry.contentSize.height - geometry.visibleRect.maxY > bottomSlack
            )
        } action: { old, new in
            if let before = old.firstSeq, let after = new.firstSeq, after < before {
                position.scrollTo(y: new.offset + new.height - old.height)
            }
            if isNearTop != new.isNearTop { isNearTop = new.isNearTop }
            if new.isNearTop { viewModel.loadOlder() }
            if isAwayFromBottom != new.isAwayFromBottom {
                withAnimation(.snappy) { isAwayFromBottom = new.isAwayFromBottom }
                viewModel.setAtBottom(!new.isAwayFromBottom)
            }
        }
        .onChange(of: state.isLoadingOlder) { _, isLoading in
            if !isLoading, isNearTop { viewModel.loadOlder() }
        }
        .overlay {
            if phase == .empty { emptyNote }
        }
        .overlay(alignment: .top) { history }
        .overlay(alignment: .bottomTrailing) {
            if isAwayFromBottom { scrollDownButton }
        }
    }

    @ViewBuilder
    private var history: some View {
        if state.isLoadingOlder {
            Swirl()
                .frame(width: 24, height: 24)
                .padding(10)
                .glassSurface(Circle())
                .padding(.top, 8)
        } else if let error = state.olderError {
            Button(action: viewModel.retryOlder) {
                Label(error, systemImage: "arrow.clockwise")
                    .textStyle(AppType.labelLarge)
                    .foregroundStyle(colors.accentText)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
            .glassSurface(Capsule())
            .padding(.top, 8)
        }
    }

    @ViewBuilder
    private func row(_ item: ChatItem) -> some View {
        switch item {
        case .day(let date):
            DayChip(title: ChatFormat.day(date, now: .now))
                .padding(.vertical, 10)

        case .bubble(let bubble):
            MessageBubble(
                bubble: bubble,
                canDelete: viewModel.isAdmin,
                onRetry: { viewModel.retry(bubble.clientID) },
                onDiscard: { viewModel.discard(bubble.clientID) },
                onDelete: {
                    deletingSeq = bubble.seq
                    isConfirmingDelete = bubble.seq != nil
                },
                onOpen: viewModel.open,
                preview: { viewModel.preview($0, side: 720) },
                openingID: bubble.media.contains { $0.id == viewModel.openingID } ? viewModel.openingID : nil
            )
            .padding(.top, bubble.isFirst ? 6 : 2)
        }
    }

    private var emptyNote: some View {
        VStack(spacing: 10) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 36))

            Text("Сообщений пока нет")
                .textStyle(AppType.bodyLarge)
        }
        .foregroundStyle(colors.onSurfaceVariant)
        .allowsHitTesting(false)
    }

    private var scrollDownButton: some View {
        Button {
            withAnimation(.snappy) { position.scrollTo(edge: .bottom) }
        } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(colors.onSurface)
                .frame(width: 42, height: 42)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassSurface(Circle(), interactive: true)
        .padding(.trailing, 12)
        .padding(.bottom, 12)
        .transition(.scale.combined(with: .opacity))
        .accessibilityLabel("К последним сообщениям")
    }

    // MARK: - Footer

    @ViewBuilder
    private var footer: some View {
        if state.chat.canWrite {
            ChatComposer(
                text: $viewModel.draft,
                limit: viewModel.textLimit,
                drafts: state.drafts,
                preparing: state.preparing,
                canAttach: viewModel.canAttach,
                onPickMedia: { isPickingMedia = true },
                onPickFile: { isPickingFile = true },
                onRemove: viewModel.removeDraft,
                preview: { viewModel.preview($0, side: 192) }
            ) {
                viewModel.send()
                withAnimation(.snappy) { position.scrollTo(edge: .bottom) }
            }
        } else {
            Text("Писать в этот чат могут только администраторы")
                .textStyle(AppType.labelMedium)
                .foregroundStyle(colors.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassSurface(Capsule())
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
        }
    }

    // MARK: - State

    private var phase: Phase {
        phaseOf(
            isLoading: !state.isLoaded && !state.hasContent && state.error == nil,
            error: state.isLoaded || state.hasContent ? nil : state.error,
            isEmpty: state.isLoaded && state.isEmpty
        )
    }

    private var isNoticePresented: Binding<Bool> {
        Binding(
            get: { state.notice != nil },
            set: { presented in if !presented { viewModel.dismissNotice() } }
        )
    }
}

private struct FeedGeometry: Equatable {
    let firstSeq: Int?
    let height: CGFloat
    let offset: CGFloat
    let isNearTop: Bool
    let isAwayFromBottom: Bool
}

#if DEBUG
#Preview {
    NavigationStack {
        ChatScreen(
            viewModel: ChatViewModel(
                chat: ChatMocks.rooms[0],
                userID: PreviewMocks.sampleUser.id,
                isAdmin: false,
                repository: MockChatRepository { PreviewMocks.sampleUser }
            )
        )
    }
    .environment(\.colors, .dark)
}
#endif

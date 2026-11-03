//
//  ChatListViewModel.swift
//  college-ios-app
//

import Foundation

@Observable
final class ChatListViewModel {

    private(set) var state = ChatListState()
    private(set) var visibleChatID: Chat.ID?
    var path: [Chat.ID] = []

    private let repository: ChatRepositoryProtocol
    private let mediaCache: ChatMediaCacheProtocol

    @ObservationIgnored private var conversations: [Chat.ID: ChatViewModel] = [:]
    @ObservationIgnored private var titles: [Chat.ID: String] = [:]
    @ObservationIgnored private var baselines: [Chat.ID: Int] = [:]
    @ObservationIgnored private var counted: [Chat.ID: Set<Int>] = [:]
    private var loadTask: Task<Void, Never>?
    private var eventsTask: Task<Void, Never>?
    private var isActive = true

    init(
        repository: ChatRepositoryProtocol = AppDependencies.chatRepository,
        mediaCache: ChatMediaCacheProtocol = AppDependencies.chatMediaCache
    ) {
        self.repository = repository
        self.mediaCache = mediaCache
    }

    // MARK: - Intents

    func sync(user: User?, isBootstrapping: Bool, hasStoredSession: Bool = false) {
        let previous = state.user?.id

        state.user = user
        state.isBootstrapping = isBootstrapping
        state.hasStoredSession = hasStoredSession

        if let previous, previous != user?.id {
            URLCache.shared.removeAllCachedResponses()
            Task { [mediaCache] in await mediaCache.removeAll() }
        }

        guard let user else {
            clear()
            path = []
            return
        }
        guard previous != user.id else { return }

        clear()
        if previous != nil { path = [] }
        Task { await reload() }
        listen()
    }

    func open(_ chatID: Chat.ID, title: String? = nil) {
        if let title { titles[chatID] = title }
        guard path != [chatID] else { return }
        path = [chatID]
        if !state.chats.contains(where: { $0.id == chatID }) {
            Task { await refresh() }
        }
    }

    func refresh() async {
        guard state.isAuthenticated else { return }
        await reload()
    }

    func resume() {
        guard !isActive else { return }
        isActive = true
        Task { await refresh() }
        listen()
    }

    func suspend() {
        isActive = false
        eventsTask?.cancel()
        eventsTask = nil
    }

    func conversation(for id: Chat.ID) -> ChatViewModel {
        if let conversation = conversations[id] { return conversation }

        conversations = conversations.filter { !$0.value.isIdle }
        let created = ChatViewModel(
            chat: state.chats.first { $0.id == id } ?? .placeholder(id: id, title: titles[id]),
            userID: state.user?.id ?? "",
            isAdmin: state.user?.isAdmin == true,
            repository: repository,
            mediaCache: mediaCache
        ) { [weak self] event in
            self?.apply(event)
        } onVisibility: { [weak self] isVisible in
            self?.setVisible(id, isVisible)
        }
        conversations[id] = created
        return created
    }

    private func setVisible(_ chatID: Chat.ID, _ isVisible: Bool) {
        if isVisible {
            visibleChatID = chatID
            if let index = state.chats.firstIndex(where: { $0.id == chatID }) {
                state.chats[index].unreadCount = 0
            }
        } else if visibleChatID == chatID {
            visibleChatID = nil
        }
    }

    // MARK: - Loading

    private func reload() async {
        loadTask?.cancel()
        let task = Task { await performLoad() }
        loadTask = task
        await task.value
    }

    private func performLoad() async {
        let requester = state.user?.id
        do {
            let chats = try await repository.chats()
            try Task.checkCancellation()
            guard requester != nil, state.user?.id == requester else { return }
            state.chats = chats
            baselines = Dictionary(chats.map { ($0.id, $0.lastSeq) }, uniquingKeysWith: max)
            counted = [:]
            state.error = nil
            state.isDisabled = false
            for chat in chats {
                conversations[chat.id]?.update(chat: chat)
            }
        } catch {
            guard !ErrorText.isCancellation(error), state.user?.id == requester else { return }
            state.isDisabled = ErrorText.isFeatureDisabled(error)
            state.error = ErrorText.message(for: error) ?? "Не удалось загрузить чаты"
        }
        state.isLoaded = true
    }

    // MARK: - Events

    private func listen() {
        guard eventsTask == nil, isActive, state.isAuthenticated else { return }

        eventsTask = Task { [weak self, repository] in
            var failures = 0
            while !Task.isCancelled {
                var isLive = false
                var retryAfter: TimeInterval?
                do {
                    for try await event in repository.events() {
                        if case .ready = event {
                            isLive = true
                            failures = 0
                        }
                        self?.receive(event)
                    }
                } catch {
                    guard !Task.isCancelled, !ErrorText.isFeatureDisabled(error) else { break }
                    if case APIError.rateLimited(_, let seconds) = error { retryAfter = seconds }
                }
                guard !Task.isCancelled else { break }
                if !isLive { failures += 1 }
                try? await Task.sleep(for: ChatBackoff.delay(failures: failures, retryAfter: retryAfter))
            }
            if !Task.isCancelled { self?.eventsTask = nil }
        }
    }

    private func receive(_ event: ChatEvent) {
        apply(event)
        conversations.values.forEach { $0.receive(event) }
    }

    private func apply(_ event: ChatEvent) {
        switch event {
        case .ready(let cursors):
            let known = Dictionary(state.chats.map { ($0.id, $0.lastSeq) }, uniquingKeysWith: max)
            if known != cursors { Task { await reload() } }

        case .message(let message):
            guard !message.isDeleted else { return }
            guard let index = state.chats.firstIndex(where: { $0.id == message.chatID }) else {
                Task { await reload() }
                return
            }
            guard message.seq > baselines[message.chatID, default: 0],
                  counted[message.chatID, default: []].insert(message.seq).inserted
            else { return }

            var chat = state.chats[index]
            if message.seq > (chat.lastMessage?.seq ?? 0) { chat.lastMessage = message }
            chat.lastSeq = max(chat.lastSeq, message.seq)
            if message.sender.id == state.user?.id {
                chat.unreadCount = 0
            } else if state.user?.isAdmin != true, !isOpen(chat.id) {
                chat.unreadCount += 1
            }
            state.chats.remove(at: index)
            state.chats.insert(chat, at: 0)

        case .messageDeleted(let chatID, let seq):
            guard state.chats.contains(where: { $0.id == chatID && $0.lastMessage?.seq == seq }) else { return }
            Task { await reload() }

        case .read(let chatID, let seq):
            guard let index = state.chats.firstIndex(where: { $0.id == chatID }) else { return }
            let unread = max(state.chats[index].lastSeq - seq, 0)
            state.chats[index].unreadCount = min(state.chats[index].unreadCount, unread)
        }
    }

    private func isOpen(_ chatID: Chat.ID) -> Bool {
        visibleChatID == chatID
    }

    private func clear() {
        loadTask?.cancel()
        eventsTask?.cancel()
        eventsTask = nil
        conversations = [:]
        visibleChatID = nil
        state.chats = []
        state.error = nil
        state.isDisabled = false
        state.isLoaded = false
    }
}

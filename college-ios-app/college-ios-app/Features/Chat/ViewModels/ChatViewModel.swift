//
//  ChatViewModel.swift
//  college-ios-app
//

import Foundation

private let maxLength = 4096
private let maxAttachments = 10
private let readDebounce: Duration = .milliseconds(600)
private let formMargin: TimeInterval = 30

@Observable
final class ChatViewModel {

    let chatID: Chat.ID
    let isAdmin: Bool
    private(set) var state: ChatState
    private(set) var isVisible = false
    var draft = ""
    var viewer: BubbleMedia?
    var document: URL?
    private(set) var openingID: String?

    private let userID: String
    private let repository: ChatRepositoryProtocol
    private let mediaCache: ChatMediaCacheProtocol
    private let onEvent: (ChatEvent) -> Void
    private let onVisibility: (Bool) -> Void

    private var loadTask: Task<Void, Never>?
    private var olderTask: Task<Void, Never>?
    private var gapTask: Task<Void, Never>?
    private var sendTask: Task<Void, Never>?
    private var sending: String?
    private var sendGeneration = 0
    private var prepareTasks: [UUID: Task<Void, Never>] = [:]
    private var readTask: Task<Void, Never>?
    private var readSeq = 0
    private var isAtBottom = true
    @ObservationIgnored private var loads: [String: MediaLoad] = [:]

    init(
        chat: Chat,
        userID: String,
        isAdmin: Bool,
        repository: ChatRepositoryProtocol = AppDependencies.chatRepository,
        mediaCache: ChatMediaCacheProtocol = AppDependencies.chatMediaCache,
        onEvent: @escaping (ChatEvent) -> Void = { _ in },
        onVisibility: @escaping (Bool) -> Void = { _ in }
    ) {
        chatID = chat.id
        self.isAdmin = isAdmin
        self.userID = userID
        self.repository = repository
        self.mediaCache = mediaCache
        self.onEvent = onEvent
        self.onVisibility = onVisibility
        state = ChatState(chat: chat)
    }

    var items: [ChatItem] {
        ChatTimeline.items(messages: state.messages, pending: state.pending, userID: userID)
    }

    var textLimit: Int { maxLength }

    var remainingAttachments: Int {
        state.chat.canWrite ? max(maxAttachments - state.drafts.count - state.preparing.count, 0) : 0
    }

    var canAttach: Bool {
        remainingAttachments > 0
    }

    var isIdle: Bool {
        !isVisible && draft.isEmpty && state.pending.isEmpty && state.drafts.isEmpty && state.preparing.isEmpty
    }

    // MARK: - Intents

    func appear() {
        isVisible = true
        isAtBottom = true
        onVisibility(true)
        dropExpiredLinks()
        load()
    }

    func disappear() {
        isVisible = false
        onVisibility(false)
    }

    func setAtBottom(_ isAtBottom: Bool) {
        self.isAtBottom = isAtBottom
        markRead()
    }

    func loadMembers() {
        state.membersError = nil
        Task {
            do {
                state.members = try await repository.members(chatID: chatID)
            } catch {
                guard !ErrorText.isCancellation(error) else { return }
                state.membersError = ErrorText.message(for: error) ?? "Не удалось загрузить участников"
            }
        }
    }

    func update(chat: Chat) {
        state.chat = chat
    }

    func load() {
        loadTask?.cancel()
        state.error = nil
        loadTask = Task {
            do {
                let page = try await repository.messages(chatID: chatID, cursor: .latest)
                try Task.checkCancellation()
                apply(latest: page)
            } catch {
                guard !ErrorText.isCancellation(error) else { return }
                state.error = ErrorText.message(for: error) ?? "Не удалось загрузить сообщения"
            }
        }
    }

    func loadOlder() {
        guard state.isLoaded, state.hasOlder, olderTask == nil, state.olderError == nil,
              let first = state.messages.first?.seq
        else { return }

        state.isLoadingOlder = true
        olderTask = Task {
            do {
                let page = try await repository.messages(chatID: chatID, cursor: .before(first))
                if state.messages.first?.seq == first {
                    state.messages = ChatTimeline.merging(page.messages, into: state.messages)
                    state.hasOlder = page.hasMore
                }
            } catch {
                if !ErrorText.isCancellation(error) {
                    state.olderError = ErrorText.message(for: error) ?? "Не удалось загрузить историю"
                }
            }
            state.isLoadingOlder = false
            olderTask = nil
        }
    }

    func retryOlder() {
        state.olderError = nil
        loadOlder()
    }

    func attach(_ media: PickedMedia) {
        if !canAttach, case .video(let url) = media { try? FileManager.default.removeItem(at: url) }
        attach { media }
    }

    func attach(loading load: @escaping () async throws -> PickedMedia) {
        guard canAttach else {
            state.notice = "Можно прикрепить не больше \(maxAttachments) вложений"
            return
        }

        let id = UUID()
        state.preparing.append(id)
        prepareTasks[id] = Task {
            defer {
                state.preparing.removeAll { $0 == id }
                prepareTasks[id] = nil
            }
            do {
                let draft = try await ChatMediaPreparer.prepare(try await load())
                if Task.isCancelled { remove(draft) } else { state.drafts.append(draft) }
            } catch {
                guard !Task.isCancelled, !ErrorText.isCancellation(error) else { return }
                state.notice = ErrorText.message(for: error) ?? "Не удалось подготовить вложение"
            }
        }
    }

    func removeDraft(_ id: UUID) {
        if let task = prepareTasks.removeValue(forKey: id) {
            task.cancel()
            state.preparing.removeAll { $0 == id }
            return
        }
        state.drafts.filter { $0.id == id }.forEach(remove)
        state.drafts.removeAll { $0.id == id }
    }

    func send() {
        let content = draft.replacingOccurrences(of: "\u{0}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let attachments = state.drafts
        guard state.chat.canWrite,
              !content.isEmpty || !attachments.isEmpty,
              ChatFormat.length(content) <= maxLength
        else { return }

        draft = ""
        state.drafts = []
        let pending = PendingMessage(
            clientID: UUID().uuidString.lowercased(),
            content: content,
            createdAt: .now,
            attachments: attachments
        )
        state.pending.append(pending)
        deliver()
    }

    func retry(_ clientID: String) {
        guard let index = state.pending.firstIndex(where: { $0.clientID == clientID }),
              state.pending[index].failure != nil
        else { return }
        state.pending[index].failure = nil
        deliver()
    }

    func discard(_ clientID: String) {
        guard let pending = state.pending.first(where: { $0.clientID == clientID }) else { return }
        if sending == clientID {
            sendGeneration += 1
            sendTask?.cancel()
            sendTask = nil
            sending = nil
        }
        pending.attachments.forEach(remove)
        state.pending.removeAll { $0.clientID == clientID }
        deliver()
    }

    func delete(_ seq: Int) {
        guard isAdmin,
              let index = state.messages.firstIndex(where: { $0.seq == seq && !$0.isDeleted })
        else { return }

        let original = state.messages[index]
        state.messages[index] = .tombstone(chatID: chatID, seq: seq)

        Task {
            do {
                try await repository.delete(chatID: chatID, seq: seq)
                onEvent(.messageDeleted(chatID: chatID, seq: seq))
            } catch {
                guard !ErrorText.isCancellation(error) else { return }
                if let index = state.messages.firstIndex(where: { $0.seq == seq }) {
                    state.messages[index] = original
                }
                state.notice = ErrorText.message(for: error) ?? "Не удалось удалить сообщение"
            }
        }
    }

    func dismissNotice() {
        state.notice = nil
    }

    func report(_ notice: String) {
        state.notice = notice
    }

    func preview(_ media: BubbleMedia, side: Int) -> MediaLoad {
        let key = "\(media.id)@\(side)"
        if let load = loads[key] { return load }
        let load = MediaLoad(cache: mediaCache, side: side)
        loads[key] = load
        return load
    }

    func playback(for media: BubbleMedia) -> URL? {
        mediaCache.playback(for: media)
    }

    func open(_ media: BubbleMedia) {
        guard media.kind == .file else {
            viewer = media
            return
        }
        guard openingID == nil else { return }
        openingID = media.id
        Task {
            defer { openingID = nil }
            do {
                document = try await mediaCache.file(for: media)
            } catch {
                guard !ErrorText.isCancellation(error) else { return }
                state.notice = ErrorText.message(for: error) ?? "Не удалось открыть файл"
            }
        }
    }

    func receive(_ event: ChatEvent) {
        switch event {
        case .message(let message) where message.chatID == chatID:
            insert(message)
        case .messageDeleted(let id, let seq) where id == chatID:
            insert(.tombstone(chatID: id, seq: seq))
        case .ready:
            guard isVisible else { break }
            dropExpiredLinks()
            load()
        default:
            break
        }
    }

    // MARK: - Timeline

    private func apply(latest page: ChatPage) {
        state.messages = ChatTimeline.refreshed(state.messages, with: page.messages)
        if state.messages.first?.seq == page.messages.first?.seq { state.hasOlder = page.hasMore }
        state.olderError = nil
        state.isLoaded = true
        dropDelivered()
        markRead()
    }

    private func dropExpiredLinks() {
        let now = Date.now
        let isExpired = state.messages.contains { message in
            message.attachments.contains { $0.urlExpiresAt.map { $0 <= now } ?? false }
        }
        guard isExpired else { return }
        state.messages = []
        state.hasOlder = false
        state.isLoaded = false
    }

    private func insert(_ message: ChatMessage) {
        let last = state.messages.last?.seq ?? 0
        if state.hasOlder, let first = state.messages.first?.seq, message.seq < first { return }

        state.messages = ChatTimeline.merging([message], into: state.messages)
        if message.sender.id == userID {
            state.pending.removeAll { $0.clientID == message.clientID }
        }
        if message.seq > last + 1 { fillGap() }
        markRead()
    }

    private func markRead() {
        guard isVisible, isAtBottom, !isAdmin, readTask == nil,
              let newest = state.messages.last?.seq, newest > readSeq
        else { return }

        readTask = Task {
            var delay = readDebounce
            var failures = 0
            while true {
                try? await Task.sleep(for: delay)
                let seq = state.messages.last?.seq ?? 0
                guard isVisible, isAtBottom, seq > readSeq else { break }
                do {
                    try await repository.markRead(chatID: chatID, seq: seq)
                    readSeq = seq
                    failures = 0
                    delay = readDebounce
                    onEvent(.read(chatID: chatID, seq: seq))
                } catch {
                    guard ErrorText.isRetryable(error) else { break }
                    failures += 1
                    var retryAfter: TimeInterval?
                    if case APIError.rateLimited(_, let seconds) = error { retryAfter = seconds }
                    delay = ChatBackoff.delay(failures: failures, retryAfter: retryAfter)
                }
            }
            readTask = nil
        }
    }

    private func fillGap() {
        guard state.isLoaded, gapTask == nil else { return }
        guard ChatTimeline.contiguousEnd(of: state.messages) > 0 else { return load() }

        gapTask = Task {
            var hasMore = true
            while hasMore, !Task.isCancelled {
                let first = state.messages.first?.seq
                let after = ChatTimeline.contiguousEnd(of: state.messages)
                guard let page = try? await repository.messages(chatID: chatID, cursor: .after(after)),
                      state.messages.first?.seq == first,
                      let newest = page.messages.last?.seq, newest > after
                else { break }
                state.messages = ChatTimeline.merging(page.messages, into: state.messages)
                dropDelivered()
                hasMore = page.hasMore
            }
            gapTask = nil
        }
    }

    private func dropDelivered() {
        let delivered = Set(state.messages.filter { $0.sender.id == userID }.map(\.clientID))
        state.pending.removeAll { delivered.contains($0.clientID) }
    }

    // MARK: - Sending

    private func deliver() {
        guard sendTask == nil else { return }
        sendGeneration += 1
        let generation = sendGeneration
        sendTask = Task {
            while sendGeneration == generation, let pending = state.pending.first(where: { $0.failure == nil }) {
                sending = pending.clientID
                await transmit(pending)
            }
            guard sendGeneration == generation else { return }
            sending = nil
            sendTask = nil
        }
    }

    private func transmit(_ pending: PendingMessage) async {
        let clientID = pending.clientID
        do {
            if let wait = pending.retryAt?.timeIntervalSinceNow, wait > 0 {
                try await Task.sleep(for: .seconds(wait))
            }
            var ids: [String] = []
            for attachment in pending.attachments {
                ids.append(try await upload(attachment, of: clientID))
            }
            let message = try await repository.send(
                chatID: chatID,
                clientID: clientID,
                content: pending.content,
                attachmentIDs: ids
            )
            if message.isDeleted {
                pending.attachments.forEach(remove)
            } else {
                keep(pending.attachments, as: ids)
            }
            state.pending.removeAll { $0.clientID == clientID }
            insert(message)
            onEvent(.message(message))
        } catch {
            if let apiError = error as? APIError, apiError.code == "ATTACHMENT_NOT_UPLOADED",
               let index = state.pending.firstIndex(where: { $0.clientID == clientID }) {
                let rejected = Set((apiError.details["attachment_ids"] ?? "").split(separator: ",").map(String.init))
                state.pending[index].uploaded = rejected.isEmpty
                    ? [:]
                    : state.pending[index].uploaded.filter { !rejected.contains($0.value) }
            }
            fail(clientID, with: error)
        }
    }

    private func upload(_ attachment: AttachmentDraft, of clientID: String) async throws -> String {
        let pending = state.pending.first { $0.clientID == clientID }
        if let id = pending?.uploaded[attachment.id] { return id }

        let form: UploadForm
        if let saved = pending?.forms[attachment.id], (saved.expiresAt?.timeIntervalSinceNow ?? 0) > formMargin {
            form = saved
        } else {
            form = try await repository.createAttachment(chatID: chatID, draft: attachment)
            if let index = state.pending.firstIndex(where: { $0.clientID == clientID }) {
                state.pending[index].forms[attachment.id] = form
            }
        }
        try await repository.upload(form, file: attachment.fileURL)
        if let index = state.pending.firstIndex(where: { $0.clientID == clientID }) {
            state.pending[index].uploaded[attachment.id] = form.attachmentID
        }
        return form.attachmentID
    }

    private func remove(_ attachment: AttachmentDraft) {
        try? FileManager.default.removeItem(at: attachment.fileURL)
    }

    private func keep(_ attachments: [AttachmentDraft], as ids: [String]) {
        for (attachment, id) in zip(attachments, ids) {
            mediaCache.store(attachment.fileURL, id: id, name: attachment.name)
        }
    }

    private func fail(_ clientID: String, with error: Error) {
        guard let index = state.pending.firstIndex(where: { $0.clientID == clientID }) else { return }

        if (error as? APIError)?.code == "CHAT_READ_ONLY" {
            state.chat.canWrite = false
        }
        if case APIError.rateLimited(_, let retryAfter?) = error {
            state.pending[index].retryAt = Date.now.addingTimeInterval(retryAfter)
        }
        state.pending[index].failure = ErrorText.isConnectivity(error)
            ? "Нет связи"
            : ErrorText.message(for: error) ?? "Не удалось отправить"
    }
}

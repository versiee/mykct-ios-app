//
//  ChatViewModelTests.swift
//  college-ios-appTests
//

import Foundation
import Synchronization
import Testing
import UIKit
@testable import college_ios_app

private let me = ChatSender(id: "me", name: "Я")

private func message(_ seq: Int, from sender: ChatSender = ChatSender(id: "i24s0102", name: "Анна")) -> ChatMessage {
    ChatMessage(chatID: "c1", seq: seq, clientID: "seed-\(seq)", sender: sender, content: "текст \(seq)", createdAt: .now)
}

private actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

private nonisolated final class FakeMediaCache: ChatMediaCacheProtocol {
    private let failures: Mutex<Int>

    init(failures: Int = 0) {
        self.failures = Mutex(failures)
    }

    func file(for media: BubbleMedia) async throws -> URL {
        guard let url = media.url else { throw ChatMediaError.unreadable }
        return url
    }

    func image(for media: BubbleMedia, side: Int) async throws -> UIImage {
        let fails = failures.withLock { count in
            defer { count = max(count - 1, 0) }
            return count > 0
        }
        if fails { throw ChatMediaError.unreadable }
        return UIImage()
    }

    func poster(for media: BubbleMedia, side: Int) async throws -> UIImage {
        try await image(for: media, side: side)
    }

    func playback(for media: BubbleMedia) -> URL? { media.url }

    func store(_ file: URL, id: String, name: String) {
        try? FileManager.default.removeItem(at: file)
    }

    func trim() async {}

    func removeAll() async {}
}

private func linkedMedia(_ link: String) -> BubbleMedia {
    BubbleMedia(attachment: ChatAttachment(
        id: "a1", kind: .image, mime: "image/jpeg", name: "a.jpg", size: 1, width: nil, height: nil,
        durationMs: nil, thumb: nil, url: URL(string: link), urlExpiresAt: nil
    ))
}

private func page(_ seqs: ClosedRange<Int>, hasMore: Bool) -> ChatPage {
    ChatPage(messages: seqs.map { message($0) }, hasMore: hasMore)
}

private actor FakeChatRepository: ChatRepositoryProtocol {
    private(set) var cursors: [ChatPageCursor] = []
    private(set) var sentClientIDs: [String] = []
    private(set) var deleted: [Int] = []
    private(set) var sentAttachmentIDs: [[String]] = []
    private(set) var uploadedIDs: [String] = []
    private(set) var readMarks: [Int] = []
    private var created = 0
    private var latest: ChatPage
    private var older: ChatPage
    private var newer: ChatPage
    private var sendFailures: [Error]
    private var uploadFailures: [Error]
    private let deleteFailure: Error?
    private let readFailure: Error?
    private let olderGate: Gate?
    private let formLifetime: TimeInterval
    private let uploadDelay: Duration
    private let sendsTombstone: Bool
    private var seq = 100

    init(
        latest: ChatPage = ChatPage(messages: [], hasMore: false),
        older: ChatPage = ChatPage(messages: [], hasMore: false),
        newer: ChatPage = ChatPage(messages: [], hasMore: false),
        sendFailures: [Error] = [],
        uploadFailures: [Error] = [],
        deleteFailure: Error? = nil,
        readFailure: Error? = nil,
        olderGate: Gate? = nil,
        formLifetime: TimeInterval = 900,
        uploadDelay: Duration = .zero,
        sendsTombstone: Bool = false
    ) {
        self.latest = latest
        self.older = older
        self.newer = newer
        self.sendFailures = sendFailures
        self.uploadFailures = uploadFailures
        self.deleteFailure = deleteFailure
        self.readFailure = readFailure
        self.olderGate = olderGate
        self.formLifetime = formLifetime
        self.uploadDelay = uploadDelay
        self.sendsTombstone = sendsTombstone
    }

    func setLatest(_ page: ChatPage) {
        latest = page
    }

    func chats() async throws -> [Chat] { [] }

    func messages(chatID: String, cursor: ChatPageCursor) async throws -> ChatPage {
        cursors.append(cursor)
        switch cursor {
        case .latest:
            return latest
        case .before:
            await olderGate?.wait()
            return older
        case .after:
            return newer
        }
    }

    func send(chatID: String, clientID: String, content: String, attachmentIDs: [String]) async throws -> ChatMessage {
        sentClientIDs.append(clientID)
        sentAttachmentIDs.append(attachmentIDs)
        if !sendFailures.isEmpty { throw sendFailures.removeFirst() }
        seq += 1
        if sendsTombstone { return .tombstone(chatID: chatID, seq: seq) }
        return ChatMessage(chatID: chatID, seq: seq, clientID: clientID, sender: me, content: content, createdAt: .now)
    }

    func createAttachment(chatID: String, draft: AttachmentDraft) async throws -> UploadForm {
        created += 1
        return UploadForm(
            attachmentID: "att-\(created)",
            url: draft.fileURL,
            fields: [:],
            expiresAt: .now.addingTimeInterval(formLifetime)
        )
    }

    func upload(_ form: UploadForm, file: URL) async throws {
        try await Task.sleep(for: uploadDelay)
        uploadedIDs.append(form.attachmentID)
        if !uploadFailures.isEmpty { throw uploadFailures.removeFirst() }
    }

    func markRead(chatID: String, seq: Int) async throws {
        readMarks.append(seq)
        if let readFailure { throw readFailure }
    }

    func members(chatID: String) async throws -> [ChatMember] {
        [ChatMember(id: "i24s0102", name: "Анна", role: "student")]
    }

    func delete(chatID: String, seq: Int) async throws {
        deleted.append(seq)
        if let deleteFailure { throw deleteFailure }
    }

    nonisolated func events() -> AsyncThrowingStream<ChatEvent, Error> {
        AsyncThrowingStream { $0.finish() }
    }
}

private let chat = Chat(id: "c1", kind: .group, title: "ИТ24-11", lastSeq: 3, canWrite: true, unreadCount: 0)

@MainActor
private func model(_ repository: FakeChatRepository, isAdmin: Bool = false) async -> ChatViewModel {
    let viewModel = ChatViewModel(
        chat: chat,
        userID: me.id,
        isAdmin: isAdmin,
        repository: repository,
        mediaCache: FakeMediaCache()
    )
    viewModel.appear()
    await eventually { viewModel.state.isLoaded }
    return viewModel
}

private func scratchFile(_ ext: String) throws -> URL {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).\(ext)")
    try Data(ext.utf8).write(to: file)
    return file
}

@MainActor
private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<400 where !condition() {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@Suite("Экран чата")
@MainActor
struct ChatViewModelTests {

    @Test("Отправка: сначала часики, после ответа сообщение на месте pending")
    func send() async {
        let viewModel = await model(FakeChatRepository())

        viewModel.draft = "  Привет  "
        viewModel.send()

        #expect(viewModel.draft.isEmpty)
        #expect(viewModel.state.pending.map(\.content) == ["Привет"])
        #expect(viewModel.items.last.flatMap { if case .bubble(let bubble) = $0 { bubble.status } else { nil } } == BubbleStatus.sending)

        await eventually { viewModel.state.pending.isEmpty }
        #expect(viewModel.state.pending.isEmpty)
        #expect(viewModel.state.messages.map(\.content) == ["Привет"])
    }

    @Test("Длинный текст не режется молча и не уходит, NUL убирается")
    func textLimit() async {
        let viewModel = await model(FakeChatRepository())

        viewModel.draft = String(repeating: "а", count: 4090) + "👨‍👩‍👧‍👦"
        #expect(viewModel.draft.unicodeScalars.count == 4097)
        viewModel.send()
        #expect(viewModel.state.pending.isEmpty)

        viewModel.draft = "при\u{0}вет"
        viewModel.send()
        #expect(viewModel.state.pending.map(\.content) == ["привет"])
    }

    @Test("Сообщения уходят по очереди: текст не обгоняет вложение, отправленное раньше")
    func sendsInOrder() async throws {
        let repository = FakeChatRepository(uploadDelay: .milliseconds(300))
        let viewModel = await model(repository)

        viewModel.attach(.file(try scratchFile("pdf")))
        await eventually { viewModel.state.drafts.count == 1 }
        viewModel.send()
        viewModel.draft = "смотрите файл выше"
        viewModel.send()
        await eventually { viewModel.state.pending.isEmpty }

        #expect(await repository.sentAttachmentIDs == [["att-1"], []])
        #expect(viewModel.state.messages.map(\.content) == ["", "смотрите файл выше"])
    }

    @Test("Нет сети: failed, повтор с тем же client_id")
    func retrySameClientID() async throws {
        let repository = FakeChatRepository(sendFailures: [APIError.url(URLError(.notConnectedToInternet))])
        let viewModel = await model(repository)

        viewModel.draft = "Привет"
        viewModel.send()
        await eventually { viewModel.state.pending.first?.failure != nil }
        #expect(viewModel.state.pending.first?.failure == "Нет связи")

        let clientID = try #require(viewModel.state.pending.first?.clientID)
        viewModel.retry(clientID)
        await eventually { viewModel.state.pending.isEmpty }

        #expect(await repository.sentClientIDs == [clientID, clientID])
        #expect(viewModel.state.messages.first?.clientID == clientID)
    }

    @Test("429: повтор не раньше Retry-After")
    func retryAfter() async throws {
        let repository = FakeChatRepository(
            sendFailures: [APIError.rateLimited(message: "Слишком часто", retryAfter: 0.3)]
        )
        let viewModel = await model(repository)

        viewModel.draft = "Привет"
        viewModel.send()
        await eventually { viewModel.state.pending.first?.failure != nil }
        #expect(viewModel.state.pending.first?.failure == "Слишком часто")

        let clientID = try #require(viewModel.state.pending.first?.clientID)
        viewModel.retry(clientID)
        try await Task.sleep(for: .milliseconds(100))
        #expect(await repository.sentClientIDs.count == 1)

        await eventually { viewModel.state.pending.isEmpty }
        #expect(await repository.sentClientIDs.count == 2)
    }

    @Test("CHAT_READ_ONLY прячет поле ввода")
    func readOnly() async {
        let repository = FakeChatRepository(
            sendFailures: [APIError.forbidden(code: "CHAT_READ_ONLY", message: "Только администраторы")]
        )
        let viewModel = await model(repository)

        viewModel.draft = "Привет"
        viewModel.send()
        await eventually { viewModel.state.pending.first?.failure != nil }

        #expect(viewModel.state.chat.canWrite == false)
        #expect(viewModel.state.pending.first?.failure == "Только администраторы")
    }

    @Test("Своё событие с тем же client_id заменяет pending")
    func ownEventReplacesPending() async throws {
        let repository = FakeChatRepository(sendFailures: [APIError.server(code: 502)])
        let viewModel = await model(repository)

        viewModel.draft = "Привет"
        viewModel.send()
        await eventually { viewModel.state.pending.first?.failure != nil }
        let clientID = try #require(viewModel.state.pending.first?.clientID)

        viewModel.receive(.message(ChatMessage(chatID: "c1", seq: 1, clientID: clientID, sender: me, content: "Привет")))

        #expect(viewModel.state.pending.isEmpty)
        #expect(viewModel.state.messages.map(\.clientID) == [clientID])
    }

    @Test("Повтор удалённого сообщения: ответ-надгробие снимает pending и ничего не показывает")
    func sendReturnsTombstone() async throws {
        let viewModel = await model(FakeChatRepository(sendsTombstone: true))

        viewModel.attach(.file(try scratchFile("pdf")))
        await eventually { viewModel.state.drafts.count == 1 }
        let file = try #require(viewModel.state.drafts.first?.fileURL)
        viewModel.draft = "удалят"
        viewModel.send()
        await eventually { viewModel.state.pending.isEmpty }

        #expect(viewModel.state.messages.map(\.isDeleted) == [true])
        #expect(viewModel.items.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path()))
    }

    @Test("История вверх идёт от минимального seq, даже если это надгробие")
    func olderFromTombstone() async {
        let repository = FakeChatRepository(
            latest: ChatPage(messages: [.tombstone(chatID: "c1", seq: 51), message(52)], hasMore: true),
            older: ChatPage(messages: [message(50)], hasMore: false)
        )
        let viewModel = await model(repository)

        viewModel.loadOlder()
        await eventually { !viewModel.state.hasOlder }

        #expect(await repository.cursors == [.latest, .before(51)])
        #expect(viewModel.state.messages.map(\.seq) == [50, 51, 52])
    }

    @Test("Переподключение не выбрасывает подгруженную историю")
    func readyKeepsHistory() async {
        let repository = FakeChatRepository(latest: page(151...200, hasMore: true), older: page(101...150, hasMore: true))
        let viewModel = await model(repository)
        viewModel.loadOlder()
        await eventually { viewModel.state.messages.count == 100 }

        viewModel.receive(.ready([:]))
        try? await Task.sleep(for: .milliseconds(200))

        #expect(await repository.cursors == [.latest, .before(151), .latest])
        #expect(viewModel.state.messages.map(\.seq) == Array(101...200))
        #expect(viewModel.state.hasOlder)
    }

    @Test("Страница истории, пришедшая после замены ленты, отбрасывается")
    func staleOlderPageIsDropped() async {
        let gate = Gate()
        let repository = FakeChatRepository(
            latest: page(151...200, hasMore: true),
            older: page(101...150, hasMore: true),
            olderGate: gate
        )
        let viewModel = await model(repository)
        viewModel.loadOlder()

        await repository.setLatest(page(301...350, hasMore: true))
        viewModel.receive(.ready([:]))
        await eventually { viewModel.state.messages.first?.seq == 301 }
        await gate.open()
        await eventually { !viewModel.state.isLoadingOlder }

        #expect(viewModel.state.messages.map(\.seq) == Array(301...350))
        #expect(viewModel.state.hasOlder)
    }

    @Test("Событие через пропуск догружает after_seq")
    func gapFill() async {
        let repository = FakeChatRepository(
            latest: ChatPage(messages: [message(1), message(2), message(3)], hasMore: false),
            newer: ChatPage(messages: [message(4), message(5), message(6)], hasMore: false)
        )
        let viewModel = await model(repository)

        viewModel.receive(.message(message(6)))
        await eventually { viewModel.state.messages.count == 6 }

        #expect(await repository.cursors == [.latest, .after(3)])
        #expect(viewModel.state.messages.map(\.seq) == [1, 2, 3, 4, 5, 6])
    }

    @Test("Удаление админом сразу прячет сообщение, ошибка возвращает его")
    func deleteRollsBack() async {
        let repository = FakeChatRepository(
            latest: ChatPage(messages: [message(1), message(2)], hasMore: false),
            deleteFailure: APIError.forbidden(code: "FORBIDDEN", message: "Только админ")
        )
        let viewModel = await model(repository, isAdmin: true)

        viewModel.delete(2)
        #expect(viewModel.state.messages.last?.isDeleted == true)

        await eventually { viewModel.state.notice != nil }
        #expect(viewModel.state.messages.last?.isDeleted == false)
        #expect(viewModel.state.notice == "Только админ")
    }

    @Test("Вложения: создание, загрузка, затем сообщение с их id")
    func sendsAttachments() async throws {
        let repository = FakeChatRepository()
        let viewModel = await model(repository)
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
        try Data("PDF".utf8).write(to: file)

        viewModel.attach(.file(file))
        await eventually { viewModel.state.drafts.count == 1 }
        viewModel.send()
        await eventually { viewModel.state.pending.isEmpty }

        #expect(await repository.uploadedIDs == ["att-1"])
        #expect(await repository.sentAttachmentIDs == [["att-1"]])
        #expect(viewModel.state.drafts.isEmpty)
    }

    @Test("Подготовка вложения не держит текст и отменяется крестиком")
    func preparingDoesNotBlock() async throws {
        let repository = FakeChatRepository()
        let viewModel = await model(repository)

        viewModel.attach(.file(try scratchFile("pdf")))
        viewModel.draft = "текст"
        viewModel.send()
        #expect(viewModel.state.pending.map(\.content) == ["текст"])

        let id = try #require(viewModel.state.preparing.first)
        viewModel.removeDraft(id)
        #expect(viewModel.state.preparing.isEmpty)
        try await Task.sleep(for: .milliseconds(300))
        #expect(viewModel.state.drafts.isEmpty)
        #expect(await repository.sentAttachmentIDs == [[]])
    }

    @Test("Отправку в полёте можно отменить, очередь идёт дальше")
    func cancelsSending() async throws {
        let repository = FakeChatRepository(uploadDelay: .milliseconds(400))
        let viewModel = await model(repository)

        viewModel.attach(.file(try scratchFile("pdf")))
        await eventually { viewModel.state.drafts.count == 1 }
        viewModel.send()
        let clientID = try #require(viewModel.state.pending.first?.clientID)
        try await Task.sleep(for: .milliseconds(100))
        viewModel.discard(clientID)
        #expect(viewModel.state.pending.isEmpty)

        viewModel.draft = "после отмены"
        viewModel.send()
        await eventually { viewModel.state.pending.isEmpty }
        try await Task.sleep(for: .milliseconds(500))

        #expect(await repository.sentAttachmentIDs == [[]])
        #expect(viewModel.state.messages.map(\.content) == ["после отмены"])
    }

    @Test("Выбор вложений: плитка сразу, ошибка и лишнее - не молча")
    func pickingFeedback() async throws {
        let viewModel = await model(FakeChatRepository())

        viewModel.attach { throw ChatMediaError.unreadable }
        #expect(viewModel.state.preparing.count == 1)
        await eventually { viewModel.state.notice != nil }
        #expect(viewModel.state.notice == "Не удалось прочитать файл")
        #expect(viewModel.state.preparing.isEmpty)
        viewModel.dismissNotice()

        for _ in 0..<4 {
            viewModel.attach(.file(try scratchFile("pdf")))
        }
        await eventually { viewModel.state.drafts.count == 4 }
        #expect(viewModel.remainingAttachments == 6)

        for _ in 0..<7 {
            viewModel.attach(.file(try scratchFile("pdf")))
        }
        await eventually { viewModel.state.drafts.count == 10 }
        #expect(viewModel.state.notice == "Можно прикрепить не больше 10 вложений")
        #expect(viewModel.remainingAttachments == 0)
    }

    @Test("Отправленный и убранный черновики не остаются во временной папке")
    func draftFilesAreRemoved() async throws {
        let viewModel = await model(FakeChatRepository())

        viewModel.attach(.file(try scratchFile("pdf")))
        await eventually { viewModel.state.drafts.count == 1 }
        let sent = try #require(viewModel.state.drafts.first?.fileURL)
        viewModel.send()
        await eventually { viewModel.state.pending.isEmpty }

        viewModel.attach(.file(try scratchFile("pdf")))
        await eventually { viewModel.state.drafts.count == 1 }
        let removed = try #require(viewModel.state.drafts.first)
        viewModel.removeDraft(removed.id)

        #expect(!FileManager.default.fileExists(atPath: sent.path()))
        #expect(!FileManager.default.fileExists(atPath: removed.fileURL.path()))
    }

    @Test("ATTACHMENT_NOT_UPLOADED: заново грузятся только названные вложения, в ту же форму")
    func reuploadsAfterConflict() async throws {
        let repository = FakeChatRepository(sendFailures: [
            APIError.api(
                code: "ATTACHMENT_NOT_UPLOADED",
                message: "Загрузите файл заново",
                status: 409,
                details: ["attachment_ids": "att-2"]
            ),
        ])
        let viewModel = await model(repository)
        for _ in 0..<2 {
            viewModel.attach(.file(try scratchFile("txt")))
        }
        await eventually { viewModel.state.drafts.count == 2 }
        viewModel.send()
        await eventually { viewModel.state.pending.first?.failure != nil }
        #expect(viewModel.state.pending.first?.failure == "Загрузите файл заново")

        viewModel.retry(try #require(viewModel.state.pending.first?.clientID))
        await eventually { viewModel.state.pending.isEmpty }

        #expect(await repository.uploadedIDs == ["att-1", "att-2", "att-2"])
        #expect(await repository.sentAttachmentIDs == [["att-1", "att-2"], ["att-1", "att-2"]])
    }

    @Test("Обрыв загрузки: повтор грузит в ту же форму, после её срока - новая заявка", arguments: [
        (900.0, ["att-1", "att-1"]),
        (0.0, ["att-1", "att-2"]),
    ])
    func reusesUploadForm(lifetime: TimeInterval, uploads: [String]) async throws {
        let repository = FakeChatRepository(uploadFailures: [URLError(.networkConnectionLost)], formLifetime: lifetime)
        let viewModel = await model(repository)

        viewModel.attach(.file(try scratchFile("pdf")))
        await eventually { viewModel.state.drafts.count == 1 }
        viewModel.send()
        await eventually { viewModel.state.pending.first?.failure != nil }
        #expect(viewModel.state.pending.first?.failure == "Нет связи")

        viewModel.retry(try #require(viewModel.state.pending.first?.clientID))
        await eventually { viewModel.state.pending.isEmpty }

        #expect(await repository.uploadedIDs == uploads)
    }

    @Test("Прочтение: отметка последнего seq один раз, у админа - никогда")
    func marksRead() async throws {
        let repository = FakeChatRepository(latest: ChatPage(messages: [message(1), message(2)], hasMore: false))
        let viewModel = await model(repository)

        try await Task.sleep(for: .milliseconds(900))
        #expect(await repository.readMarks == [2])

        viewModel.setAtBottom(false)
        viewModel.receive(.message(message(3)))
        try await Task.sleep(for: .milliseconds(900))
        #expect(await repository.readMarks == [2])

        viewModel.setAtBottom(true)
        try await Task.sleep(for: .milliseconds(900))
        #expect(await repository.readMarks == [2, 3])

        let adminRepository = FakeChatRepository(latest: ChatPage(messages: [message(1)], hasMore: false))
        _ = await model(adminRepository, isAdmin: true)
        try await Task.sleep(for: .milliseconds(900))
        #expect(await adminRepository.readMarks.isEmpty)
    }

    @Test("Прочтение: 4xx не повторяется до нового сообщения, на 429 ждёт Retry-After")
    func readBackoff() async throws {
        let missing = FakeChatRepository(
            latest: ChatPage(messages: [message(1), message(2)], hasMore: false),
            readFailure: APIError.api(code: "CHAT_NOT_FOUND", message: "Чат не найден", status: 404)
        )
        let viewModel = await model(missing)
        try await Task.sleep(for: .milliseconds(1500))
        #expect(await missing.readMarks == [2])

        viewModel.receive(.message(message(3)))
        try await Task.sleep(for: .milliseconds(900))
        #expect(await missing.readMarks == [2, 3])

        let limited = FakeChatRepository(
            latest: ChatPage(messages: [message(1)], hasMore: false),
            readFailure: APIError.rateLimited(message: nil, retryAfter: 30)
        )
        _ = await model(limited)
        try await Task.sleep(for: .milliseconds(1500))
        #expect(await limited.readMarks == [1])
    }

    @Test("Повторный вход: отметка уходит, даже если в прошлый раз лента была прокручена вверх")
    func readAfterReentry() async throws {
        let repository = FakeChatRepository(latest: ChatPage(messages: [message(1), message(2)], hasMore: false))
        let viewModel = await model(repository)
        try await Task.sleep(for: .milliseconds(900))

        viewModel.setAtBottom(false)
        viewModel.disappear()
        viewModel.receive(.message(message(3)))
        viewModel.appear()
        try await Task.sleep(for: .milliseconds(900))

        #expect(await repository.readMarks == [2, 3])
    }

    @Test("Превью: ошибка видна, повтор загружает заново")
    func previewRetry() async throws {
        let viewModel = ChatViewModel(
            chat: chat,
            userID: me.id,
            isAdmin: false,
            repository: FakeChatRepository(),
            mediaCache: FakeMediaCache(failures: 1)
        )
        let media = BubbleMedia(attachment: ChatAttachment(
            id: "a1", kind: .image, mime: "image/jpeg", name: "a.jpg", size: 1, width: nil, height: nil,
            durationMs: nil, thumb: nil, url: URL(string: "https://media.test/a1.jpg"), urlExpiresAt: nil
        ))
        let load = viewModel.preview(media, side: 720)
        #expect(viewModel.preview(media, side: 720) === load)

        load.start(media)
        await eventually { load.isFailed }
        #expect(load.image == nil)

        load.retry(media)
        await eventually { load.image != nil }
        #expect(!load.isFailed)
    }

    @Test("Превью на протухшей ссылке грузится заново, когда ссылка сменилась")
    func previewRetriesFreshLink() async {
        let viewModel = ChatViewModel(
            chat: chat,
            userID: me.id,
            isAdmin: false,
            repository: FakeChatRepository(),
            mediaCache: FakeMediaCache(failures: 1)
        )
        let stale = linkedMedia("https://media.test/a1.jpg?sig=old")
        let load = viewModel.preview(stale, side: 720)

        load.start(stale)
        await eventually { load.isFailed }
        load.start(stale)
        #expect(load.isFailed)

        load.start(linkedMedia("https://media.test/a1.jpg?sig=new"))
        await eventually { load.image != nil }
        #expect(!load.isFailed)
    }

    @Test("Чат с протухшими ссылками при входе загружается начисто")
    func expiredLinksReload() async {
        let expired = ChatAttachment(
            id: "a1", kind: .image, mime: "image/jpeg", name: "a.jpg", size: 1, width: nil, height: nil,
            durationMs: nil, thumb: nil, url: URL(string: "https://media.test/a1.jpg"),
            urlExpiresAt: .now.addingTimeInterval(-60)
        )
        var old = message(10)
        old.attachments = [expired]
        let repository = FakeChatRepository(
            latest: ChatPage(messages: [old, message(11)], hasMore: true),
            older: ChatPage(messages: [message(9)], hasMore: false)
        )
        let viewModel = await model(repository)
        viewModel.loadOlder()
        await eventually { viewModel.state.messages.first?.seq == 9 }
        await repository.setLatest(page(11...12, hasMore: true))

        viewModel.disappear()
        viewModel.appear()
        await eventually { viewModel.state.messages.last?.seq == 12 }

        #expect(viewModel.state.messages.map(\.seq) == [11, 12])
        #expect(viewModel.state.hasOlder)
    }

    @Test("Не админ ничего не удаляет")
    func studentCannotDelete() async {
        let repository = FakeChatRepository(latest: ChatPage(messages: [message(1)], hasMore: false))
        let viewModel = await model(repository)

        viewModel.delete(1)

        #expect(viewModel.state.messages.first?.isDeleted == false)
        #expect(await repository.deleted.isEmpty)
    }
}

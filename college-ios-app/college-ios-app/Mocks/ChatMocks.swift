//
//  ChatMocks.swift
//  college-ios-app
//

#if DEBUG
import Foundation

actor MockChatRepository: ChatRepositoryProtocol {

    private let currentUser: @Sendable () async -> User?
    private let delay: Duration
    private let chatter: Duration
    private var rooms: [Chat]
    private var history: [String: [ChatMessage]]
    private var subscribers: [UUID: AsyncThrowingStream<ChatEvent, Error>.Continuation] = [:]
    private var failed: Set<String> = []
    private var uploads: [String: ChatAttachment] = [:]
    private var tick = 0

    init(
        delay: Duration = .milliseconds(350),
        chatter: Duration = .seconds(15),
        now: Date = .now,
        currentUser: @escaping @Sendable () async -> User?
    ) {
        self.delay = delay
        self.chatter = chatter
        self.currentUser = currentUser
        rooms = ChatMocks.rooms
        history = ChatMocks.history(now: now)
    }

    func chats() async throws -> [Chat] {
        try? await Task.sleep(for: delay)
        let isAdmin = await currentUser()?.isAdmin == true
        return ChatMocks.ordered(rooms.map { summary(of: $0, isAdmin: isAdmin) })
    }

    func messages(chatID: String, cursor: ChatPageCursor) async throws -> ChatPage {
        try? await Task.sleep(for: cursor == .latest ? delay : delay * 3)
        guard let all = history[chatID] else { throw ChatMocks.notFound }
        if cursor == .latest, let index = rooms.firstIndex(where: { $0.id == chatID }) {
            rooms[index].unreadCount = 0
        }
        return ChatMocks.page(of: all, cursor: cursor, limit: 50)
    }

    func send(chatID: String, clientID: String, content: String, attachmentIDs: [String]) async throws -> ChatMessage {
        try? await Task.sleep(for: .milliseconds(600))
        let user = await currentUser()
        guard let room = rooms.first(where: { $0.id == chatID }) else { throw ChatMocks.notFound }

        let sender = ChatSender(id: user?.id ?? "", name: user?.username ?? "")
        if let sent = history[chatID]?.first(where: { $0.clientID == clientID && $0.sender.id == sender.id }) {
            return sent
        }
        guard room.kind != .course || user?.isAdmin == true else {
            throw APIError.forbidden(code: "CHAT_READ_ONLY", message: "Писать в этот чат могут только администраторы")
        }

        let text = content.lowercased()
        if text.contains("ошибка"), failed.insert(clientID).inserted {
            throw APIError.url(URLError(.notConnectedToInternet))
        }
        if text.contains("лимит"), failed.insert(clientID).inserted {
            throw APIError.rateLimited(message: "Слишком часто, подождите пару секунд", retryAfter: 3)
        }

        let message = ChatMessage(
            chatID: chatID,
            seq: nextSeq(in: chatID),
            clientID: clientID,
            sender: sender,
            content: content,
            createdAt: .now,
            attachments: attachmentIDs.compactMap { uploads[$0] }
        )
        history[chatID, default: []].append(message)
        publish(.message(message))
        return message
    }

    func createAttachment(chatID: String, draft: AttachmentDraft) async throws -> UploadForm {
        try? await Task.sleep(for: delay)
        let id = UUID().uuidString.lowercased()
        uploads[id] = ChatAttachment(
            id: id,
            kind: draft.kind,
            mime: "",
            name: draft.name,
            size: draft.size,
            width: draft.width,
            height: draft.height,
            durationMs: draft.durationMs,
            thumb: draft.thumb,
            url: draft.fileURL,
            urlExpiresAt: nil
        )
        return UploadForm(attachmentID: id, url: draft.fileURL, fields: [:])
    }

    func upload(_ form: UploadForm, file: URL) async throws {
        try? await Task.sleep(for: delay * 2)
    }

    func delete(chatID: String, seq: Int) async throws {
        try? await Task.sleep(for: delay)
        guard await currentUser()?.isAdmin == true else {
            throw APIError.forbidden(code: "FORBIDDEN", message: "Удалять сообщения может только администратор")
        }
        guard let index = history[chatID]?.firstIndex(where: { $0.seq == seq }) else {
            throw APIError.api(code: "MESSAGE_NOT_FOUND", message: "Сообщение не найдено", status: 404)
        }
        history[chatID]?[index] = .tombstone(chatID: chatID, seq: seq)
        publish(.messageDeleted(chatID: chatID, seq: seq))
    }

    func markRead(chatID: String, seq: Int) async throws {
        if let index = rooms.firstIndex(where: { $0.id == chatID }) {
            rooms[index].unreadCount = 0
        }
    }

    func members(chatID: String) async throws -> [ChatMember] {
        try? await Task.sleep(for: delay)
        let senders = (history[chatID] ?? []).map(\.sender).filter { !$0.id.isEmpty && $0.id != ChatMocks.office.id }
        let unique = Dictionary(senders.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }).values
        return unique
            .map { ChatMember(id: $0.id, name: $0.name, role: "student") }
            .sorted { $0.name < $1.name }
    }

    nonisolated func events() -> AsyncThrowingStream<ChatEvent, Error> {
        let (stream, continuation) = AsyncThrowingStream<ChatEvent, Error>.makeStream()
        let id = UUID()
        let feed = Task { await self.serve(id, continuation) }
        continuation.onTermination = { _ in
            feed.cancel()
            Task { await self.drop(id) }
        }
        return stream
    }

    // MARK: - Stream

    private func serve(_ id: UUID, _ continuation: AsyncThrowingStream<ChatEvent, Error>.Continuation) async {
        subscribers[id] = continuation
        continuation.yield(.ready(history.mapValues { $0.last?.seq ?? 0 }))

        while !Task.isCancelled {
            try? await Task.sleep(for: chatter)
            guard !Task.isCancelled else { return }
            postChatter()
        }
    }

    private func drop(_ id: UUID) {
        subscribers[id] = nil
    }

    private func postChatter() {
        tick += 1
        let chatID = tick.isMultiple(of: 3) ? ChatMocks.profileID : ChatMocks.groupID
        let message = ChatMessage(
            chatID: chatID,
            seq: nextSeq(in: chatID),
            clientID: UUID().uuidString.lowercased(),
            sender: ChatMocks.classmates[tick % ChatMocks.classmates.count],
            content: ChatMocks.chatter[tick % ChatMocks.chatter.count],
            createdAt: .now
        )
        history[chatID, default: []].append(message)
        if let index = rooms.firstIndex(where: { $0.id == chatID }) {
            rooms[index].unreadCount += 1
        }
        publish(.message(message))
    }

    private func publish(_ event: ChatEvent) {
        subscribers.values.forEach { $0.yield(event) }
    }

    // MARK: - Helpers

    private func nextSeq(in chatID: String) -> Int {
        (history[chatID]?.last?.seq ?? 0) + 1
    }

    private func summary(of room: Chat, isAdmin: Bool) -> Chat {
        var chat = room
        let messages = history[room.id] ?? []
        chat.lastSeq = messages.last?.seq ?? 0
        chat.lastMessage = messages.last { !$0.isDeleted }
        chat.canWrite = room.kind != .course || isAdmin
        chat.unreadCount = isAdmin ? 0 : room.unreadCount
        return chat
    }
}

nonisolated enum ChatMocks {

    static let groupID = "6f1c2a8e-0000-4000-8000-000000000001"
    static let courseID = "6f1c2a8e-0000-4000-8000-000000000002"
    static let profileID = "6f1c2a8e-0000-4000-8000-000000000003"
    static let englishID = "6f1c2a8e-0000-4000-8000-000000000004"

    static let notFound = APIError.api(code: "CHAT_NOT_FOUND", message: "Чат не найден", status: 404)

    static let me = ChatSender(id: PreviewMocks.sampleUser.id, name: PreviewMocks.sampleUser.username)
    static let office = ChatSender(id: PreviewMocks.admin.id, name: PreviewMocks.admin.username)

    static let classmates = [
        ChatSender(id: "i24s0102", name: "Петрова Анна Сергеевна"),
        ChatSender(id: "i24s0117", name: "Смирнов Дмитрий Алексеевич"),
        ChatSender(id: "i24s0125", name: "Кузнецова Мария Олеговна"),
        ChatSender(id: "i24s0133", name: "Соколов Артём Игоревич"),
        ChatSender(id: "i24s0148", name: "Волкова Елизавета Павловна"),
    ]

    static let rooms = [
        Chat(id: groupID, kind: .group, title: "ИТ24-11", lastSeq: 0, canWrite: true, unreadCount: 3),
        Chat(id: courseID, kind: .course, title: "3 курс · ИТ24", lastSeq: 0, canWrite: false, unreadCount: 1),
        Chat(id: profileID, kind: .profile, title: "Профиль BE · ИТ24", lastSeq: 0, canWrite: true, unreadCount: 0),
        Chat(id: englishID, kind: .english, title: "Английский B1.21", lastSeq: 0, canWrite: true, unreadCount: 0),
    ]

    static let chatter = [
        "Кто-нибудь понял, что задали по базам?",
        "Скиньте, пожалуйста, методичку по ОС",
        "Пара в 305 или перенесли?",
        "Я опоздаю минут на десять, предупредите преподавателя",
        "Спасибо!",
        "Завтра консультация в 14:20, не забудьте",
    ]

    static func history(now: Date) -> [String: [ChatMessage]] {
        [
            groupID: messages(in: groupID, count: 120, people: classmates + [me], step: 37, now: now),
            courseID: announcements(now: now),
            profileID: messages(in: profileID, count: 18, people: Array(classmates.prefix(3)) + [me], step: 95, now: now - 5_400),
            englishID: [],
        ]
    }

    static func ordered(_ chats: [Chat]) -> [Chat] {
        chats.sorted { left, right in
            switch (left.lastMessage?.createdAt, right.lastMessage?.createdAt) {
            case let (left?, right?): left > right
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): left.title < right.title
            }
        }
    }

    static func page(of all: [ChatMessage], cursor: ChatPageCursor, limit: Int) -> ChatPage {
        switch cursor {
        case .latest:
            return ChatPage(messages: Array(all.suffix(limit)), hasMore: all.count > limit)
        case .before(let seq):
            let older = all.filter { $0.seq < seq }
            return ChatPage(messages: Array(older.suffix(limit)), hasMore: older.count > limit)
        case .after(let seq):
            let newer = all.filter { $0.seq > seq }
            return ChatPage(messages: Array(newer.prefix(limit)), hasMore: newer.count > limit)
        }
    }

    // MARK: - Seed

    private static let runs = [2, 1, 3, 1, 2, 1, 1, 4, 2, 1]

    private static let phrases = [
        "Всем привет!",
        "Кто знает, во сколько завтра первая пара?",
        "В 9:00, у Сергеевой в 305",
        "Спасибо",
        "Ребята, лабораторную по базам сдаём до пятницы, не забудьте приложить скрипты миграций",
        "А отчёт нужен печатный или можно скинуть в облако?",
        "Можно в облако, она вчера сказала",
        "Ок",
        "Кто идёт в столовую?",
        "Я, через пять минут у входа",
        "Скиньте, пожалуйста, фото доски с последней пары, я не успел переписать формулы",
        "Сейчас",
        "Отправил в облако, папка «Математика»",
        "Напоминаю: в четверг замена, вместо физры будет информатика",
        "Опять?",
        "Да, преподаватель на конференции",
        "Кто-нибудь разобрался с заданием по ОС? У меня процессы не завершаются после SIGTERM",
        "Надо обработчик сигнала повесить и в нём закрывать дескрипторы, потом exit",
        "Точно, спасибо!",
        "Не за что",
        "Завтра консультация по курсовой в 14:20",
        "Записываемся у старосты",
        "👍",
        "А кто староста в этом семестре?",
        "Аня",
        "Да, я. Пишите в личку, если что",
    ]

    private static func messages(
        in chatID: String,
        count: Int,
        people: [ChatSender],
        step: Int,
        now: Date
    ) -> [ChatMessage] {
        authors(count: count, people: people).enumerated().map { offset, sender in
            let seq = offset + 1
            let created = now.addingTimeInterval(-TimeInterval((count - seq) * step * 60))

            if chatID == groupID, seq == 57 || seq == 88 {
                return .tombstone(chatID: chatID, seq: seq)
            }

            return ChatMessage(
                chatID: chatID,
                seq: seq,
                clientID: "seed-\(chatID.suffix(4))-\(seq)",
                sender: sender,
                content: chatID == groupID && seq == 75 ? "" : phrases[(seq * 7) % phrases.count],
                createdAt: created,
                attachments: chatID == groupID && (seq == 75 || seq == 100) ? [attachment(seq: seq)] : []
            )
        }
    }

    private static func authors(count: Int, people: [ChatSender]) -> [ChatSender] {
        var result: [ChatSender] = []
        var turn = 0
        while result.count < count {
            let person = people[(turn * 5 + turn / 3) % people.count]
            result += Array(repeating: person, count: runs[turn % runs.count])
            turn += 1
        }
        return Array(result.prefix(count))
    }

    private static func announcements(now: Date) -> [ChatMessage] {
        let texts = [
            "Добро пожаловать в чат курса. Здесь публикуются объявления учебной части.",
            "Расписание сессии появится в приложении до конца месяца.",
            "В пятницу в 12:00 общее собрание курса в актовом зале, явка обязательна.",
            "Напоминаем: справки об обучении выдаются в 204 кабинете по вторникам и четвергам.",
            "С понедельника меняется время третьей пары: 12:40 - 14:10.",
            "Документы на стипендию принимаются до 15 числа.",
        ]
        return texts.enumerated().map { offset, text in
            ChatMessage(
                chatID: courseID,
                seq: offset + 1,
                clientID: "seed-course-\(offset + 1)",
                sender: office,
                content: text,
                createdAt: now.addingTimeInterval(-TimeInterval((texts.count - offset) * 86_400 + 3_600))
            )
        }
    }

    private static func attachment(seq: Int) -> ChatAttachment {
        ChatAttachment(
            id: "attachment-\(seq)",
            kind: seq == 75 ? .file : .image,
            mime: seq == 75 ? "application/pdf" : "image/jpeg",
            name: seq == 75 ? "Методичка.pdf" : "IMG_0001.jpg",
            size: 734_003,
            width: seq == 75 ? nil : 1280,
            height: seq == 75 ? nil : 960,
            durationMs: nil,
            thumb: nil,
            url: nil,
            urlExpiresAt: nil
        )
    }
}
#endif

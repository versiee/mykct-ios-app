//
//  ChatListViewModelTests.swift
//  college-ios-appTests
//

import Foundation
import Synchronization
import Testing
import UIKit
@testable import college_ios_app

private actor FakeListRepository: ChatRepositoryProtocol {
    nonisolated let stream: AsyncThrowingStream<ChatEvent, Error>
    nonisolated let feed: AsyncThrowingStream<ChatEvent, Error>.Continuation
    nonisolated let subscriptions = Mutex(0)
    private let rooms: [Chat]

    init(rooms: [Chat]) {
        (stream, feed) = AsyncThrowingStream<ChatEvent, Error>.makeStream()
        self.rooms = rooms
    }

    func chats() async throws -> [Chat] { rooms }

    func messages(chatID: String, cursor: ChatPageCursor) async throws -> ChatPage {
        ChatPage(messages: [], hasMore: false)
    }

    func send(chatID: String, clientID: String, content: String, attachmentIDs: [String]) async throws -> ChatMessage {
        throw APIError.url(URLError(.notConnectedToInternet))
    }

    func createAttachment(chatID: String, draft: AttachmentDraft) async throws -> UploadForm {
        throw APIError.cancelled
    }

    func upload(_ form: UploadForm, file: URL) async throws {}

    func markRead(chatID: String, seq: Int) async throws {}

    func members(chatID: String) async throws -> [ChatMember] { [] }

    func delete(chatID: String, seq: Int) async throws {}

    nonisolated func events() -> AsyncThrowingStream<ChatEvent, Error> {
        subscriptions.withLock { $0 += 1 }
        return stream
    }
}

private nonisolated final class FakeMediaCache: ChatMediaCacheProtocol {
    let wipes = Mutex(0)

    func file(for media: BubbleMedia) async throws -> URL { throw ChatMediaError.unreadable }
    func image(for media: BubbleMedia, side: Int) async throws -> UIImage { UIImage() }
    func poster(for media: BubbleMedia, side: Int) async throws -> UIImage { UIImage() }
    func playback(for media: BubbleMedia) -> URL? { nil }
    func store(_ file: URL, id: String, name: String) {}
    func trim() async {}
    func removeAll() async { wipes.withLock { $0 += 1 } }
}

private func user(_ id: String, role: String = "student") -> User {
    User(id: id, username: id, role: role, academicGroup: "ИТ24-11", profile: nil, subgroup: nil, englishGroup: nil)
}

private func message(_ seq: Int, in chatID: String, from sender: String) -> ChatMessage {
    ChatMessage(chatID: chatID, seq: seq, clientID: "c\(seq)", sender: ChatSender(id: sender, name: sender), content: "текст")
}

private let rooms = [
    Chat(id: "group", kind: .group, title: "ИТ24-11", lastSeq: 5, canWrite: true, unreadCount: 0,
         lastMessage: message(5, in: "group", from: "i24s0102")),
    Chat(id: "profile", kind: .profile, title: "Профиль BE", lastSeq: 3, canWrite: true, unreadCount: 0,
         lastMessage: message(3, in: "profile", from: "i24s0102")),
]

@MainActor
private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<400 where !condition() {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@MainActor
private func loaded(
    as current: User,
    mediaCache: FakeMediaCache = FakeMediaCache()
) async -> (ChatListViewModel, FakeListRepository) {
    let repository = FakeListRepository(rooms: rooms)
    let viewModel = ChatListViewModel(repository: repository, mediaCache: mediaCache)
    viewModel.sync(user: current, isBootstrapping: false)
    await eventually { viewModel.state.isLoaded }
    return (viewModel, repository)
}

@Suite("Список чатов")
@MainActor
struct ChatListViewModelTests {

    @Test("Входящее поднимает чат наверх и добавляет непрочитанное")
    func incomingMovesChatUp() async {
        let (viewModel, repository) = await loaded(as: user("me"))

        repository.feed.yield(.message(message(4, in: "profile", from: "i24s0117")))
        await eventually { viewModel.state.chats.first?.id == "profile" }

        #expect(viewModel.state.chats.map(\.id) == ["profile", "group"])
        #expect(viewModel.state.chats.first?.unreadCount == 1)
        #expect(viewModel.state.chats.first?.lastMessage?.seq == 4)
        #expect(viewModel.state.unreadTotal == 1)
    }

    @Test("События не по порядку: каждое чужое считается один раз, последнее - самое новое")
    func outOfOrderUnread() async {
        let (viewModel, repository) = await loaded(as: user("me"))

        repository.feed.yield(.message(message(7, in: "group", from: "i24s0117")))
        repository.feed.yield(.message(message(6, in: "group", from: "i24s0125")))
        repository.feed.yield(.message(message(6, in: "group", from: "i24s0125")))
        repository.feed.yield(.message(message(4, in: "group", from: "i24s0125")))
        await eventually { viewModel.state.chats.first { $0.id == "group" }?.unreadCount == 2 }
        try? await Task.sleep(for: .milliseconds(50))

        let group = viewModel.state.chats.first { $0.id == "group" }
        #expect(group?.unreadCount == 2)
        #expect(group?.lastSeq == 7)
        #expect(group?.lastMessage?.seq == 7)
    }

    @Test("Выход и смена пользователя стирают медиа чатов, старт - нет")
    func signOutWipesMedia() async {
        let cache = FakeMediaCache()
        let (viewModel, _) = await loaded(as: user("me"), mediaCache: cache)
        viewModel.sync(user: user("me"), isBootstrapping: false, hasStoredSession: true)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(cache.wipes.withLock { $0 } == 0)

        viewModel.sync(user: user("other"), isBootstrapping: false)
        viewModel.sync(user: nil, isBootstrapping: false)
        await eventually { cache.wipes.withLock { $0 } == 2 }
        #expect(cache.wipes.withLock { $0 } == 2)
        #expect(viewModel.state.chats.isEmpty)
    }

    @Test("FEATURE_DISABLED останавливает переподключение, обычный обрыв - нет")
    func reconnectLoop() async throws {
        let (disabled, disabledFeed) = await loaded(as: user("me"))
        await eventually { disabledFeed.subscriptions.withLock { $0 } == 1 }
        disabledFeed.feed.finish(throwing: APIError.api(code: "FEATURE_DISABLED", message: "Выключено", status: 503))

        let (closed, closedFeed) = await loaded(as: user("me"))
        await eventually { closedFeed.subscriptions.withLock { $0 } == 1 }
        closedFeed.feed.finish()

        try await Task.sleep(for: .milliseconds(1500))
        #expect(disabledFeed.subscriptions.withLock { $0 } == 1)
        #expect(closedFeed.subscriptions.withLock { $0 } >= 2)
        _ = (disabled, closed)
    }

    @Test("Своё сообщение и сообщения у админа не копят непрочитанные")
    func ownAndAdminStayRead() async {
        let (student, studentFeed) = await loaded(as: user("me"))
        studentFeed.feed.yield(.message(message(4, in: "profile", from: "me")))
        await eventually { student.state.chats.first?.id == "profile" }
        #expect(student.state.unreadTotal == 0)

        let (admin, adminFeed) = await loaded(as: user("admin1", role: "admin"))
        adminFeed.feed.yield(.message(message(4, in: "profile", from: "i24s0117")))
        await eventually { admin.state.chats.first?.id == "profile" }
        #expect(admin.state.unreadTotal == 0)
    }

    @Test("Прочтение с другого устройства: непрочитанные - last_seq минус отметка")
    func readFromOtherDevice() async {
        let (viewModel, repository) = await loaded(as: user("me"))
        for seq in 6...9 {
            repository.feed.yield(.message(message(seq, in: "group", from: "i24s0117")))
        }
        await eventually { viewModel.state.chats.first { $0.id == "group" }?.unreadCount == 4 }

        repository.feed.yield(.read(chatID: "group", seq: 8))
        await eventually { viewModel.state.chats.first { $0.id == "group" }?.unreadCount == 1 }
        #expect(viewModel.state.chats.first { $0.id == "group" }?.unreadCount == 1)

        repository.feed.yield(.message(message(10, in: "group", from: "me")))
        await eventually { viewModel.state.chats.first { $0.id == "group" }?.lastSeq == 10 }
        #expect(viewModel.state.chats.first { $0.id == "group" }?.unreadCount == 0)
    }

    @Test("Открытие чата гасит его бейдж, даже если сообщения пришли без перезагрузки списка")
    func openingClearsBadge() async {
        let (viewModel, repository) = await loaded(as: user("me"))
        let conversation = viewModel.conversation(for: "group")
        conversation.appear()
        conversation.disappear()

        for seq in 6...8 {
            repository.feed.yield(.message(message(seq, in: "group", from: "i24s0117")))
        }
        await eventually { viewModel.state.chats.first { $0.id == "group" }?.unreadCount == 3 }

        conversation.appear()
        #expect(viewModel.state.chats.first { $0.id == "group" }?.unreadCount == 0)
    }

    @Test("Неотправленное и черновик переживают переход в другой чат, пустые чаты не копятся")
    func keepsUnsentAcrossChats() async {
        let (viewModel, _) = await loaded(as: user("me"))
        let group = viewModel.conversation(for: "group")
        group.appear()
        group.draft = "Скиньте методичку"
        group.send()
        await eventually { group.state.pending.first?.failure != nil }
        group.draft = "недописанный текст"
        group.disappear()

        let profile = viewModel.conversation(for: "profile")
        profile.appear()
        profile.disappear()

        let again = viewModel.conversation(for: "group")
        #expect(again === group)
        #expect(again.state.pending.map(\.failure) == ["Нет связи"])
        #expect(again.draft == "недописанный текст")

        _ = viewModel.conversation(for: "english")
        #expect(viewModel.conversation(for: "profile") !== profile)
        #expect(viewModel.conversation(for: "group") === group)
    }

    @Test("Чат из push до загрузки списка: заголовок из push, писать можно")
    func pushedChatBeforeList() async {
        let (viewModel, _) = await loaded(as: user("me"))

        viewModel.open("new-chat", title: "ИТ25-11")
        let conversation = viewModel.conversation(for: "new-chat")

        #expect(viewModel.path == ["new-chat"])
        #expect(conversation.state.chat.title == "ИТ25-11")
        #expect(conversation.state.chat.canWrite)
    }

    @Test("Открытый чат не копит непрочитанные, повтор по seq игнорируется")
    func openChatStaysRead() async {
        let (viewModel, repository) = await loaded(as: user("me"))
        let conversation = viewModel.conversation(for: "profile")
        conversation.appear()

        repository.feed.yield(.message(message(4, in: "profile", from: "i24s0117")))
        repository.feed.yield(.message(message(4, in: "profile", from: "i24s0117")))
        await eventually { conversation.state.messages.count == 1 }

        #expect(viewModel.state.chats.first { $0.id == "profile" }?.unreadCount == 0)
        #expect(conversation.state.messages.map(\.seq) == [4])
    }
}

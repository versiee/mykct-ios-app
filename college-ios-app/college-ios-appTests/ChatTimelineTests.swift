//
//  ChatTimelineTests.swift
//  college-ios-appTests
//

import Foundation
import Testing
@testable import college_ios_app

private let day = ScheduleCalendar.date(ScheduleCalendar.day(of: .now), atMinutes: 12 * 60)

private func message(
    _ seq: Int,
    from sender: String = "i24s0102",
    minutes: Int = 0,
    content: String = "текст"
) -> ChatMessage {
    ChatMessage(
        chatID: "c1",
        seq: seq,
        clientID: "client-\(seq)",
        sender: ChatSender(id: sender, name: "Петрова Анна Сергеевна"),
        content: content,
        createdAt: day.addingTimeInterval(TimeInterval(minutes * 60))
    )
}

private func bubbles(_ items: [ChatItem]) -> [ChatBubble] {
    items.compactMap { if case .bubble(let bubble) = $0 { bubble } else { nil } }
}

@Suite("Лента чата")
struct ChatTimelineTests {

    @Test("Повтор по seq отбрасывается, лента идёт по seq")
    func mergeKeepsOrder() {
        let merged = ChatTimeline.merging(
            [message(3, content: "новое"), message(1)],
            into: [message(2), message(3)]
        )

        #expect(merged.map(\.seq) == [1, 2, 3])
        #expect(merged.last?.content == "новое")
    }

    @Test("Надгробие не воскрешается запоздавшим сообщением")
    func tombstoneWins() {
        let deleted = ChatTimeline.merging([.tombstone(chatID: "c1", seq: 2)], into: [message(2)])
        #expect(deleted.first?.isDeleted == true)

        let late = ChatTimeline.merging([message(2)], into: deleted)
        #expect(late.first?.isDeleted == true)
    }

    @Test("Свежая страница стыкуется с лентой: история остаётся, надгробия не воскресают")
    func refreshKeepsHistory() {
        let local = (101...200).map { $0 == 160 ? ChatMessage.tombstone(chatID: "c1", seq: $0) : message($0) }
        let page = (151...210).map { message($0) }

        let refreshed = ChatTimeline.refreshed(local, with: page)

        #expect(refreshed.map(\.seq) == Array(101...210))
        #expect(refreshed.first { $0.seq == 160 }?.isDeleted == true)
    }

    @Test("Страница через разрыв заменяет ленту, но оставляет свежие события и надгробия")
    func refreshAcrossGap() {
        let local = (101...200).map { message($0) } + [ChatMessage.tombstone(chatID: "c1", seq: 305), message(351)]
        let page = (301...350).map { message($0) }

        let refreshed = ChatTimeline.refreshed(local, with: page)

        #expect(refreshed.map(\.seq) == Array(301...351))
        #expect(refreshed.first { $0.seq == 305 }?.isDeleted == true)
        #expect(ChatTimeline.refreshed(local, with: []) == local)
        #expect(ChatTimeline.refreshed([], with: page) == page)
    }

    @Test("Догрузка идёт от конца непрерывного куска")
    func contiguousEnd() {
        #expect(ChatTimeline.contiguousEnd(of: [message(5), message(6), message(7), message(9)]) == 7)
        #expect(ChatTimeline.contiguousEnd(of: []) == 0)
    }

    @Test("Хвост у последнего в серии, имя у первого чужого")
    func series() {
        let items = ChatTimeline.items(
            messages: [
                message(1, minutes: 0),
                message(2, minutes: 1),
                message(3, from: "me", minutes: 2),
                message(4, from: "i24s0117", minutes: 3),
            ],
            pending: [PendingMessage(clientID: "p1", content: "ещё", createdAt: day.addingTimeInterval(240))],
            userID: "me"
        )
        let result = bubbles(items)

        #expect(result.map(\.author) == ["Петрова Анна", nil, nil, "Петрова Анна", nil])
        #expect(result.map(\.speaker) == ["Петрова Анна", "Петрова Анна", "Вы", "Петрова Анна", "Вы"])
        #expect(result.map(\.isFirst) == [true, false, true, true, true])
        #expect(result.map(\.hasTail) == [false, true, true, true, true])
        #expect(result.map(\.isOwn) == [false, false, true, false, true])
        #expect(result.last?.status == .sending)
        #expect(result.last?.id == "me/p1")
    }

    @Test("Удалённые скрыты, серия рвётся на смене дня")
    func daysAndTombstones() {
        let yesterday = ChatMessage(
            chatID: "c1",
            seq: 1,
            clientID: "client-1",
            sender: ChatSender(id: "i24s0102", name: "Петрова Анна"),
            content: "вчера",
            createdAt: ScheduleCalendar.adding(days: -1, to: day)
        )
        let items = ChatTimeline.items(
            messages: [yesterday, .tombstone(chatID: "c1", seq: 2), message(3)],
            pending: [],
            userID: "me"
        )

        #expect(items.count == 4)
        guard case .day = items[0], case .day = items[2] else {
            Issue.record("ожидались разделители дней")
            return
        }
        #expect(bubbles(items).map(\.seq) == [1, 3])
        #expect(bubbles(items).allSatisfy { $0.isFirst && $0.hasTail })
    }
}

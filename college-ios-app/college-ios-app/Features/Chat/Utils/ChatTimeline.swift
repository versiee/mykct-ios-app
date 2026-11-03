//
//  ChatTimeline.swift
//  college-ios-app
//

import Foundation

nonisolated enum ChatTimeline {

    static func merging(_ incoming: [ChatMessage], into messages: [ChatMessage]) -> [ChatMessage] {
        var bySeq = Dictionary(messages.map { ($0.seq, $0) }, uniquingKeysWith: { _, last in last })
        for message in incoming {
            if bySeq[message.seq]?.isDeleted == true, !message.isDeleted { continue }
            bySeq[message.seq] = message
        }
        return bySeq.values.sorted { $0.seq < $1.seq }
    }

    static func refreshed(_ messages: [ChatMessage], with page: [ChatMessage]) -> [ChatMessage] {
        guard let first = page.first?.seq, let last = page.last?.seq else { return messages }
        if !messages.isEmpty, first <= contiguousEnd(of: messages) + 1 {
            return merging(page, into: messages)
        }
        return merging(page, into: messages.filter { $0.seq > last || ($0.isDeleted && $0.seq >= first) })
    }

    static func contiguousEnd(of messages: [ChatMessage]) -> Int {
        guard var end = messages.first?.seq else { return 0 }
        for message in messages.dropFirst() {
            guard message.seq == end + 1 else { break }
            end = message.seq
        }
        return end
    }

    static func items(
        messages: [ChatMessage],
        pending: [PendingMessage],
        userID: String,
        calendar: Calendar = ScheduleCalendar.calendar
    ) -> [ChatItem] {
        let entries = messages.filter { !$0.isDeleted }.map { Entry(message: $0) }
            + pending.map { Entry(pending: $0, userID: userID) }
        var items: [ChatItem] = []

        for (index, entry) in entries.enumerated() {
            let previous = index > 0 ? entries[index - 1] : nil
            let next = index + 1 < entries.count ? entries[index + 1] : nil

            if previous.map({ !calendar.isDate($0.time, inSameDayAs: entry.time) }) ?? true {
                items.append(.day(calendar.startOfDay(for: entry.time)))
            }

            let isOwn = entry.senderID == userID
            let isFirst = previous.map { !continues($0, entry, calendar) } ?? true
            items.append(.bubble(ChatBubble(
                id: entry.id,
                seq: entry.seq,
                clientID: entry.clientID,
                author: isOwn || !isFirst ? nil : ChatFormat.shortName(entry.senderName),
                speaker: isOwn ? "Вы" : ChatFormat.shortName(entry.senderName),
                content: entry.content,
                time: entry.time,
                isOwn: isOwn,
                isFirst: isFirst,
                hasTail: next.map { !continues(entry, $0, calendar) } ?? true,
                status: entry.status,
                media: entry.media
            )))
        }
        return items
    }

    private static func continues(_ earlier: Entry, _ later: Entry, _ calendar: Calendar) -> Bool {
        earlier.senderID == later.senderID && calendar.isDate(earlier.time, inSameDayAs: later.time)
    }
}

private nonisolated struct Entry {
    let id: String
    let seq: Int?
    let clientID: String
    let senderID: String
    let senderName: String
    let content: String
    let time: Date
    let status: BubbleStatus
    let media: [BubbleMedia]

    init(message: ChatMessage) {
        id = message.clientID.isEmpty ? "seq-\(message.seq)" : "\(message.sender.id)/\(message.clientID)"
        seq = message.seq
        clientID = message.clientID
        senderID = message.sender.id
        senderName = message.sender.name
        content = message.content
        time = message.createdAt
        status = .sent
        media = message.attachments.map(BubbleMedia.init(attachment:))
    }

    init(pending: PendingMessage, userID: String) {
        id = "\(userID)/\(pending.clientID)"
        seq = nil
        clientID = pending.clientID
        senderID = userID
        senderName = ""
        content = pending.content
        time = pending.createdAt
        status = pending.failure.map(BubbleStatus.failed) ?? .sending
        media = pending.attachments.map(BubbleMedia.init(draft:))
    }
}

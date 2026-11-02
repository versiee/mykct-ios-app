//
//  ChatMessage.swift
//  college-ios-app
//

import Foundation

nonisolated struct ChatSender: Equatable, Sendable {
    let id: String
    let name: String
}

nonisolated enum ChatAttachmentKind: String, Sendable {
    case image
    case video
    case file
}

nonisolated struct ChatAttachment: Identifiable, Equatable, Sendable {
    let id: String
    let kind: ChatAttachmentKind
    let mime: String
    let name: String
    let size: Int
    let width: Int?
    let height: Int?
    let durationMs: Int?
    let thumb: Data?
    let url: URL?
    let urlExpiresAt: Date?
}

nonisolated struct ChatMessage: Identifiable, Equatable, Sendable {
    let chatID: String
    let seq: Int
    var clientID: String = ""
    var sender = ChatSender(id: "", name: "")
    var content: String = ""
    var createdAt: Date = .distantPast
    var isDeleted: Bool = false
    var attachments: [ChatAttachment] = []

    var id: Int { seq }

    static func tombstone(chatID: String, seq: Int) -> ChatMessage {
        ChatMessage(chatID: chatID, seq: seq, isDeleted: true)
    }
}

nonisolated struct ChatMember: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let role: String
}

nonisolated enum ChatPageCursor: Equatable, Sendable {
    case latest
    case before(Int)
    case after(Int)
}

nonisolated struct ChatPage: Equatable, Sendable {
    let messages: [ChatMessage]
    let hasMore: Bool
}

nonisolated enum ChatEvent: Equatable, Sendable {
    case ready([String: Int])
    case message(ChatMessage)
    case messageDeleted(chatID: String, seq: Int)
    case read(chatID: String, seq: Int)
}

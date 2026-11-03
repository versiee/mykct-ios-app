//
//  Chat.swift
//  college-ios-app
//

import Foundation

nonisolated enum ChatKind: String, Sendable {
    case group
    case course
    case profile
    case english
    case other
}

nonisolated struct Chat: Identifiable, Equatable, Sendable {
    let id: String
    var kind: ChatKind
    var title: String
    var lastSeq: Int
    var canWrite: Bool
    var unreadCount: Int
    var lastMessage: ChatMessage?

    static func placeholder(id: String, title: String? = nil) -> Chat {
        Chat(id: id, kind: .other, title: title ?? "Чат", lastSeq: 0, canWrite: true, unreadCount: 0)
    }
}

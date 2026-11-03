//
//  ChatState.swift
//  college-ios-app
//

import Foundation

nonisolated struct PendingMessage: Identifiable, Equatable, Sendable {
    let clientID: String
    let content: String
    let createdAt: Date
    var attachments: [AttachmentDraft] = []
    var forms: [UUID: UploadForm] = [:]
    var uploaded: [UUID: String] = [:]
    var failure: String?
    var retryAt: Date?

    var id: String { clientID }
}

nonisolated struct ChatState: Equatable, Sendable {
    var chat: Chat
    var messages: [ChatMessage] = []
    var pending: [PendingMessage] = []
    var drafts: [AttachmentDraft] = []
    var preparing: [UUID] = []
    var hasOlder = false
    var isLoaded = false
    var isLoadingOlder = false
    var error: String?
    var olderError: String?
    var notice: String?
    var members: [ChatMember]?
    var membersError: String?

    var hasContent: Bool { !messages.isEmpty || !pending.isEmpty }

    var isEmpty: Bool { pending.isEmpty && messages.allSatisfy(\.isDeleted) }
}

nonisolated enum BubbleStatus: Equatable, Sendable {
    case sent
    case sending
    case failed(String)
}

nonisolated struct ChatBubble: Identifiable, Equatable, Sendable {
    let id: String
    let seq: Int?
    let clientID: String
    let author: String?
    let speaker: String
    let content: String
    let time: Date
    let isOwn: Bool
    let isFirst: Bool
    let hasTail: Bool
    let status: BubbleStatus
    let media: [BubbleMedia]
}

nonisolated enum ChatItem: Identifiable, Equatable, Sendable {
    case day(Date)
    case bubble(ChatBubble)

    var id: String {
        switch self {
        case .day(let date): "day-\(Int(date.timeIntervalSince1970))"
        case .bubble(let bubble): bubble.id
        }
    }
}

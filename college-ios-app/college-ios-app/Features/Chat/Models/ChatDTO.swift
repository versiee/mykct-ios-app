//
//  ChatDTO.swift
//  college-ios-app
//

import Foundation

nonisolated struct ChatSenderDTO: Decodable, Sendable {
    let id: String
    let name: String

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case id, name
    }
}

nonisolated struct ChatAttachmentDTO: Decodable, Sendable {
    let id: String
    let kind: String
    let mime: String
    let name: String
    let size: Int
    let width: Int?
    let height: Int?
    let durationMs: Int?
    let thumb: String?
    let url: String
    let urlExpiresAt: String

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        kind = try container.decodeIfPresent(String.self, forKey: .kind) ?? ""
        mime = try container.decodeIfPresent(String.self, forKey: .mime) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        size = try container.decodeIfPresent(Int.self, forKey: .size) ?? 0
        width = try container.decodeIfPresent(Int.self, forKey: .width)
        height = try container.decodeIfPresent(Int.self, forKey: .height)
        durationMs = try container.decodeIfPresent(Int.self, forKey: .durationMs)
        thumb = try container.decodeIfPresent(String.self, forKey: .thumb)
        url = try container.decodeIfPresent(String.self, forKey: .url) ?? ""
        urlExpiresAt = try container.decodeIfPresent(String.self, forKey: .urlExpiresAt) ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, mime, name, size, width, height, thumb, url
        case durationMs = "duration_ms"
        case urlExpiresAt = "url_expires_at"
    }
}

nonisolated struct ChatMessageDTO: Decodable, Sendable {
    let chatID: String
    let seq: Int
    let clientID: String
    let sender: ChatSenderDTO?
    let content: String
    let createdAt: String
    let deleted: Bool
    let attachments: [ChatAttachmentDTO]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        chatID = try container.decodeIfPresent(String.self, forKey: .chatID) ?? ""
        seq = try container.decodeIfPresent(Int.self, forKey: .seq) ?? 0
        clientID = try container.decodeIfPresent(String.self, forKey: .clientID) ?? ""
        sender = try container.decodeIfPresent(ChatSenderDTO.self, forKey: .sender)
        content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        deleted = try container.decodeIfPresent(Bool.self, forKey: .deleted) ?? false
        attachments = try container.decodeIfPresent([ChatAttachmentDTO].self, forKey: .attachments) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case chatID = "chat_id"
        case seq
        case clientID = "client_id"
        case sender, content
        case createdAt = "created_at"
        case deleted, attachments
    }
}

nonisolated struct ChatDTO: Decodable, Sendable {
    let id: String
    let kind: String
    let title: String
    let lastSeq: Int
    let canWrite: Bool
    let unreadCount: Int
    let lastMessage: ChatMessageDTO?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        kind = try container.decodeIfPresent(String.self, forKey: .kind) ?? ""
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        lastSeq = try container.decodeIfPresent(Int.self, forKey: .lastSeq) ?? 0
        canWrite = try container.decodeIfPresent(Bool.self, forKey: .canWrite) ?? false
        unreadCount = try container.decodeIfPresent(Int.self, forKey: .unreadCount) ?? 0
        lastMessage = try container.decodeIfPresent(ChatMessageDTO.self, forKey: .lastMessage)
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, title
        case lastSeq = "last_seq"
        case canWrite = "can_write"
        case unreadCount = "unread_count"
        case lastMessage = "last_message"
    }
}

nonisolated struct ChatListDTO: Decodable, Sendable {
    let chats: [ChatDTO]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        chats = try container.decodeIfPresent([ChatDTO].self, forKey: .chats) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case chats
    }
}

nonisolated struct ChatMessagesDTO: Decodable, Sendable {
    let messages: [ChatMessageDTO]
    let hasMore: Bool

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        messages = try container.decodeIfPresent([ChatMessageDTO].self, forKey: .messages) ?? []
        hasMore = try container.decodeIfPresent(Bool.self, forKey: .hasMore) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case messages
        case hasMore = "has_more"
    }
}

nonisolated struct SendMessageDTO: Encodable, Sendable {
    let clientID: String
    let content: String
    let attachmentIDs: [String]

    enum CodingKeys: String, CodingKey {
        case clientID = "client_id"
        case content
        case attachmentIDs = "attachment_ids"
    }
}

nonisolated struct AttachmentRequestDTO: Encodable, Sendable {
    let name: String
    let size: Int
    let width: Int?
    let height: Int?
    let durationMs: Int?
    let thumb: String?

    enum CodingKeys: String, CodingKey {
        case name, size, width, height, thumb
        case durationMs = "duration_ms"
    }
}

nonisolated struct UploadFormDTO: Decodable, Sendable {
    let url: String
    let fields: [String: String]
    let expiresAt: String

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        url = try container.decodeIfPresent(String.self, forKey: .url) ?? ""
        fields = try container.decodeIfPresent([String: String].self, forKey: .fields) ?? [:]
        expiresAt = try container.decodeIfPresent(String.self, forKey: .expiresAt) ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case url, fields
        case expiresAt = "expires_at"
    }
}

nonisolated struct AttachmentUploadDTO: Decodable, Sendable {
    let id: String
    let upload: UploadFormDTO?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        upload = try container.decodeIfPresent(UploadFormDTO.self, forKey: .upload)
    }

    enum CodingKeys: String, CodingKey {
        case id, upload
    }
}

nonisolated struct ReadMarkDTO: Encodable, Sendable {
    let seq: Int
}

nonisolated struct ChatMemberDTO: Decodable, Sendable {
    let id: String
    let name: String
    let role: String

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        role = try container.decodeIfPresent(String.self, forKey: .role) ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case id, name, role
    }
}

nonisolated struct ChatMembersDTO: Decodable, Sendable {
    let members: [ChatMemberDTO]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        members = try container.decodeIfPresent([ChatMemberDTO].self, forKey: .members) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case members
    }
}

nonisolated struct ChatCursorDTO: Decodable, Sendable {
    let id: String
    let lastSeq: Int

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        lastSeq = try container.decodeIfPresent(Int.self, forKey: .lastSeq) ?? 0
    }

    enum CodingKeys: String, CodingKey {
        case id
        case lastSeq = "last_seq"
    }
}

nonisolated struct ChatReadyDTO: Decodable, Sendable {
    let chats: [ChatCursorDTO]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        chats = try container.decodeIfPresent([ChatCursorDTO].self, forKey: .chats) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case chats
    }
}

nonisolated struct ChatSeqDTO: Decodable, Sendable {
    let chatID: String
    let seq: Int

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        chatID = try container.decodeIfPresent(String.self, forKey: .chatID) ?? ""
        seq = try container.decodeIfPresent(Int.self, forKey: .seq) ?? 0
    }

    enum CodingKeys: String, CodingKey {
        case chatID = "chat_id"
        case seq
    }
}

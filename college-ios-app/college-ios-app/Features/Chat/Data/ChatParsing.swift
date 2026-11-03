//
//  ChatParsing.swift
//  college-ios-app
//

import Foundation

nonisolated enum ChatParsing {

    private static let jpegSignature: [UInt8] = [0xFF, 0xD8, 0xFF]

    static func chats(from dto: ChatListDTO) -> [Chat] {
        dto.chats.compactMap(chat(from:))
    }

    static func chat(from dto: ChatDTO) -> Chat? {
        guard !dto.id.isEmpty else { return nil }

        return Chat(
            id: dto.id,
            kind: ChatKind(rawValue: dto.kind) ?? .other,
            title: dto.title,
            lastSeq: max(dto.lastSeq, 0),
            canWrite: dto.canWrite,
            unreadCount: max(dto.unreadCount, 0),
            lastMessage: dto.lastMessage.flatMap(message(from:)).flatMap { $0.isDeleted ? nil : $0 }
        )
    }

    static func page(from dto: ChatMessagesDTO) -> ChatPage {
        ChatPage(
            messages: dto.messages.compactMap(message(from:)).sorted { $0.seq < $1.seq },
            hasMore: dto.hasMore
        )
    }

    static func message(from dto: ChatMessageDTO) -> ChatMessage? {
        guard !dto.chatID.isEmpty, dto.seq > 0 else { return nil }
        guard !dto.deleted else { return .tombstone(chatID: dto.chatID, seq: dto.seq) }

        return ChatMessage(
            chatID: dto.chatID,
            seq: dto.seq,
            clientID: dto.clientID,
            sender: ChatSender(id: dto.sender?.id ?? "", name: dto.sender?.name ?? ""),
            content: dto.content,
            createdAt: ScheduleParsing.timestamp(from: dto.createdAt) ?? .now,
            attachments: dto.attachments.compactMap(attachment(from:))
        )
    }

    static func attachment(from dto: ChatAttachmentDTO) -> ChatAttachment? {
        guard !dto.id.isEmpty else { return nil }

        return ChatAttachment(
            id: dto.id,
            kind: ChatAttachmentKind(rawValue: dto.kind) ?? .file,
            mime: dto.mime,
            name: dto.name,
            size: max(dto.size, 0),
            width: dto.width,
            height: dto.height,
            durationMs: dto.durationMs,
            thumb: dto.thumb
                .flatMap { Data(base64Encoded: $0) }
                .flatMap { $0.starts(with: jpegSignature) ? $0 : nil },
            url: URL(string: dto.url),
            urlExpiresAt: ScheduleParsing.timestamp(from: dto.urlExpiresAt)
        )
    }

    static func members(from dto: ChatMembersDTO) -> [ChatMember] {
        dto.members
            .filter { !$0.id.isEmpty }
            .map { ChatMember(id: $0.id, name: $0.name.isEmpty ? $0.id : $0.name, role: $0.role) }
    }

    static func uploadForm(from dto: AttachmentUploadDTO) -> UploadForm? {
        guard !dto.id.isEmpty, let form = dto.upload, let url = URL(string: form.url) else { return nil }
        return UploadForm(
            attachmentID: dto.id,
            url: url,
            fields: form.fields,
            expiresAt: ScheduleParsing.timestamp(from: form.expiresAt)
        )
    }

    static func attachmentRequest(from draft: AttachmentDraft) -> AttachmentRequestDTO {
        AttachmentRequestDTO(
            name: draft.name,
            size: draft.size,
            width: draft.width,
            height: draft.height,
            durationMs: draft.durationMs,
            thumb: draft.thumb?.base64EncodedString()
        )
    }

    static func event(named name: String, data: Data, decoder: JSONDecoder = JSONDecoder()) -> ChatEvent? {
        switch name {
        case "ready":
            guard let dto = try? decoder.decode(ChatReadyDTO.self, from: data) else { return nil }
            let cursors = dto.chats.filter { !$0.id.isEmpty }.map { ($0.id, $0.lastSeq) }
            return .ready(Dictionary(cursors, uniquingKeysWith: max))

        case "message":
            guard let dto = try? decoder.decode(ChatMessageDTO.self, from: data) else { return nil }
            return message(from: dto).map(ChatEvent.message)

        case "message_deleted", "read":
            guard let dto = try? decoder.decode(ChatSeqDTO.self, from: data),
                  !dto.chatID.isEmpty, dto.seq > 0
            else { return nil }
            return name == "read"
                ? .read(chatID: dto.chatID, seq: dto.seq)
                : .messageDeleted(chatID: dto.chatID, seq: dto.seq)

        default:
            return nil
        }
    }
}

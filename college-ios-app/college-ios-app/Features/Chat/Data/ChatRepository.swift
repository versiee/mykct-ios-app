//
//  ChatRepository.swift
//  college-ios-app
//

import Foundation

nonisolated protocol ChatRepositoryProtocol: Sendable {
    func chats() async throws -> [Chat]
    func messages(chatID: String, cursor: ChatPageCursor) async throws -> ChatPage
    func send(chatID: String, clientID: String, content: String, attachmentIDs: [String]) async throws -> ChatMessage
    func delete(chatID: String, seq: Int) async throws
    func createAttachment(chatID: String, draft: AttachmentDraft) async throws -> UploadForm
    func upload(_ form: UploadForm, file: URL) async throws
    func markRead(chatID: String, seq: Int) async throws
    func members(chatID: String) async throws -> [ChatMember]
    func events() -> AsyncThrowingStream<ChatEvent, Error>
}

nonisolated final class ChatRepository: ChatRepositoryProtocol {

    private let api: ChatAPIProtocol
    private let stream: ChatEventStreamProtocol
    private let uploader: ChatMediaUploaderProtocol

    init(api: ChatAPIProtocol, stream: ChatEventStreamProtocol, uploader: ChatMediaUploaderProtocol) {
        self.api = api
        self.stream = stream
        self.uploader = uploader
    }

    func chats() async throws -> [Chat] {
        ChatParsing.chats(from: try await api.chats())
    }

    func messages(chatID: String, cursor: ChatPageCursor) async throws -> ChatPage {
        ChatParsing.page(from: try await api.messages(chatID: chatID, cursor: cursor))
    }

    func send(chatID: String, clientID: String, content: String, attachmentIDs: [String]) async throws -> ChatMessage {
        let request = SendMessageDTO(clientID: clientID, content: content, attachmentIDs: attachmentIDs)
        let response = try await api.send(chatID: chatID, request: request)
        guard let message = ChatParsing.message(from: response) else { throw APIError.decodingFailed }
        return message
    }

    func delete(chatID: String, seq: Int) async throws {
        try await api.delete(chatID: chatID, seq: seq)
    }

    func createAttachment(chatID: String, draft: AttachmentDraft) async throws -> UploadForm {
        let response = try await api.createAttachment(
            chatID: chatID,
            request: ChatParsing.attachmentRequest(from: draft)
        )
        guard let form = ChatParsing.uploadForm(from: response) else { throw APIError.decodingFailed }
        return form
    }

    func upload(_ form: UploadForm, file: URL) async throws {
        try await uploader.upload(form, file: file)
    }

    func markRead(chatID: String, seq: Int) async throws {
        try await api.markRead(chatID: chatID, seq: seq)
    }

    func members(chatID: String) async throws -> [ChatMember] {
        ChatParsing.members(from: try await api.members(chatID: chatID))
    }

    func events() -> AsyncThrowingStream<ChatEvent, Error> {
        stream.events()
    }
}

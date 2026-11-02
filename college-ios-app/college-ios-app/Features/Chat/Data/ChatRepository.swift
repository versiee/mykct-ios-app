//
//  ChatRepository.swift
//  college-ios-app
//

import Foundation

nonisolated protocol ChatRepositoryProtocol: Sendable {
    func chats() async throws -> [Chat]
    func messages(chatID: String, cursor: ChatPageCursor) async throws -> ChatPage
    func send(chatID: String, clientID: String, content: String) async throws -> ChatMessage
    func delete(chatID: String, seq: Int) async throws
    func events() -> AsyncThrowingStream<ChatEvent, Error>
}

nonisolated final class ChatRepository: ChatRepositoryProtocol {

    private let api: ChatAPIProtocol
    private let stream: ChatEventStream

    init(api: ChatAPIProtocol, stream: ChatEventStream) {
        self.api = api
        self.stream = stream
    }

    func chats() async throws -> [Chat] {
        ChatParsing.chats(from: try await api.chats())
    }

    func messages(chatID: String, cursor: ChatPageCursor) async throws -> ChatPage {
        ChatParsing.page(from: try await api.messages(chatID: chatID, cursor: cursor))
    }

    func send(chatID: String, clientID: String, content: String) async throws -> ChatMessage {
        let request = SendMessageDTO(clientID: clientID, content: content, attachmentIDs: [])
        let response = try await api.send(chatID: chatID, request: request)
        guard let message = ChatParsing.message(from: response) else { throw APIError.decodingFailed }
        return message
    }

    func delete(chatID: String, seq: Int) async throws {
        try await api.delete(chatID: chatID, seq: seq)
    }

    func events() -> AsyncThrowingStream<ChatEvent, Error> {
        stream.events()
    }
}

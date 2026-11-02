//
//  ChatAPI.swift
//  college-ios-app
//

import Foundation

nonisolated protocol ChatAPIProtocol: Sendable {
    func chats() async throws -> ChatListDTO
    func messages(chatID: String, cursor: ChatPageCursor) async throws -> ChatMessagesDTO
    func send(chatID: String, request: SendMessageDTO) async throws -> ChatMessageDTO
    func delete(chatID: String, seq: Int) async throws
    func createAttachment(chatID: String, request: AttachmentRequestDTO) async throws -> AttachmentUploadDTO
    func markRead(chatID: String, seq: Int) async throws
    func members(chatID: String) async throws -> ChatMembersDTO
}

nonisolated final class ChatAPI: ChatAPIProtocol {

    private let client: HTTPClientProtocol
    private let encoder: JSONEncoder

    init(client: HTTPClientProtocol, encoder: JSONEncoder = JSONEncoder()) {
        self.client = client
        self.encoder = encoder
    }

    func chats() async throws -> ChatListDTO {
        let endpoint = Endpoint(path: "/api/mykct/v1/chats", method: .get)
        return try await client.send(endpoint, as: ChatListDTO.self)
    }

    func messages(chatID: String, cursor: ChatPageCursor) async throws -> ChatMessagesDTO {
        let endpoint = Endpoint(
            path: "/api/mykct/v1/chats/\(chatID)/messages",
            method: .get,
            queryItems: Self.queryItems(for: cursor)
        )
        return try await client.send(endpoint, as: ChatMessagesDTO.self)
    }

    func send(chatID: String, request: SendMessageDTO) async throws -> ChatMessageDTO {
        let endpoint = Endpoint(
            path: "/api/mykct/v1/chats/\(chatID)/messages",
            method: .post,
            body: try encoder.encode(request),
            contentType: "application/json"
        )
        return try await client.send(endpoint, as: ChatMessageDTO.self)
    }

    func delete(chatID: String, seq: Int) async throws {
        let endpoint = Endpoint(path: "/api/mykct/v1/chats/\(chatID)/messages/\(seq)", method: .delete)
        _ = try await client.sendRaw(endpoint)
    }

    func createAttachment(chatID: String, request: AttachmentRequestDTO) async throws -> AttachmentUploadDTO {
        let endpoint = Endpoint(
            path: "/api/mykct/v1/chats/\(chatID)/attachments",
            method: .post,
            body: try encoder.encode(request),
            contentType: "application/json"
        )
        return try await client.send(endpoint, as: AttachmentUploadDTO.self)
    }

    func markRead(chatID: String, seq: Int) async throws {
        let endpoint = Endpoint(
            path: "/api/mykct/v1/chats/\(chatID)/read",
            method: .post,
            body: try encoder.encode(ReadMarkDTO(seq: seq)),
            contentType: "application/json"
        )
        _ = try await client.sendRaw(endpoint)
    }

    func members(chatID: String) async throws -> ChatMembersDTO {
        let endpoint = Endpoint(path: "/api/mykct/v1/chats/\(chatID)/members", method: .get)
        return try await client.send(endpoint, as: ChatMembersDTO.self)
    }

    private static func queryItems(for cursor: ChatPageCursor) -> [URLQueryItem] {
        switch cursor {
        case .latest: []
        case .before(let seq): [URLQueryItem(name: "before_seq", value: String(seq))]
        case .after(let seq): [URLQueryItem(name: "after_seq", value: String(seq))]
        }
    }
}

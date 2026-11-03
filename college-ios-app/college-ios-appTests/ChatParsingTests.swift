//
//  ChatParsingTests.swift
//  college-ios-appTests
//

import Foundation
import Testing
@testable import college_ios_app

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

@Suite("Разбор ответов чатов")
struct ChatParsingTests {

    private let message = #"""
        {
          "chat_id": "6f1c2a8e-1",
          "seq": 42,
          "client_id": "0b7d-1",
          "sender": {"id": "i25s0001", "name": "Иванов Иван Иванович"},
          "content": "Привет",
          "created_at": "2026-11-02T12:34:56Z",
          "deleted": false,
          "attachments": [{
            "id": "c2a1",
            "kind": "image",
            "mime": "image/jpeg",
            "name": "IMG_0001.jpg",
            "size": 734003,
            "width": 1280,
            "height": 960,
            "duration_ms": null,
            "thumb": null,
            "url": "https://media.example/chat/c2a1?X-Amz-Signature=1",
            "url_expires_at": "2026-11-02T18:34:56Z"
          }]
        }
        """#

    @Test("Сообщение с вложением и временем без долей секунды")
    func fullMessage() throws {
        let parsed = try #require(ChatParsing.message(from: decode(ChatMessageDTO.self, message)))

        #expect(parsed.chatID == "6f1c2a8e-1")
        #expect(parsed.seq == 42)
        #expect(parsed.clientID == "0b7d-1")
        #expect(parsed.sender == ChatSender(id: "i25s0001", name: "Иванов Иван Иванович"))
        #expect(parsed.content == "Привет")
        #expect(parsed.createdAt == Date(timeIntervalSince1970: 1_793_622_896))
        #expect(parsed.isDeleted == false)

        let attachment = try #require(parsed.attachments.first)
        #expect(attachment.kind == .image)
        #expect(attachment.size == 734_003)
        #expect(attachment.width == 1280)
        #expect(attachment.durationMs == nil)
        #expect(attachment.thumb == nil)
        #expect(attachment.url?.host() == "media.example")
        #expect(attachment.urlExpiresAt == Date(timeIntervalSince1970: 1_793_644_496))
    }

    @Test("Превью вложения принимается только как JPEG")
    func thumbMustBeJPEG() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]).base64EncodedString()
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00]).base64EncodedString()
        func thumb(_ value: String) throws -> Data? {
            let dto = try decode(ChatAttachmentDTO.self, #"{"id": "a1", "kind": "image", "thumb": "\#(value)"}"#)
            return ChatParsing.attachment(from: dto)?.thumb
        }

        #expect(try thumb(png) == nil)
        #expect(try thumb(jpeg) == Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00]))
    }

    @Test("Надгробие без остальных полей")
    func tombstone() throws {
        let dto = try decode(ChatMessageDTO.self, #"{"chat_id": "c1", "seq": 40, "deleted": true}"#)

        #expect(ChatParsing.message(from: dto) == .tombstone(chatID: "c1", seq: 40))
    }

    @Test("Сообщение без чата или номера отбрасывается")
    func brokenMessage() throws {
        #expect(ChatParsing.message(from: try decode(ChatMessageDTO.self, #"{"seq": 1}"#)) == nil)
        #expect(ChatParsing.message(from: try decode(ChatMessageDTO.self, #"{"chat_id": "c1"}"#)) == nil)
    }

    @Test("Чат без сообщений и с неизвестным видом")
    func chatList() throws {
        let list = try decode(ChatListDTO.self, #"""
            {"chats": [
              {"id": "c1", "kind": "course", "title": "2 курс · ИТ25", "last_seq": 0,
               "can_write": false, "unread_count": 0, "last_message": null},
              {"id": "c2", "kind": "everyone", "title": "Все студенты"},
              {"kind": "group", "title": "Без id"}
            ]}
            """#)
        let chats = ChatParsing.chats(from: list)

        #expect(chats.map(\.id) == ["c1", "c2"])
        #expect(chats[0].kind == .course)
        #expect(chats[0].canWrite == false)
        #expect(chats[0].lastMessage == nil)
        #expect(chats[1].kind == .other)
    }

    @Test("Страница истории сортируется по seq")
    func page() throws {
        let dto = try decode(ChatMessagesDTO.self, #"""
            {"messages": [
              {"chat_id": "c1", "seq": 3, "content": "c"},
              {"chat_id": "c1", "seq": 1, "content": "a"},
              {"chat_id": "c1", "seq": 2, "deleted": true}
            ], "has_more": true}
            """#)
        let page = ChatParsing.page(from: dto)

        #expect(page.messages.map(\.seq) == [1, 2, 3])
        #expect(page.messages[1].isDeleted)
        #expect(page.hasMore)
    }

    @Test("Тело отправки по контракту")
    func sendBody() throws {
        let body = SendMessageDTO(clientID: "0b7d", content: "Привет", attachmentIDs: [])
        let json = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
        )

        #expect(json["client_id"] as? String == "0b7d")
        #expect(json["content"] as? String == "Привет")
        #expect((json["attachment_ids"] as? [String])?.isEmpty == true)
    }

    @Test("Участники: пустое имя заменяется логином")
    func members() throws {
        let dto = try decode(ChatMembersDTO.self, #"""
            {"members": [{"id": "i25s0001", "name": "Иванов Иван", "role": "student"},
                         {"id": "i25s0002", "name": "", "role": "student"},
                         {"name": "без id"}]}
            """#)

        #expect(ChatParsing.members(from: dto) == [
            ChatMember(id: "i25s0001", name: "Иванов Иван", role: "student"),
            ChatMember(id: "i25s0002", name: "i25s0002", role: "student"),
        ])
    }

    @Test("События потока")
    func events() {
        let ready = ChatParsing.event(
            named: "ready",
            data: Data(#"{"chats":[{"id":"c1","last_seq":42},{"id":"c2","last_seq":0}]}"#.utf8)
        )
        #expect(ready == .ready(["c1": 42, "c2": 0]))

        let message = ChatParsing.event(named: "message", data: Data(message.utf8))
        #expect(message.flatMap { if case .message(let value) = $0 { value.seq } else { nil } } == 42)

        let deleted = ChatParsing.event(named: "message_deleted", data: Data(#"{"chat_id":"c1","seq":40}"#.utf8))
        #expect(deleted == .messageDeleted(chatID: "c1", seq: 40))

        let read = ChatParsing.event(named: "read", data: Data(#"{"chat_id":"c1","seq":42}"#.utf8))
        #expect(read == .read(chatID: "c1", seq: 42))

        #expect(ChatParsing.event(named: "typing", data: Data("{}".utf8)) == nil)
        #expect(ChatParsing.event(named: "message", data: Data("not json".utf8)) == nil)
    }
}

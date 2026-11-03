//
//  EventStreamParserTests.swift
//  college-ios-appTests
//

import Foundation
import Testing
@testable import college_ios_app

private func frames(_ text: String) -> [EventFrame] {
    var parser = EventStreamParser()
    return Array(text.utf8).compactMap { parser.feed($0) }
}

@Suite("Поток событий")
struct EventStreamParserTests {

    @Test("Кадр кончается пустой строкой, комментарии пропускаются")
    func splitsFrames() {
        let result = frames(
            """
            event: ready
            data: {"chats":[]}

            : ping

            event: message
            data: {"content":"Привет, ИТ25"}


            """
        )

        #expect(result == [
            EventFrame(name: "ready", data: #"{"chats":[]}"#),
            EventFrame(name: "message", data: #"{"content":"Привет, ИТ25"}"#),
        ])
    }

    @Test("CRLF, многострочный data и кадр без имени")
    func lineEndings() {
        let result = frames("data:первая\r\ndata: вторая\r\n\r\nevent: read\ndata: {}\n\n")

        #expect(result == [
            EventFrame(name: "message", data: "первая\nвторая"),
            EventFrame(name: "read", data: "{}"),
        ])
    }

    @Test("Незаконченный кадр не отдаётся")
    func incomplete() {
        #expect(frames("event: message\ndata: {}\n").isEmpty)
    }

    @Test("Переподключение: экспонента до 30 с, не раньше Retry-After")
    func backoff() {
        #expect(ChatBackoff.delay(failures: 0) == .seconds(1))
        #expect(ChatBackoff.delay(failures: 1) == .seconds(1))
        #expect(ChatBackoff.delay(failures: 4) == .seconds(8))
        #expect(ChatBackoff.delay(failures: 10) == .seconds(30))
        #expect(ChatBackoff.delay(failures: 1, retryAfter: 12) == .seconds(12))
        #expect(ChatBackoff.delay(failures: 1, retryAfter: .infinity) == .seconds(300))
    }
}

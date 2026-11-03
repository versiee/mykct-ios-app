//
//  ChatEventStreamTests.swift
//  college-ios-appTests
//

import Foundation
import Synchronization
import Testing
@testable import college_ios_app

private nonisolated struct Canned: Sendable {
    var status = 200
    var headers: [String: String] = [:]
    var body = ""
}

private final class StreamStub: URLProtocol, @unchecked Sendable {
    static let queue = Mutex<[Canned]>([])
    static let authorizations = Mutex<[String]>([])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.authorizations.withLock { $0.append(request.value(forHTTPHeaderField: "Authorization") ?? "") }
        let canned = Self.queue.withLock { $0.isEmpty ? Canned(status: 500) : $0.removeFirst() }
        guard let url = request.url,
              let response = HTTPURLResponse(
                url: url,
                statusCode: canned.status,
                httpVersion: "HTTP/1.1",
                headerFields: canned.headers
              )
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(canned.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private actor FakeTokens: AccessTokenProviding {
    private(set) var refreshes: [Bool] = []

    func validAccessToken(forceRefresh: Bool) async throws -> String {
        refreshes.append(forceRefresh)
        return forceRefresh ? "fresh" : "stale"
    }
}

private func stream(_ responses: [Canned]) throws -> (ChatEventStream, FakeTokens) {
    StreamStub.queue.withLock { $0 = responses }
    StreamStub.authorizations.withLock { $0 = [] }
    let tokens = FakeTokens()
    let stream = ChatEventStream(
        url: try #require(URL(string: "https://mykct.test/api/mykct/v1/chats/stream")),
        tokens: tokens,
        session: ChatEventStream.makeSession(protocols: [StreamStub.self])
    )
    return (stream, tokens)
}

private func drain(_ stream: ChatEventStream) async -> ([ChatEvent], Error?) {
    var events: [ChatEvent] = []
    do {
        for try await event in stream.events() { events.append(event) }
        return (events, nil)
    } catch {
        return (events, error)
    }
}

@Suite("Поток событий: ответы сервера", .serialized)
struct ChatEventStreamTests {

    @Test("401: один раз берёт свежий токен и повторяет")
    func refreshesOnce() async throws {
        let (stream, tokens) = try stream([
            Canned(status: 401),
            Canned(body: "event: ready\ndata: {\"chats\":[{\"id\":\"c1\",\"last_seq\":3}]}\n\n"),
        ])

        let (events, error) = await drain(stream)

        #expect(events == [.ready(["c1": 3])])
        #expect(error == nil)
        #expect(await tokens.refreshes == [false, true])
        #expect(StreamStub.authorizations.withLock { $0 } == ["Bearer stale", "Bearer fresh"])
    }

    @Test("429 несёт Retry-After, 503 FEATURE_DISABLED - код конверта")
    func failures() async throws {
        let (limited, _) = try stream([Canned(status: 429, headers: ["Retry-After": "7"])])
        let (_, rateError) = await drain(limited)
        var retryAfter: TimeInterval?
        if case APIError.rateLimited(_, let seconds)? = rateError { retryAfter = seconds }
        #expect(retryAfter == 7)

        let (disabled, _) = try stream([
            Canned(status: 503, body: #"{"code":"FEATURE_DISABLED","message":"Чаты выключены"}"#),
        ])
        let (_, disabledError) = await drain(disabled)
        #expect(disabledError.map(ErrorText.isFeatureDisabled) == true)
    }
}

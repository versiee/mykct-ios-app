//
//  ChatEventStream.swift
//  college-ios-app
//

import Foundation

nonisolated protocol ChatEventStreamProtocol: Sendable {
    func events() -> AsyncThrowingStream<ChatEvent, Error>
}

nonisolated final class ChatEventStream: ChatEventStreamProtocol {

    private let url: URL
    private let tokens: AccessTokenProviding
    private let session: URLSession

    init(url: URL, tokens: AccessTokenProviding, session: URLSession = makeSession()) {
        self.url = url
        self.tokens = tokens
        self.session = session
    }

    func events() -> AsyncThrowingStream<ChatEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await self.read(into: continuation)
                    continuation.finish()
                } catch let error as URLError {
                    continuation.finish(throwing: APIError.url(error))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func makeSession(protocols: [AnyClass] = []) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = NetworkingStack.requestTimeout
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.protocolClasses = protocols + (configuration.protocolClasses ?? [])
        return URLSession(configuration: configuration)
    }

    private func read(into continuation: AsyncThrowingStream<ChatEvent, Error>.Continuation) async throws {
        var parser = EventStreamParser()
        for try await byte in try await open() {
            guard let frame = parser.feed(byte),
                  let event = ChatParsing.event(named: frame.name, data: Data(frame.data.utf8))
            else { continue }
            continuation.yield(event)
        }
    }

    private func open() async throws -> URLSession.AsyncBytes {
        var forceRefresh = false
        while true {
            let token = try await tokens.validAccessToken(forceRefresh: forceRefresh)
            var request = URLRequest(url: url)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw APIError.url(URLError(.badServerResponse))
            }
            if (200...299).contains(http.statusCode) { return bytes }

            let body = try await Self.body(of: bytes)
            if http.statusCode == 401, !forceRefresh {
                forceRefresh = true
                continue
            }
            throw APIError.from(
                statusCode: http.statusCode,
                data: body,
                retryAfter: APIError.retryAfter(of: http)
            )
        }
    }

    private static func body(of bytes: URLSession.AsyncBytes) async throws -> Data {
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count >= 65_536 { break }
        }
        return data
    }
}

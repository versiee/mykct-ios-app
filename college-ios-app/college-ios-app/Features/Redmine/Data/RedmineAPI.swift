//
//  RedmineAPI.swift
//  college-ios-app
//

import Foundation

nonisolated protocol RedmineAPIProtocol: Sendable {
    func link(password: String) async throws -> RedmineAccountDTO
    func unlink() async throws
    func projects() async throws -> RedmineProjectListDTO
    func project(id: Int) async throws -> RedmineProjectDTO
    func issues(scope: String, status: String, offset: Int, limit: Int) async throws -> RedmineIssueListDTO
    func issue(id: Int) async throws -> RedmineIssueDTO
    func create(_ request: CreateIssueDTO) async throws -> RedmineIssueDTO
    func update(id: Int, request: UpdateIssueDTO) async throws -> RedmineIssueUpdateDTO
}

nonisolated final class RedmineAPI: RedmineAPIProtocol {

    private static let base = "/api/mykct/v1/redmine"

    private let client: HTTPClientProtocol
    private let encoder: JSONEncoder

    init(client: HTTPClientProtocol, encoder: JSONEncoder = JSONEncoder()) {
        self.client = client
        self.encoder = encoder
    }

    func link(password: String) async throws -> RedmineAccountDTO {
        let endpoint = Endpoint(
            path: "\(Self.base)/account",
            method: .post,
            body: try encoder.encode(RedmineLinkDTO(password: password)),
            contentType: "application/json"
        )
        return try await client.send(endpoint, as: RedmineAccountDTO.self)
    }

    func unlink() async throws {
        _ = try await client.sendRaw(Endpoint(path: "\(Self.base)/account", method: .delete))
    }

    func projects() async throws -> RedmineProjectListDTO {
        try await client.send(Endpoint(path: "\(Self.base)/projects", method: .get), as: RedmineProjectListDTO.self)
    }

    func project(id: Int) async throws -> RedmineProjectDTO {
        try await client.send(Endpoint(path: "\(Self.base)/projects/\(id)", method: .get), as: RedmineProjectDTO.self)
    }

    func issues(scope: String, status: String, offset: Int, limit: Int) async throws -> RedmineIssueListDTO {
        let endpoint = Endpoint(
            path: "\(Self.base)/issues",
            method: .get,
            queryItems: [
                URLQueryItem(name: "scope", value: scope),
                URLQueryItem(name: "status", value: status),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "limit", value: String(limit)),
            ]
        )
        return try await client.send(endpoint, as: RedmineIssueListDTO.self)
    }

    func issue(id: Int) async throws -> RedmineIssueDTO {
        try await client.send(Endpoint(path: "\(Self.base)/issues/\(id)", method: .get), as: RedmineIssueDTO.self)
    }

    func create(_ request: CreateIssueDTO) async throws -> RedmineIssueDTO {
        let endpoint = Endpoint(
            path: "\(Self.base)/issues",
            method: .post,
            body: try encoder.encode(request),
            contentType: "application/json"
        )
        return try await client.send(endpoint, as: RedmineIssueDTO.self)
    }

    func update(id: Int, request: UpdateIssueDTO) async throws -> RedmineIssueUpdateDTO {
        let endpoint = Endpoint(
            path: "\(Self.base)/issues/\(id)",
            method: .patch,
            body: try encoder.encode(request),
            contentType: "application/json"
        )
        return try await client.send(endpoint, as: RedmineIssueUpdateDTO.self)
    }
}

//
//  RedmineRepository.swift
//  college-ios-app
//

import Foundation

nonisolated protocol RedmineRepositoryProtocol: Sendable {
    func link(password: String) async throws -> RedmineAccount
    func unlink() async throws
    func projects() async throws -> [RedmineRef]
    func project(id: Int) async throws -> RedmineProject
    func issues(scope: IssueScope, status: IssueStatusFilter, offset: Int, limit: Int) async throws -> RedmineIssuePage
    func issue(id: Int) async throws -> RedmineIssueDetails
    func create(_ draft: IssueDraft) async throws -> RedmineIssueDetails
    func update(id: Int, change: IssueChange) async throws -> IssueUpdate
}

nonisolated final class RedmineRepository: RedmineRepositoryProtocol {

    private let api: RedmineAPIProtocol

    init(api: RedmineAPIProtocol) {
        self.api = api
    }

    func link(password: String) async throws -> RedmineAccount {
        RedmineParsing.account(from: try await api.link(password: password))
    }

    func unlink() async throws {
        try await api.unlink()
    }

    func projects() async throws -> [RedmineRef] {
        RedmineParsing.projects(from: try await api.projects())
    }

    func project(id: Int) async throws -> RedmineProject {
        guard let project = RedmineParsing.project(from: try await api.project(id: id)) else {
            throw APIError.decodingFailed
        }
        return project
    }

    func issues(scope: IssueScope, status: IssueStatusFilter, offset: Int, limit: Int) async throws -> RedmineIssuePage {
        let dto = try await api.issues(scope: scope.rawValue, status: status.rawValue, offset: offset, limit: limit)
        return RedmineParsing.page(from: dto)
    }

    func issue(id: Int) async throws -> RedmineIssueDetails {
        guard let details = RedmineParsing.details(from: try await api.issue(id: id)) else {
            throw APIError.decodingFailed
        }
        return details
    }

    func create(_ draft: IssueDraft) async throws -> RedmineIssueDetails {
        let response = try await api.create(RedmineParsing.createRequest(from: draft))
        guard let details = RedmineParsing.details(from: response) else { throw APIError.decodingFailed }
        return details
    }

    func update(id: Int, change: IssueChange) async throws -> IssueUpdate {
        let response = try await api.update(id: id, request: RedmineParsing.updateRequest(from: change))
        guard let update = RedmineParsing.update(from: response) else { throw APIError.decodingFailed }
        return update
    }
}

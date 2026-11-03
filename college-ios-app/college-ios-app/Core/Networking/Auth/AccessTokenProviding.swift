//
//  AccessTokenProviding.swift
//  college-ios-app
//

import Foundation

nonisolated protocol AccessTokenProviding: Sendable {
    func validAccessToken(forceRefresh: Bool) async throws -> String
}

extension AuthService: AccessTokenProviding {}

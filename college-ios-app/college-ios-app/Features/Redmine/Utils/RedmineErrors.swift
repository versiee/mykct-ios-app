//
//  RedmineErrors.swift
//  college-ios-app
//

import Foundation

nonisolated enum RedmineErrors {

    static let notLinked = "REDMINE_NOT_LINKED"
    static let invalidCredentials = "REDMINE_INVALID_CREDENTIALS"

    static func isNotLinked(_ error: Error) -> Bool {
        (error as? APIError)?.code == notLinked
    }

    static func message(for error: Error, fallback: String) -> String {
        if ErrorText.isConnectivity(error) { return "Нет связи с сервером" }
        return ErrorText.message(for: error) ?? fallback
    }
}

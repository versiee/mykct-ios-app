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

    static func mayBeApplied(_ error: Error) -> Bool {
        if ErrorText.isConnectivity(error) { return true }
        switch error as? APIError {
        case .server, .decodingFailed:
            return true
        case .statusCode(let status, _):
            return status >= 500
        case .api(let code, _, let status, _):
            return status >= 500 && code != "FEATURE_DISABLED"
        default:
            return false
        }
    }

    static func message(for error: Error, fallback: String) -> String {
        if ErrorText.isConnectivity(error) { return "Нет связи с сервером" }
        return ErrorText.message(for: error) ?? fallback
    }
}

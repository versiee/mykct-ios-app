//
//  ErrorText.swift
//  college-ios-app
//

import Foundation

nonisolated enum ErrorText {

    static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if case APIError.cancelled = error { return true }
        return false
    }

    static func isConnectivity(_ error: Error) -> Bool {
        switch error {
        case APIError.url, APIError.transport, is URLError:
            return true
        default:
            return false
        }
    }

    static func isRetryable(_ error: Error) -> Bool {
        guard let apiError = error as? APIError else { return true }
        switch apiError {
        case .unauthorized, .forbidden, .notFound, .decodingFailed:
            return false
        case .statusCode(let code, _):
            return !(400..<500).contains(code)
        case .api(_, _, let status, _):
            return !(400..<500).contains(status)
        default:
            return true
        }
    }

    static func isFeatureDisabled(_ error: Error) -> Bool {
        if case let APIError.api(code, _, _, _) = error { return code == "FEATURE_DISABLED" }
        return false
    }

    static func message(for error: Error) -> String? {
        (error as? LocalizedError)?.errorDescription
    }
}

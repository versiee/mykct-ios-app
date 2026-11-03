//
//  ChatBackoff.swift
//  college-ios-app
//

import Foundation

nonisolated enum ChatBackoff {

    static let ceiling: TimeInterval = 30

    static func delay(failures: Int, retryAfter: TimeInterval? = nil) -> Duration {
        let exponential = min(pow(2, Double(max(failures, 1) - 1)), ceiling)
        return .seconds(max(exponential, min(retryAfter ?? 0, APIError.maxRetryAfter)))
    }
}

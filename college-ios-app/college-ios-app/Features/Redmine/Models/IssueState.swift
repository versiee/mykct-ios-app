//
//  IssueState.swift
//  college-ios-app
//

import Foundation

nonisolated struct IssueState: Equatable, Sendable {
    var details: RedmineIssueDetails?
    var error: String?
    var canRetry: Bool = true
}

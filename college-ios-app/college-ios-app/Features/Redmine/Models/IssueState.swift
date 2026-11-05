//
//  IssueState.swift
//  college-ios-app
//

import Foundation

nonisolated enum IssueSheet: Hashable, Identifiable, Sendable {
    case status(RedmineStatus)
    case description
    case assignee

    var id: Self { self }
}

nonisolated struct IssueState: Equatable, Sendable {
    var details: RedmineIssueDetails?
    var error: String?
    var canRetry: Bool = true
    var isSending: Bool = false
    var isSaving: Bool = false
    var saveError: String?
    var members: [RedmineRef]?
    var membersError: String?
    var notice: String?
}

//
//  IssueListState.swift
//  college-ios-app
//

import Foundation

nonisolated enum IssueListGate: Equatable, Sendable {
    case loading
    case invite
    case offline
    case content
}

nonisolated struct IssueListState: Equatable, Sendable {
    var user: User?
    var isBootstrapping: Bool = true
    var hasStoredSession: Bool = false
    var isLinked: Bool = true
    var isReady: Bool = false
    var issues: [RedmineIssue] = []
    var total: Int = 0
    var hasMore: Bool = false
    var isLoaded: Bool = false
    var error: String?
    var isDisabled: Bool = false
    var isLoadingMore: Bool = false
    var moreError: String?
    var isLinking: Bool = false
    var linkError: String?
    var notice: String?

    var isAuthenticated: Bool { user != nil }

    var gate: IssueListGate {
        if isBootstrapping { return .loading }
        if isAuthenticated { return .content }
        return hasStoredSession ? .offline : .invite
    }
}

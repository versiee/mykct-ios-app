//
//  NewIssueState.swift
//  college-ios-app
//

import Foundation

nonisolated struct NewIssueState: Equatable, Sendable {
    var projects: [RedmineRef]?
    var projectsError: String?
    var project: RedmineProject?
    var projectError: String?
    var isSubmitting: Bool = false
    var error: String?
}

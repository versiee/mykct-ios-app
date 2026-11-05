//
//  PushRoute.swift
//  college-ios-app
//

import Foundation

nonisolated enum PushKind: String, Sendable {
    case published = "schedule_published"
    case changed = "schedule_changed"
    case chatMessage = "chat_message"
    case redmineIssue = "redmine_issue"
}

nonisolated enum PushRoute: Sendable, Equatable {
    case week(Date)
    case chat(String, title: String? = nil)
    case issue(Int)
}

nonisolated struct IssuePushArrival: Equatable, Sendable {
    let issueID: Int
    let serial: Int
}

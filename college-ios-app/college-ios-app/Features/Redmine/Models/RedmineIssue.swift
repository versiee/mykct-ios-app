//
//  RedmineIssue.swift
//  college-ios-app
//

import Foundation

nonisolated struct RedmineRef: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
}

nonisolated struct RedmineStatus: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let isClosed: Bool
}

nonisolated struct RedmineIssue: Identifiable, Equatable, Sendable {
    let id: Int
    var project: RedmineRef
    var tracker: RedmineRef
    var status: RedmineStatus
    var priority: RedmineRef
    var subject: String
    var author: RedmineRef
    var assignee: RedmineRef?
    var startDate: Date?
    var dueDate: Date?
    var isOverdue: Bool = false
    var doneRatio: Int
    var createdAt: Date?
    var updatedAt: Date?
}

nonisolated struct RedmineAttachment: Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    let size: Int
    let contentType: String
    let author: RedmineRef?
    let createdAt: Date?
}

nonisolated struct RedmineStatusChange: Equatable, Sendable {
    let from: String
    let to: String
}

nonisolated struct RedmineComment: Identifiable, Equatable, Sendable {
    let id: Int
    let user: RedmineRef?
    let notes: String
    let isPrivate: Bool
    let statusChange: RedmineStatusChange?
    let createdAt: Date?
}

nonisolated struct RedmineIssueDetails: Equatable, Sendable {
    var issue: RedmineIssue
    var description: String
    var webURL: URL?
    var allowedStatuses: [RedmineStatus]
    var attachments: [RedmineAttachment]
    var comments: [RedmineComment]
}

nonisolated struct RedmineIssuePage: Equatable, Sendable {
    let issues: [RedmineIssue]
    let total: Int
    let hasMore: Bool
}

nonisolated struct RedmineProject: Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    let trackers: [RedmineRef]
    let members: [RedmineRef]
}

nonisolated struct RedmineAccount: Equatable, Sendable {
    let isLinked: Bool
    let user: RedmineRef?
}

nonisolated enum IssueScope: String, CaseIterable, Identifiable, Sendable {
    case assigned
    case created

    var id: String { rawValue }

    var title: String {
        switch self {
        case .assigned: "Назначенные"
        case .created: "Созданные"
        }
    }
}

nonisolated enum IssueStatusFilter: String, CaseIterable, Identifiable, Sendable {
    case open
    case closed
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .open: "Открытые"
        case .closed: "Закрытые"
        case .all: "Все"
        }
    }
}

nonisolated struct IssueChange: Equatable, Sendable {
    var statusID: Int?
    var description: String?
    var assigneeID: Int?
    var notes: String?

    static let unassigned = 0
}

nonisolated struct IssueUpdate: Equatable, Sendable {
    let details: RedmineIssueDetails?
    let notApplied: [String]
}

nonisolated struct IssueDraft: Equatable, Sendable {
    var projectID: Int
    var trackerID: Int?
    var subject: String
    var description: String
    var assigneeID: Int?
    var dueDate: Date?
}

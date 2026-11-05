//
//  RedmineDTO.swift
//  college-ios-app
//

import Foundation

nonisolated struct RedmineRefDTO: Decodable, Sendable {
    let id: Int
    let name: String

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(Int.self, forKey: .id) ?? 0
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case id, name
    }
}

nonisolated struct RedmineStatusDTO: Decodable, Sendable {
    let id: Int
    let name: String
    let isClosed: Bool

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(Int.self, forKey: .id) ?? 0
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        isClosed = try container.decodeIfPresent(Bool.self, forKey: .isClosed) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case id, name
        case isClosed = "is_closed"
    }
}

nonisolated struct RedmineAttachmentDTO: Decodable, Sendable {
    let id: Int
    let name: String
    let size: Int
    let contentType: String
    let author: RedmineRefDTO?
    let createdAt: String

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(Int.self, forKey: .id) ?? 0
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        size = try container.decodeIfPresent(Int.self, forKey: .size) ?? 0
        contentType = try container.decodeIfPresent(String.self, forKey: .contentType) ?? ""
        author = try container.decodeIfPresent(RedmineRefDTO.self, forKey: .author)
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case id, name, size, author
        case contentType = "content_type"
        case createdAt = "created_at"
    }
}

nonisolated struct RedmineStatusChangeDTO: Decodable, Sendable {
    let from: String
    let to: String

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        from = try container.decodeIfPresent(String.self, forKey: .from) ?? ""
        to = try container.decodeIfPresent(String.self, forKey: .to) ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case from, to
    }
}

nonisolated struct RedmineCommentDTO: Decodable, Sendable {
    let id: Int
    let user: RedmineRefDTO?
    let notes: String
    let isPrivate: Bool
    let statusChange: RedmineStatusChangeDTO?
    let createdAt: String

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(Int.self, forKey: .id) ?? 0
        user = try container.decodeIfPresent(RedmineRefDTO.self, forKey: .user)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        isPrivate = try container.decodeIfPresent(Bool.self, forKey: .isPrivate) ?? false
        statusChange = try container.decodeIfPresent(RedmineStatusChangeDTO.self, forKey: .statusChange)
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
    }

    enum CodingKeys: String, CodingKey {
        case id, user, notes
        case isPrivate = "private"
        case statusChange = "status_change"
        case createdAt = "created_at"
    }
}

nonisolated struct RedmineIssueDTO: Decodable, Sendable {
    let id: Int
    let project: RedmineRefDTO?
    let tracker: RedmineRefDTO?
    let status: RedmineStatusDTO?
    let priority: RedmineRefDTO?
    let subject: String
    let author: RedmineRefDTO?
    let assignedTo: RedmineRefDTO?
    let startDate: String
    let dueDate: String
    let overdue: Bool
    let doneRatio: Int
    let createdAt: String
    let updatedAt: String
    let description: String
    let webURL: String
    let allowedStatuses: [RedmineStatusDTO]
    let attachments: [RedmineAttachmentDTO]
    let comments: [RedmineCommentDTO]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(Int.self, forKey: .id) ?? 0
        project = try container.decodeIfPresent(RedmineRefDTO.self, forKey: .project)
        tracker = try container.decodeIfPresent(RedmineRefDTO.self, forKey: .tracker)
        status = try container.decodeIfPresent(RedmineStatusDTO.self, forKey: .status)
        priority = try container.decodeIfPresent(RedmineRefDTO.self, forKey: .priority)
        subject = try container.decodeIfPresent(String.self, forKey: .subject) ?? ""
        author = try container.decodeIfPresent(RedmineRefDTO.self, forKey: .author)
        assignedTo = try container.decodeIfPresent(RedmineRefDTO.self, forKey: .assignedTo)
        startDate = try container.decodeIfPresent(String.self, forKey: .startDate) ?? ""
        dueDate = try container.decodeIfPresent(String.self, forKey: .dueDate) ?? ""
        overdue = try container.decodeIfPresent(Bool.self, forKey: .overdue) ?? false
        doneRatio = try container.decodeIfPresent(Int.self, forKey: .doneRatio) ?? 0
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt) ?? ""
        description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        webURL = try container.decodeIfPresent(String.self, forKey: .webURL) ?? ""
        allowedStatuses = try container.decodeIfPresent([RedmineStatusDTO].self, forKey: .allowedStatuses) ?? []
        attachments = try container.decodeIfPresent([RedmineAttachmentDTO].self, forKey: .attachments) ?? []
        comments = try container.decodeIfPresent([RedmineCommentDTO].self, forKey: .comments) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case id, project, tracker, status, priority, subject, author, description, attachments, comments, overdue
        case assignedTo = "assigned_to"
        case startDate = "start_date"
        case dueDate = "due_date"
        case doneRatio = "done_ratio"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case webURL = "web_url"
        case allowedStatuses = "allowed_statuses"
    }
}

nonisolated struct RedmineIssueListDTO: Decodable, Sendable {
    let issues: [RedmineIssueDTO]
    let total: Int
    let hasMore: Bool

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        issues = try container.decodeIfPresent([RedmineIssueDTO].self, forKey: .issues) ?? []
        total = try container.decodeIfPresent(Int.self, forKey: .total) ?? 0
        hasMore = try container.decodeIfPresent(Bool.self, forKey: .hasMore) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case issues, total
        case hasMore = "has_more"
    }
}

nonisolated struct RedmineIssueUpdateDTO: Decodable, Sendable {
    let issue: RedmineIssueDTO?
    let notApplied: [String]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        issue = try container.decodeIfPresent(RedmineIssueDTO.self, forKey: .issue)
        notApplied = try container.decodeIfPresent([String].self, forKey: .notApplied) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case issue
        case notApplied = "not_applied"
    }
}

nonisolated struct RedmineAccountDTO: Decodable, Sendable {
    let linked: Bool
    let redmineUser: RedmineRefDTO?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        linked = try container.decodeIfPresent(Bool.self, forKey: .linked) ?? false
        redmineUser = try container.decodeIfPresent(RedmineRefDTO.self, forKey: .redmineUser)
    }

    enum CodingKeys: String, CodingKey {
        case linked
        case redmineUser = "redmine_user"
    }
}

nonisolated struct RedmineProjectListDTO: Decodable, Sendable {
    let projects: [RedmineRefDTO]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        projects = try container.decodeIfPresent([RedmineRefDTO].self, forKey: .projects) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case projects
    }
}

nonisolated struct RedmineProjectDTO: Decodable, Sendable {
    let id: Int
    let name: String
    let trackers: [RedmineRefDTO]
    let members: [RedmineRefDTO]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(Int.self, forKey: .id) ?? 0
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        trackers = try container.decodeIfPresent([RedmineRefDTO].self, forKey: .trackers) ?? []
        members = try container.decodeIfPresent([RedmineRefDTO].self, forKey: .members) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case id, name, trackers, members
    }
}

nonisolated struct RedmineLinkDTO: Encodable, Sendable {
    let password: String
}

nonisolated struct CreateIssueDTO: Encodable, Sendable {
    let projectID: Int
    let trackerID: Int?
    let subject: String
    let description: String?
    let assignedToID: Int?
    let dueDate: String?

    enum CodingKeys: String, CodingKey {
        case subject, description
        case projectID = "project_id"
        case trackerID = "tracker_id"
        case assignedToID = "assigned_to_id"
        case dueDate = "due_date"
    }
}

nonisolated struct UpdateIssueDTO: Encodable, Sendable {
    let statusID: Int?
    let description: String?
    let assignedToID: Int?
    let notes: String?

    enum CodingKeys: String, CodingKey {
        case description, notes
        case statusID = "status_id"
        case assignedToID = "assigned_to_id"
    }
}

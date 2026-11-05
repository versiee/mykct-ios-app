//
//  RedmineParsing.swift
//  college-ios-app
//

import Foundation

nonisolated enum RedmineParsing {

    private static let webSchemes: Set<String> = ["http", "https"]

    static func page(from dto: RedmineIssueListDTO) -> RedmineIssuePage {
        let issues = dto.issues.compactMap(issue(from:))
        return RedmineIssuePage(issues: issues, total: max(dto.total, issues.count), hasMore: dto.hasMore)
    }

    static func issue(from dto: RedmineIssueDTO) -> RedmineIssue? {
        guard dto.id > 0 else { return nil }

        return RedmineIssue(
            id: dto.id,
            project: ref(from: dto.project) ?? RedmineRef(id: 0, name: ""),
            tracker: ref(from: dto.tracker) ?? RedmineRef(id: 0, name: ""),
            status: dto.status.flatMap(status(from:)) ?? RedmineStatus(id: 0, name: "", isClosed: false),
            priority: ref(from: dto.priority) ?? RedmineRef(id: 0, name: ""),
            subject: dto.subject,
            author: ref(from: dto.author) ?? RedmineRef(id: 0, name: ""),
            assignee: ref(from: dto.assignedTo),
            startDate: ScheduleParsing.date(from: dto.startDate),
            dueDate: ScheduleParsing.date(from: dto.dueDate),
            doneRatio: min(max(dto.doneRatio, 0), 100),
            createdAt: ScheduleParsing.timestamp(from: dto.createdAt),
            updatedAt: ScheduleParsing.timestamp(from: dto.updatedAt)
        )
    }

    static func details(from dto: RedmineIssueDTO) -> RedmineIssueDetails? {
        guard let issue = issue(from: dto) else { return nil }

        return RedmineIssueDetails(
            issue: issue,
            description: dto.description,
            webURL: URL(string: dto.webURL).flatMap { webSchemes.contains($0.scheme?.lowercased() ?? "") ? $0 : nil },
            allowedStatuses: dto.allowedStatuses.compactMap(status(from:)),
            attachments: dto.attachments.compactMap(attachment(from:)),
            comments: dto.comments.compactMap(comment(from:))
        )
    }

    static func update(from dto: RedmineIssueUpdateDTO) -> IssueUpdate? {
        guard let details = dto.issue.flatMap(details(from:)) else { return nil }
        return IssueUpdate(details: details, notApplied: dto.notApplied)
    }

    static func account(from dto: RedmineAccountDTO) -> RedmineAccount {
        RedmineAccount(isLinked: dto.linked, user: ref(from: dto.redmineUser))
    }

    static func projects(from dto: RedmineProjectListDTO) -> [RedmineRef] {
        dto.projects.compactMap(ref(from:))
    }

    static func project(from dto: RedmineProjectDTO) -> RedmineProject? {
        guard dto.id > 0 else { return nil }

        return RedmineProject(
            id: dto.id,
            name: dto.name,
            trackers: dto.trackers.compactMap(ref(from:)),
            members: dto.members.compactMap(ref(from:))
        )
    }

    static func createRequest(from draft: IssueDraft) -> CreateIssueDTO {
        let description = draft.description.trimmingCharacters(in: .whitespacesAndNewlines)
        return CreateIssueDTO(
            projectID: draft.projectID,
            trackerID: draft.trackerID,
            subject: draft.subject.trimmingCharacters(in: .whitespacesAndNewlines),
            description: description.isEmpty ? nil : draft.description,
            assignedToID: draft.assigneeID,
            dueDate: draft.dueDate.map(ScheduleParsing.requestString(from:))
        )
    }

    static func updateRequest(from change: IssueChange) -> UpdateIssueDTO {
        let notes = change.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        return UpdateIssueDTO(
            statusID: change.statusID,
            description: change.description,
            assignedToID: change.assigneeID,
            notes: notes?.isEmpty == false ? notes : nil
        )
    }

    // MARK: - Parts

    private static func ref(from dto: RedmineRefDTO?) -> RedmineRef? {
        guard let dto, dto.id > 0 else { return nil }
        return RedmineRef(id: dto.id, name: dto.name)
    }

    private static func status(from dto: RedmineStatusDTO) -> RedmineStatus? {
        guard dto.id > 0 else { return nil }
        return RedmineStatus(id: dto.id, name: dto.name, isClosed: dto.isClosed)
    }

    private static func attachment(from dto: RedmineAttachmentDTO) -> RedmineAttachment? {
        guard dto.id > 0 else { return nil }

        return RedmineAttachment(
            id: dto.id,
            name: dto.name,
            size: max(dto.size, 0),
            contentType: dto.contentType,
            author: ref(from: dto.author),
            createdAt: ScheduleParsing.timestamp(from: dto.createdAt)
        )
    }

    private static func comment(from dto: RedmineCommentDTO) -> RedmineComment? {
        let change = dto.statusChange.flatMap { change in
            change.from.isEmpty && change.to.isEmpty ? nil : RedmineStatusChange(from: change.from, to: change.to)
        }
        guard dto.id > 0, !dto.notes.isEmpty || change != nil else { return nil }

        return RedmineComment(
            id: dto.id,
            user: ref(from: dto.user),
            notes: dto.notes,
            isPrivate: dto.isPrivate,
            statusChange: change,
            createdAt: ScheduleParsing.timestamp(from: dto.createdAt)
        )
    }
}

//
//  ChatMedia.swift
//  college-ios-app
//

import Foundation

nonisolated enum PickedMedia: Sendable {
    case image(Data)
    case video(URL)
    case file(URL)
}

nonisolated struct AttachmentDraft: Identifiable, Equatable, Sendable {
    let id: UUID
    let kind: ChatAttachmentKind
    let fileURL: URL
    let name: String
    let size: Int
    var width: Int?
    var height: Int?
    var durationMs: Int?
    var thumb: Data?
}

nonisolated struct UploadForm: Equatable, Sendable {
    let attachmentID: String
    let url: URL
    let fields: [String: String]
    var expiresAt: Date?
}

nonisolated struct BubbleMedia: Identifiable, Equatable, Sendable {
    let id: String
    let kind: ChatAttachmentKind
    let name: String
    let size: Int
    let width: Int?
    let height: Int?
    let durationMs: Int?
    let thumb: Data?
    let url: URL?

    init(attachment: ChatAttachment) {
        id = attachment.id
        kind = attachment.kind
        name = attachment.name
        size = attachment.size
        width = attachment.width
        height = attachment.height
        durationMs = attachment.durationMs
        thumb = attachment.thumb
        url = attachment.url
    }

    init(draft: AttachmentDraft) {
        id = draft.id.uuidString
        kind = draft.kind
        name = draft.name
        size = draft.size
        width = draft.width
        height = draft.height
        durationMs = draft.durationMs
        thumb = draft.thumb
        url = draft.fileURL
    }
}

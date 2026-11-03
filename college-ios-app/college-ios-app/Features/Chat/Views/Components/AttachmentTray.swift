//
//  AttachmentTray.swift
//  college-ios-app
//

import SwiftUI
import UIKit

private let tileSide: CGFloat = 64

struct AttachmentTray: View {
    @Environment(\.colors) private var colors

    let drafts: [AttachmentDraft]
    let preparing: [UUID]
    let onRemove: (UUID) -> Void
    let preview: (BubbleMedia) -> MediaLoad

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(drafts) { draft in
                    tile(draft)
                }
                ForEach(preparing, id: \.self) { id in
                    Swirl()
                        .frame(width: 24, height: 24)
                        .frame(width: tileSide, height: tileSide)
                        .glassSurface(RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous))
                        .overlay(alignment: .topTrailing) { removeButton(id) }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func tile(_ draft: AttachmentDraft) -> some View {
        preview(draft)
            .frame(width: tileSide, height: tileSide)
            .clipShape(RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous))
            .overlay(alignment: .topTrailing) { removeButton(draft.id) }
    }

    private func removeButton(_ id: UUID) -> some View {
        Button {
            onRemove(id)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(colors.onSurface)
                .frame(width: 22, height: 22)
                .glassSurface(Circle())
        }
        .buttonStyle(.plain)
        .padding(4)
        .accessibilityLabel("Убрать вложение")
    }

    @ViewBuilder
    private func preview(_ draft: AttachmentDraft) -> some View {
        if draft.kind == .file {
            VStack(spacing: 4) {
                Image(systemName: "doc.fill")
                    .font(.system(size: 18))
                Text(draft.name)
                    .textStyle(AppType.labelSmall)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 4)
            }
            .foregroundStyle(colors.onSurfaceVariant)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.surfaceVariant)
        } else {
            let media = BubbleMedia(draft: draft)
            MediaPreview(media: media, load: preview(media))
        }
    }
}

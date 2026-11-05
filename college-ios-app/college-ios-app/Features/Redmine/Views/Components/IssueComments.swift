//
//  IssueComments.swift
//  college-ios-app
//

import SwiftUI

struct IssueComments: View {
    @Environment(\.colors) private var colors

    let comments: [RedmineComment]
    let now: Date

    var body: some View {
        IssueSection(title: comments.isEmpty ? "Комментарии" : "Комментарии · \(comments.count)") {
            if comments.isEmpty {
                Text("Комментариев пока нет")
                    .textStyle(AppType.bodyLarge)
                    .foregroundStyle(colors.onSurfaceVariant)
                    .padding(Metrics.cardPadding)
            } else {
                ForEach(Array(comments.enumerated()), id: \.element.id) { index, comment in
                    if index > 0 {
                        IssueDivider(inset: Metrics.cardPadding)
                    }
                    CommentRow(comment: comment, now: now)
                }
            }
        }
    }
}

private struct CommentRow: View {
    @Environment(\.colors) private var colors

    let comment: RedmineComment
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(comment.user?.name ?? "Redmine")
                    .textStyle(AppType.labelLarge)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)

                if comment.isPrivate {
                    Label("Приватный", systemImage: "lock.fill")
                        .textStyle(AppType.labelSmall)
                        .foregroundStyle(colors.warning)
                }

                Spacer(minLength: 8)

                if let date = comment.createdAt {
                    Text(RedmineFormat.timestamp(date, now: now))
                        .textStyle(AppType.labelMedium)
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                }
            }

            if let change = comment.statusChange {
                Label(
                    change.from.isEmpty ? change.to : "\(change.from) → \(change.to)",
                    systemImage: "arrow.triangle.2.circlepath"
                )
                .textStyle(AppType.labelLarge)
                .foregroundStyle(colors.accentText)
                .accessibilityLabel("Статус: \(change.from) → \(change.to)")
            }

            if !comment.notes.isEmpty {
                Text(comment.notes)
                    .textStyle(AppType.bodyLarge)
                    .foregroundStyle(colors.onSurface)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

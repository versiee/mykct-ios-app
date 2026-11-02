//
//  MessageBubble.swift
//  college-ios-app
//

import SwiftUI
import UIKit

private let oppositeInset: CGFloat = 48

struct MessageBubble: View {
    @Environment(\.colors) private var colors

    let bubble: ChatBubble
    let canDelete: Bool
    let onRetry: () -> Void
    let onDiscard: () -> Void
    let onDelete: () -> Void

    private var shape: BubbleShape {
        BubbleShape(isOwn: bubble.isOwn, isFirst: bubble.isFirst, hasTail: bubble.hasTail)
    }

    var body: some View {
        VStack(alignment: bubble.isOwn ? .trailing : .leading, spacing: 4) {
            card

            if case .failed(let reason) = bubble.status {
                failure(reason)
            }
        }
        .frame(maxWidth: .infinity, alignment: bubble.isOwn ? .trailing : .leading)
        .padding(bubble.isOwn ? .leading : .trailing, oppositeInset)
        .padding(bubble.isOwn ? .trailing : .leading, BubbleShape.tailWidth)
    }

    // MARK: - Parts

    private var card: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let author = bubble.author {
                Text(author)
                    .textStyle(AppType.labelLarge)
                    .foregroundStyle(colors.accentText)
                    .lineLimit(1)
            }

            if bubble.attachments > 0 {
                Label("Вложение, обновите приложение", systemImage: "paperclip")
                    .textStyle(AppType.labelMedium)
                    .foregroundStyle(secondary)
            }

            Text("\(Text(verbatim: bubble.content))\(metaSpacer)")
                .textStyle(AppType.bodyLarge)
                .foregroundStyle(primary)
                .overlay(alignment: .bottomTrailing) { meta }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(fill, in: shape)
        .contentShape(.contextMenuPreview, shape)
        .contextMenu { menu }
    }

    private var metaSpacer: Text {
        let icon = bubble.status == .sent ? "" : "\u{00A0}\u{00A0}\u{00A0}\u{00A0}"
        return Text(verbatim: " \u{00A0}" + ChatFormat.time(bubble.time) + icon)
            .font(AppType.labelSmall.font)
            .foregroundStyle(.clear)
    }

    private var meta: some View {
        HStack(spacing: 3) {
            Text(ChatFormat.time(bubble.time))

            switch bubble.status {
            case .sent:
                EmptyView()
            case .sending:
                Image(systemName: "clock")
            case .failed:
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(colors.danger)
            }
        }
        .textStyle(AppType.labelSmall)
        .foregroundStyle(secondary)
    }

    @ViewBuilder
    private var menu: some View {
        if !bubble.content.isEmpty {
            Button("Скопировать", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = bubble.content
            }
        }

        if case .failed = bubble.status {
            Button("Повторить", systemImage: "arrow.clockwise", action: onRetry)
            Button("Удалить", systemImage: "trash", role: .destructive, action: onDiscard)
        } else if canDelete, bubble.seq != nil {
            Button("Удалить", systemImage: "trash", role: .destructive, action: onDelete)
        }
    }

    private func failure(_ reason: String) -> some View {
        HStack(spacing: 8) {
            Text(reason)
                .textStyle(AppType.labelMedium)
                .foregroundStyle(colors.danger)

            Button("Повторить", action: onRetry)
                .textStyle(AppType.labelLarge)
                .foregroundStyle(colors.accentText)
                .buttonStyle(.plain)
        }
    }

    // MARK: - Colors

    private var fill: Color {
        if bubble.isOwn { return colors.primary }
        return colors.isDark ? colors.surfaceVariant : colors.surface
    }

    private var primary: Color {
        bubble.isOwn ? colors.onPrimary : colors.onSurface
    }

    private var secondary: Color {
        bubble.isOwn ? colors.onPrimary.opacity(0.7) : colors.onSurfaceVariant
    }
}

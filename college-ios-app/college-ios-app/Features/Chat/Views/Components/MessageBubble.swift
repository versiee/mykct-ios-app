//
//  MessageBubble.swift
//  college-ios-app
//

import SwiftUI
import UIKit

private let oppositeInset: CGFloat = 48
private let mediaWidth: CGFloat = 240
private let mediaRadius: CGFloat = 14

struct MessageBubble: View {
    @Environment(\.colors) private var colors
    @Environment(\.openURL) private var openURL

    let bubble: ChatBubble
    let canDelete: Bool
    let onRetry: () -> Void
    let onDiscard: () -> Void
    let onDelete: () -> Void
    let onOpen: (BubbleMedia) -> Void
    let preview: (BubbleMedia) -> MediaLoad
    let openingID: String?

    @State private var isConfirmingDelete = false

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

            if !bubble.media.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(bubble.media) { media in
                        attachment(media)
                    }
                }
                .padding(.horizontal, -6)
                .padding(.vertical, 2)
                .overlay(alignment: .bottomTrailing) {
                    if bubble.content.isEmpty {
                        meta(colors.onMediaScrim)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(colors.mediaScrim, in: Capsule())
                            .padding(4)
                    }
                }
            }

            if !bubble.content.isEmpty || bubble.media.isEmpty {
                Text("\(Text(linked))\(metaSpacer)")
                    .textStyle(AppType.bodyLarge)
                    .foregroundStyle(primary)
                    .tint(bubble.isOwn ? colors.onPrimary : colors.accentText)
                    .overlay(alignment: .bottomTrailing) { meta(secondary) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(fill, in: shape)
        .contentShape(.contextMenuPreview, shape)
        .contextMenu { menu }
        .confirmationDialog(
            "Удалить сообщение для всех?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Удалить", role: .destructive, action: onDelete)
        } message: {
            Text("Сообщение пропадёт у всех участников, вернуть его нельзя")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
        .accessibilityValue(spokenMeta)
        .accessibilityActions {
            ForEach(bubble.media) { media in
                Button("Открыть: \(ChatFormat.spoken(media))") { tap(media) }
            }
            ForEach(ChatFormat.links(in: bubble.content), id: \.url) { link in
                Button("Открыть ссылку \(link.url.host() ?? link.url.absoluteString)") { openURL(link.url) }
            }
        }
    }

    private func tap(_ media: BubbleMedia) {
        guard media.kind != .file else { return onOpen(media) }
        let load = preview(media)
        if load.isFailed { load.retry(media) } else { onOpen(media) }
    }

    @ViewBuilder
    private func attachment(_ media: BubbleMedia) -> some View {
        switch media.kind {
        case .image, .video:
            Button {
                tap(media)
            } label: {
                MediaPreview(media: media, load: preview(media))
                    .frame(width: mediaWidth, height: mediaHeight(media))
                    .clipShape(RoundedRectangle(cornerRadius: mediaRadius, style: .continuous))
                    .overlay {
                        if media.kind == .video { videoBadge(media) }
                    }
            }
            .buttonStyle(.plain)

        case .file:
            Button {
                onOpen(media)
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        if media.id == openingID {
                            Swirl(color: bubble.isOwn ? colors.primary : colors.onPrimary)
                                .frame(width: 20, height: 20)
                        } else {
                            Image(systemName: "doc.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(bubble.isOwn ? colors.primary : colors.onPrimary)
                        }
                    }
                    .frame(width: 40, height: 40)
                    .background(bubble.isOwn ? colors.onPrimary : colors.primary, in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(media.name)
                            .textStyle(AppType.labelLarge)
                            .foregroundStyle(primary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                        Text(ChatFormat.size(media.size))
                            .textStyle(AppType.labelMedium)
                            .foregroundStyle(secondary)
                    }
                }
                .frame(maxWidth: mediaWidth, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func videoBadge(_ media: BubbleMedia) -> some View {
        ZStack(alignment: .bottomLeading) {
            Image(systemName: "play.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(colors.onSurface)
                .frame(width: 48, height: 48)
                .glassSurface(Circle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let duration = media.durationMs {
                Text(ChatFormat.duration(milliseconds: duration))
                    .textStyle(AppType.labelSmall)
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .glassSurface(Capsule())
                    .padding(8)
            }
        }
    }

    private func mediaHeight(_ media: BubbleMedia) -> CGFloat {
        guard let width = media.width, let height = media.height, width > 0, height > 0 else {
            return mediaWidth * 3 / 4
        }
        return min(max(mediaWidth * CGFloat(height) / CGFloat(width), 120), 320)
    }

    private var linked: AttributedString {
        var text = AttributedString(bubble.content)
        for link in ChatFormat.links(in: bubble.content) {
            guard let lower = AttributedString.Index(link.range.lowerBound, within: text),
                  let upper = AttributedString.Index(link.range.upperBound, within: text)
            else { continue }
            text[lower..<upper].link = link.url
            text[lower..<upper].underlineStyle = .single
        }
        return text
    }

    private var metaSpacer: Text {
        let icon = bubble.status == .sent ? "" : "\u{00A0}\u{00A0}\u{00A0}\u{00A0}"
        return Text(verbatim: " \u{00A0}" + ChatFormat.time(bubble.time) + icon)
            .font(AppType.labelSmall.font)
            .foregroundStyle(.clear)
    }

    private func meta(_ color: Color) -> some View {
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
        .foregroundStyle(color)
    }

    @ViewBuilder
    private var menu: some View {
        if !bubble.content.isEmpty {
            Button("Скопировать", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = bubble.content
            }
        }

        if let url = ChatFormat.links(in: bubble.content).first?.url {
            Button("Скопировать ссылку", systemImage: "link") {
                UIPasteboard.general.url = url
            }
        }

        if case .failed = bubble.status {
            Button("Повторить", systemImage: "arrow.clockwise", action: onRetry)
            Button("Удалить", systemImage: "trash", role: .destructive, action: onDiscard)
        } else if bubble.status == .sending {
            Button("Отменить", systemImage: "xmark", role: .destructive, action: onDiscard)
        } else if canDelete, bubble.seq != nil {
            Button("Удалить", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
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

    // MARK: - Accessibility

    private var spokenText: String {
        let parts = [bubble.speaker] + bubble.media.map(ChatFormat.spoken) + [bubble.content]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private var spokenMeta: String {
        let time = ChatFormat.time(bubble.time)
        switch bubble.status {
        case .sent: return time
        case .sending: return "\(time), отправляется"
        case .failed: return "\(time), не отправлено"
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

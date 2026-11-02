//
//  ChatListRow.swift
//  college-ios-app
//

import SwiftUI

private let avatarSide: CGFloat = 48

struct ChatListRow: View {
    @Environment(\.colors) private var colors

    let chat: Chat
    let userID: String

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Metrics.listRowRadius, style: .continuous)
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: Self.symbol(for: chat.kind))
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(colors.primary)
                .frame(width: avatarSide, height: avatarSide)
                .background(colors.primary.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(chat.title)
                        .textStyle(AppType.titleMedium)
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let date = chat.lastMessage?.createdAt {
                        Text(ChatFormat.listTime(date, now: .now))
                            .textStyle(AppType.labelMedium)
                            .foregroundStyle(chat.unreadCount > 0 ? colors.accentText : colors.onSurfaceVariant)
                    }
                }

                HStack(alignment: .top, spacing: 8) {
                    preview
                        .textStyle(AppType.bodyMedium)
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if chat.unreadCount > 0 {
                        badge
                    }
                }
            }
        }
        .padding(14)
        .contentShape(shape)
        .glassSurface(shape, interactive: true)
    }

    // MARK: - Parts

    private var preview: Text {
        guard let message = chat.lastMessage else { return Text("Сообщений пока нет") }

        let author = message.sender.id == userID ? "Вы" : ChatFormat.shortName(message.sender.name)
        let snippet = Text(verbatim: ChatFormat.snippet(message))
        guard !author.isEmpty else { return snippet }

        return Text("\(Text(verbatim: author + ": ").foregroundStyle(colors.onSurface))\(snippet)")
    }

    private var badge: some View {
        Text(chat.unreadCount > 99 ? "99+" : "\(chat.unreadCount)")
            .textStyle(AppType.labelLarge)
            .foregroundStyle(colors.onPrimary)
            .padding(.horizontal, 7)
            .frame(minWidth: 22, minHeight: 22)
            .background(colors.primary, in: Capsule())
    }

    private static func symbol(for kind: ChatKind) -> String {
        switch kind {
        case .group: "person.3.fill"
        case .course: "megaphone.fill"
        case .profile: "chevron.left.forwardslash.chevron.right"
        case .english: "character.bubble.fill"
        case .other: "bubble.left.and.bubble.right.fill"
        }
    }
}

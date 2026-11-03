//
//  ChatComposer.swift
//  college-ios-app
//

import SwiftUI

private let fieldRadius: CGFloat = 21
private let buttonSide: CGFloat = 42
private let counterThreshold = 100

struct ChatComposer: View {
    @Environment(\.colors) private var colors

    @Binding var text: String
    let limit: Int
    let drafts: [AttachmentDraft]
    let preparing: [UUID]
    let canAttach: Bool
    let onPickMedia: () -> Void
    let onPickFile: () -> Void
    let onRemove: (UUID) -> Void
    let preview: (BubbleMedia) -> MediaLoad
    let onSend: () -> Void

    private var length: Int {
        ChatFormat.length(text)
    }

    private var canSend: Bool {
        (!drafts.isEmpty || length > 0) && length <= limit
    }

    var body: some View {
        VStack(spacing: 8) {
            if length > limit - counterThreshold {
                Text("\(limit - length)")
                    .textStyle(AppType.labelMedium)
                    .foregroundStyle(length > limit ? colors.danger : colors.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 4)
                    .accessibilityLabel(length > limit
                        ? "Лишних символов: \(length - limit)"
                        : "Осталось символов: \(limit - length)")
            }

            if !drafts.isEmpty || !preparing.isEmpty {
                AttachmentTray(drafts: drafts, preparing: preparing, onRemove: onRemove, preview: preview)
            }

            HStack(alignment: .bottom, spacing: 8) {
                attachButton

                TextField("Сообщение", text: $text, axis: .vertical)
                    .textStyle(AppType.bodyLarge)
                    .foregroundStyle(colors.onSurface)
                    .tint(colors.primary)
                    .lineLimit(1...6)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .glassSurface(RoundedRectangle(cornerRadius: fieldRadius, style: .continuous))

                sendButton
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var attachButton: some View {
        Menu {
            Button("Фото или видео", systemImage: "photo.on.rectangle", action: onPickMedia)
            Button("Файл", systemImage: "doc", action: onPickFile)
        } label: {
            Image(systemName: "paperclip")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(canAttach ? colors.onSurface : colors.onSurfaceVariant)
                .frame(width: buttonSide, height: buttonSide)
                .contentShape(Circle())
        }
        .disabled(!canAttach)
        .glassSurface(Circle())
        .accessibilityLabel("Прикрепить")
    }

    @ViewBuilder
    private var sendButton: some View {
        let button = Button(action: onSend) {
            Image(systemName: "arrow.up")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(canSend ? colors.onPrimary : colors.onSurfaceVariant)
                .frame(width: buttonSide, height: buttonSide)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!canSend)
        .accessibilityLabel("Отправить")

        if canSend {
            button.accentGlass(Circle(), interactive: true)
        } else {
            button.glassSurface(Circle())
        }
    }
}

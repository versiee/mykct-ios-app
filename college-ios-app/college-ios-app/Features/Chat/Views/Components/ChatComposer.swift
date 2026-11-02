//
//  ChatComposer.swift
//  college-ios-app
//

import SwiftUI

private let fieldRadius: CGFloat = 21
private let buttonSide: CGFloat = 42

struct ChatComposer: View {
    @Environment(\.colors) private var colors

    @Binding var text: String
    let onSend: () -> Void

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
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
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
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

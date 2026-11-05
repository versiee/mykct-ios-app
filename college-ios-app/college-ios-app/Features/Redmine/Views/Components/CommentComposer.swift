//
//  CommentComposer.swift
//  college-ios-app
//

import SwiftUI

private let fieldRadius: CGFloat = 21
private let buttonSide: CGFloat = 42

struct CommentComposer: View {
    @Environment(\.colors) private var colors

    @Binding var text: String
    let isSending: Bool
    let canSend: Bool
    let onSend: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Комментарий", text: $text, axis: .vertical)
                .textStyle(AppType.bodyLarge)
                .foregroundStyle(colors.onSurface)
                .tint(colors.primary)
                .lineLimit(1...6)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .glassSurface(RoundedRectangle(cornerRadius: fieldRadius, style: .continuous))

            Button(action: onSend) {
                Group {
                    if isSending {
                        ProgressView()
                            .tint(colors.onSurface)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(canSend ? colors.onPrimary : colors.onSurfaceVariant)
                    }
                }
                .frame(width: buttonSide, height: buttonSide)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .modifier(SendSurface(isActive: canSend))
            .accessibilityLabel("Отправить комментарий")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

private struct SendSurface: ViewModifier {
    let isActive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isActive {
            content.accentGlass(Circle(), interactive: true)
        } else {
            content.glassSurface(Circle())
        }
    }
}

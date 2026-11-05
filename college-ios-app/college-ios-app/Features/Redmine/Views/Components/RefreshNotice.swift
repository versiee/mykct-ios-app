//
//  RefreshNotice.swift
//  college-ios-app
//

import SwiftUI

struct RefreshNotice: View {
    @Environment(\.colors) private var colors

    let message: String
    let onRetry: () -> Void

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous)
    }

    var body: some View {
        Button(action: onRetry) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(colors.warning)

                Text(message)
                    .textStyle(AppType.labelMedium)
                    .foregroundStyle(colors.onSurface)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(colors.accentText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .glassSurface(shape, interactive: true)
        .padding(.horizontal, 12)
        .accessibilityHint("Загрузить задачу ещё раз")
    }
}

#Preview {
    RefreshNotice(
        message: "Изменения сохранены, но обновить карточку не удалось: Redmine колледжа сейчас не отвечает",
        onRetry: {}
    )
    .padding(.vertical, 20)
    .appBackground()
    .environment(\.colors, .dark)
}

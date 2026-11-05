//
//  IssueTextField.swift
//  college-ios-app
//

import SwiftUI

private let counterMargin = 100

struct IssueTextField: View {
    @Environment(\.colors) private var colors

    let title: String
    let prompt: String
    @Binding var text: String
    var limit: Int = RedmineFormat.textLimit
    var lines: ClosedRange<Int> = 3...8

    private var length: Int {
        RedmineFormat.length(text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .textStyle(AppType.labelLarge)
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if length > limit - counterMargin {
                    Text(verbatim: "\(length) / \(limit)")
                        .textStyle(AppType.labelMedium)
                        .monospacedDigit()
                        .foregroundStyle(length > limit ? colors.danger : colors.onSurfaceVariant)
                }
            }
            .padding(.horizontal, 4)

            TextField(prompt, text: $text, axis: .vertical)
                .textStyle(AppType.bodyLarge)
                .foregroundStyle(colors.onSurface)
                .tint(colors.primary)
                .lineLimit(lines)
                .padding(Metrics.cardPadding)
                .glassSurface(RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous))
                .accessibilityLabel(title)
        }
    }
}

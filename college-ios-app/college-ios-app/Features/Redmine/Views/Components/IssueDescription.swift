//
//  IssueDescription.swift
//  college-ios-app
//

import SwiftUI

struct IssueDescription: View {
    @Environment(\.colors) private var colors

    let text: String
    let onEdit: () -> Void

    var body: some View {
        IssueSection(title: "Описание") {
            Button("Изменить", action: onEdit)
                .textStyle(AppType.labelLarge)
                .foregroundStyle(colors.accentText)
                .accessibilityLabel("Изменить описание")
        } content: {
            Text(text.isEmpty ? "Описания нет" : text)
                .textStyle(AppType.bodyLarge)
                .foregroundStyle(text.isEmpty ? colors.onSurfaceVariant : colors.onSurface)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Metrics.cardPadding)
        }
    }
}

//
//  IssueHeader.swift
//  college-ios-app
//

import SwiftUI

struct IssueHeader: View {
    @Environment(\.colors) private var colors

    let tracker: String
    let subject: String
    let status: RedmineStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !tracker.isEmpty {
                Text(tracker)
                    .textStyle(AppType.labelLarge)
                    .foregroundStyle(colors.accentText)
            }

            Text(subject)
                .textStyle(AppType.titleLarge)
                .foregroundStyle(colors.onBackground)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)

            StatusChip(name: status.name, tone: RedmineFormat.tone(of: status))
                .accessibilityLabel("Статус: \(status.name)")
        }
        .padding(.horizontal, 4)
    }
}

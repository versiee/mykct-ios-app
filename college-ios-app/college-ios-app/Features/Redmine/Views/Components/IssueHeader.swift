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
    let allowedStatuses: [RedmineStatus]
    let isLocked: Bool
    let onStatus: (RedmineStatus) -> Void

    private var targets: [RedmineStatus] {
        allowedStatuses.filter { $0.id != status.id }
    }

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

            if targets.isEmpty {
                StatusChip(name: status.name, tone: RedmineFormat.tone(of: status))
                    .accessibilityLabel("Статус: \(status.name)")
            } else {
                Menu {
                    ForEach(targets) { target in
                        Button(target.name) { onStatus(target) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        StatusChip(name: status.name, tone: RedmineFormat.tone(of: status))
                        Text("Сменить")
                            .textStyle(AppType.labelLarge)
                            .foregroundStyle(colors.accentText)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(colors.accentText)
                    }
                    .contentShape(Rectangle())
                }
                .disabled(isLocked)
                .accessibilityLabel("Статус: \(status.name). Сменить")
            }
        }
        .padding(.horizontal, 4)
    }
}

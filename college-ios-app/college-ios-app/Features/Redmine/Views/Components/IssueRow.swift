//
//  IssueRow.swift
//  college-ios-app
//

import SwiftUI

struct IssueRow: View {
    @Environment(\.colors) private var colors

    let issue: RedmineIssue
    let today: Date

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Metrics.listRowRadius, style: .continuous)
    }

    private var isOverdue: Bool {
        RedmineFormat.isOverdue(issue, today: today)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Text(verbatim: "#\(issue.id)")
                    .textStyle(AppType.labelLarge)
                    .monospacedDigit()
                    .foregroundStyle(colors.accentText)

                Text(issue.project.name)
                    .textStyle(AppType.labelMedium)
                    .foregroundStyle(colors.onSurfaceVariant)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                StatusChip(name: issue.status.name, tone: RedmineFormat.tone(of: issue.status))
            }

            Text(issue.subject)
                .textStyle(AppType.titleMedium)
                .foregroundStyle(colors.onSurface)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 14) {
                if let due = issue.dueDate {
                    Label(RedmineFormat.due(due, today: today), systemImage: isOverdue ? "flame" : "calendar")
                        .foregroundStyle(isOverdue ? colors.danger : colors.onSurfaceVariant)
                        .accessibilityLabel(isOverdue
                            ? "Просрочена, срок \(RedmineFormat.due(due, today: today))"
                            : "Срок \(RedmineFormat.due(due, today: today))")
                }

                Label(issue.assignee?.name ?? "Без исполнителя", systemImage: "person")
                    .foregroundStyle(colors.onSurfaceVariant)
                    .lineLimit(1)
            }
            .textStyle(AppType.labelMedium)
        }
        .padding(14)
        .contentShape(shape)
        .glassSurface(shape, interactive: true)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    let issues = RedmineMocks.issues(now: .now).map(\.issue)

    return VStack(spacing: 8) {
        ForEach(issues.prefix(4)) { issue in
            IssueRow(issue: issue, today: ScheduleCalendar.day(of: .now))
        }
    }
    .padding(20)
    .appBackground()
    .environment(\.colors, .dark)
}
#endif

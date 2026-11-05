//
//  IssueProperties.swift
//  college-ios-app
//

import SwiftUI

struct IssueProperties: View {
    @Environment(\.colors) private var colors

    let project: String
    let priority: String
    let author: String
    let assignee: String?
    let dueDate: Date?
    let startDate: Date?
    let doneRatio: Int
    let isOverdue: Bool
    let today: Date
    let onAssign: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            PropertyRow(icon: "folder", title: "Проект", value: project)
            IssueDivider()
            PropertyRow(icon: "flag", title: "Приоритет", value: priority)
            IssueDivider()
            PropertyRow(icon: "person.crop.circle", title: "Автор", value: author)
            IssueDivider()
            Button(action: onAssign) {
                PropertyRow(icon: "person", title: "Исполнитель", value: assignee ?? "Не назначен", isAction: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Сменить исполнителя")
            IssueDivider()
            PropertyRow(
                icon: isOverdue ? "flame" : "calendar",
                title: isOverdue ? "Срок прошёл" : "Срок",
                value: dueDate.map { RedmineFormat.due($0, today: today) } ?? "Не указан",
                tint: isOverdue ? colors.danger : nil
            )
            if let startDate {
                IssueDivider()
                PropertyRow(icon: "calendar.badge.clock", title: "Начало", value: RedmineFormat.due(startDate, today: today))
            }
            IssueDivider()
            DoneRow(ratio: doneRatio)
        }
        .glassSurface(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }
}

struct PropertyRow: View {
    @Environment(\.colors) private var colors

    let icon: String
    let title: String
    let value: String
    var tint: Color?
    var isAction = false

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(tint ?? colors.onSurfaceVariant)
                .frame(width: 22)
                .accessibilityHidden(true)

            Text(title)
                .textStyle(AppType.bodyLarge)
                .foregroundStyle(colors.onSurfaceVariant)

            Spacer(minLength: 12)

            Text(value)
                .textStyle(AppType.bodyLarge)
                .foregroundStyle(tint ?? colors.onSurface)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)

            if isAction {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(colors.onSurfaceVariant)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct DoneRow: View {
    @Environment(\.colors) private var colors

    let ratio: Int

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "percent")
                .font(.system(size: 16))
                .foregroundStyle(colors.onSurfaceVariant)
                .frame(width: 22)
                .accessibilityHidden(true)

            Text("Готовность")
                .textStyle(AppType.bodyLarge)
                .foregroundStyle(colors.onSurfaceVariant)

            ProgressView(value: Double(ratio), total: 100)
                .tint(ratio >= 100 ? colors.success : colors.primary)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)

            Text(verbatim: "\(ratio)%")
                .textStyle(AppType.bodyLarge)
                .monospacedDigit()
                .foregroundStyle(colors.onSurface)
        }
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.vertical, 13)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Готовность \(ratio)%")
    }
}

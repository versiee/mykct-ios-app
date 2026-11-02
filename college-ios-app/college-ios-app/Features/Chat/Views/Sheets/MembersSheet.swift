//
//  MembersSheet.swift
//  college-ios-app
//

import SwiftUI

struct MembersSheet: View {
    @Environment(\.colors) private var colors

    let title: String
    let members: [ChatMember]?
    let error: String?
    let onRetry: () -> Void

    var body: some View {
        NavigationStack {
            FillScroll(fills: members?.isEmpty != false) {
                Group {
                    if let members, !members.isEmpty {
                        list(members)
                    } else if let error {
                        ScreenFailure(message: error, onRetry: onRetry)
                    } else if members != nil {
                        ScreenPlaceholder {
                            Text("Участников пока нет")
                                .textStyle(AppType.bodyLarge)
                                .foregroundStyle(colors.onSurfaceVariant)
                        }
                    } else {
                        ScreenPlaceholder { Swirl().frame(width: 44, height: 44) }
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.vertical, 8)
            }
            .appBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func list(_ members: [ChatMember]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ScheduleFormat.studentsCount(members.count))
                .textStyle(AppType.labelLarge)
                .foregroundStyle(colors.onSurfaceVariant)
                .padding(.leading, 4)

            VStack(spacing: 0) {
                ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                    if index > 0 {
                        Rectangle()
                            .fill(colors.onSurface.opacity(Metrics.hairlineOpacity))
                            .frame(height: 1)
                            .padding(.leading, 64)
                    }
                    row(member)
                }
            }
            .glassSurface(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        }
    }

    private func row(_ member: ChatMember) -> some View {
        HStack(spacing: 12) {
            Text(initials(member.name))
                .textStyle(AppType.labelLarge)
                .foregroundStyle(colors.primary)
                .frame(width: Metrics.listIconSide, height: Metrics.listIconSide)
                .background(colors.primary.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(member.name)
                    .textStyle(AppType.bodyLarge)
                    .foregroundStyle(colors.onSurface)
                Text(member.id)
                    .textStyle(AppType.labelMedium)
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if member.role != UserRole.student.rawValue, !member.role.isEmpty {
                Text(member.role == UserRole.teacher.rawValue ? "Преподаватель" : "Администратор")
                    .textStyle(AppType.labelMedium)
                    .foregroundStyle(colors.accentText)
            }
        }
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.vertical, 12)
    }

    private func initials(_ name: String) -> String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}

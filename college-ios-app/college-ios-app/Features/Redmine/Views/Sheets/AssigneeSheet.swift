//
//  AssigneeSheet.swift
//  college-ios-app
//

import SwiftUI

struct AssigneeSheet: View {
    @Environment(\.colors) private var colors
    @Environment(\.dismiss) private var dismiss

    let members: [RedmineRef]?
    let error: String?
    let currentID: Int?
    let remindsAboutComment: Bool
    let isSaving: Bool
    let saveError: String?
    let onRetry: () -> Void
    let onSave: (_ assigneeID: Int, _ notes: String) -> Void

    @State private var selectedID: Int
    @State private var notes = ""

    init(
        members: [RedmineRef]?,
        error: String?,
        currentID: Int?,
        remindsAboutComment: Bool,
        isSaving: Bool,
        saveError: String?,
        onRetry: @escaping () -> Void,
        onSave: @escaping (_ assigneeID: Int, _ notes: String) -> Void
    ) {
        self.members = members
        self.error = error
        self.currentID = currentID
        self.remindsAboutComment = remindsAboutComment
        self.isSaving = isSaving
        self.saveError = saveError
        self.onRetry = onRetry
        self.onSave = onSave
        _selectedID = State(initialValue: currentID ?? IssueChange.unassigned)
    }

    private var canSave: Bool {
        !isSaving
            && selectedID != currentID ?? IssueChange.unassigned
            && RedmineFormat.length(notes) <= RedmineFormat.textLimit
    }

    var body: some View {
        NavigationStack {
            FillScroll(fills: members == nil) {
                Group {
                    if let members {
                        form(members)
                    } else if let error {
                        ScreenFailure(message: error, onRetry: onRetry)
                    } else {
                        ScreenPlaceholder { Swirl().frame(width: 44, height: 44) }
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .appBackground()
            .navigationTitle("Исполнитель")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Сохраняем…" : "Сохранить") { onSave(selectedID, notes) }
                        .disabled(!canSave)
                }
            }
            .interactiveDismissDisabled(isSaving)
        }
    }

    private func form(_ members: [RedmineRef]) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(spacing: 0) {
                MemberRow(name: "Не назначен", isSelected: selectedID == IssueChange.unassigned) {
                    selectedID = IssueChange.unassigned
                }

                ForEach(members) { member in
                    IssueDivider(inset: Metrics.cardPadding)
                    MemberRow(name: member.name, isSelected: selectedID == member.id) {
                        selectedID = member.id
                    }
                }
            }
            .glassSurface(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            .disabled(isSaving)

            VStack(alignment: .leading, spacing: 8) {
                IssueTextField(title: "Комментарий", prompt: "Необязательно", text: $notes)

                if remindsAboutComment {
                    Text("Без комментария через 15 минут придёт напоминание его оставить.")
                        .textStyle(AppType.labelMedium)
                        .foregroundStyle(colors.onSurfaceVariant)
                        .padding(.horizontal, 4)
                }
            }

            if let saveError {
                Text(saveError)
                    .textStyle(AppType.bodyMedium)
                    .foregroundStyle(colors.danger)
                    .padding(.horizontal, 4)
            }
        }
    }
}

private struct MemberRow: View {
    @Environment(\.colors) private var colors

    let name: String
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                Text(name)
                    .textStyle(AppType.bodyLarge)
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(colors.accentText)
                    .opacity(isSelected ? 1 : 0)
            }
            .padding(.horizontal, Metrics.cardPadding)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

#if DEBUG
#Preview {
    AssigneeSheet(
        members: RedmineMocks.projects[0].members,
        error: nil,
        currentID: RedmineMocks.me.id,
        remindsAboutComment: true,
        isSaving: false,
        saveError: nil,
        onRetry: {},
        onSave: { _, _ in }
    )
    .environment(\.colors, .dark)
}
#endif

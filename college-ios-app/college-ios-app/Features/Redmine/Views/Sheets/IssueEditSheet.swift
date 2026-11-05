//
//  IssueEditSheet.swift
//  college-ios-app
//

import SwiftUI

struct IssueEditSheet: View {
    @Environment(\.colors) private var colors
    @Environment(\.dismiss) private var dismiss

    let mode: IssueSheet
    let currentStatus: RedmineStatus?
    let description: String
    let remindsAboutComment: Bool
    let isSaving: Bool
    let error: String?
    let onSave: (_ description: String, _ notes: String) -> Void

    @State private var text: String
    @State private var notes = ""

    init(
        mode: IssueSheet,
        currentStatus: RedmineStatus?,
        description: String,
        remindsAboutComment: Bool,
        isSaving: Bool,
        error: String?,
        onSave: @escaping (_ description: String, _ notes: String) -> Void
    ) {
        self.mode = mode
        self.currentStatus = currentStatus
        self.description = description
        self.remindsAboutComment = remindsAboutComment
        self.isSaving = isSaving
        self.error = error
        self.onSave = onSave
        _text = State(initialValue: description)
    }

    private var canSave: Bool {
        guard !isSaving, RedmineFormat.length(notes) <= RedmineFormat.textLimit else { return false }
        guard mode == .description else { return true }
        let isChanged = text != description
        return RedmineFormat.length(text) <= RedmineFormat.textLimit && (isChanged || RedmineFormat.length(notes) > 0)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if case .status(let target) = mode {
                        StatusTransition(from: currentStatus, to: target)
                    } else {
                        IssueTextField(title: "Описание", prompt: "Описания нет", text: $text, lines: 6...16)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        IssueTextField(title: "Комментарий", prompt: "Необязательно", text: $notes)

                        if remindsAboutComment {
                            Text("Без комментария через 15 минут придёт напоминание его оставить.")
                                .textStyle(AppType.labelMedium)
                                .foregroundStyle(colors.onSurfaceVariant)
                                .padding(.horizontal, 4)
                        }
                    }

                    if let error {
                        Text(error)
                            .textStyle(AppType.bodyMedium)
                            .foregroundStyle(colors.danger)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .appBackground()
            .navigationTitle(mode == .description ? "Описание" : "Смена статуса")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Сохраняем…" : "Сохранить") { onSave(text, notes) }
                        .disabled(!canSave)
                }
            }
            .interactiveDismissDisabled(isSaving)
        }
    }
}

private struct StatusTransition: View {
    @Environment(\.colors) private var colors

    let from: RedmineStatus?
    let to: RedmineStatus

    var body: some View {
        HStack(spacing: 10) {
            if let from {
                StatusChip(name: from.name, tone: RedmineFormat.tone(of: from))
                Image(systemName: "arrow.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(colors.onSurfaceVariant)
            }
            StatusChip(name: to.name, tone: RedmineFormat.tone(of: to))
        }
        .padding(Metrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Статус: \(from?.name ?? "") → \(to.name)")
    }
}

#if DEBUG
#Preview {
    IssueEditSheet(
        mode: .status(RedmineMocks.statuses[2]),
        currentStatus: RedmineMocks.statuses[1],
        description: "",
        remindsAboutComment: true,
        isSaving: false,
        error: nil,
        onSave: { _, _ in }
    )
    .environment(\.colors, .dark)
}
#endif

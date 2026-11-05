//
//  NewIssueSheet.swift
//  college-ios-app
//

import SwiftUI

struct NewIssueSheet: View {
    @Environment(\.colors) private var colors
    @Environment(\.dismiss) private var dismiss

    @Bindable var viewModel: NewIssueViewModel

    private var state: NewIssueState { viewModel.state }

    var body: some View {
        NavigationStack {
            FillScroll(fills: state.projects?.isEmpty != false) {
                Group {
                    if let projects = state.projects, !projects.isEmpty {
                        NewIssueForm(viewModel: viewModel, projects: projects)
                    } else if let error = state.projectsError {
                        ScreenFailure(message: error, onRetry: { viewModel.loadProjects() })
                    } else if state.projects != nil {
                        ScreenPlaceholder {
                            Text("Вы не участник ни одного проекта Redmine, создать задачу негде")
                                .textStyle(AppType.bodyLarge)
                                .foregroundStyle(colors.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                        }
                    } else {
                        ScreenPlaceholder { Swirl().frame(width: 44, height: 44) }
                    }
                }
                .padding(.horizontal, Metrics.screenPadding)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .appBackground()
            .navigationTitle("Новая задача")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                        .disabled(state.isSubmitting)
                }
            }
            .interactiveDismissDisabled(state.isSubmitting)
            .onAppear(perform: viewModel.appear)
        }
    }
}

private struct NewIssueForm: View {
    @Environment(\.colors) private var colors

    @Bindable var viewModel: NewIssueViewModel
    let projects: [RedmineRef]

    private var state: NewIssueState { viewModel.state }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(spacing: 0) {
                    ChoiceRow(icon: "folder", title: "Проект") {
                        Picker("Проект", selection: $viewModel.projectID) {
                            Text("Выберите").tag(Int?.none)
                            ForEach(projects) { project in
                                Text(project.name).tag(Optional(project.id))
                            }
                        }
                    }

                    if viewModel.projectID != nil {
                        IssueDivider()
                        ProjectChoices(viewModel: viewModel)
                    }

                    IssueDivider()
                    ChoiceRow(icon: "calendar", title: "Срок") {
                        Toggle("Срок", isOn: $viewModel.hasDueDate.animation())
                            .labelsHidden()
                            .tint(colors.primary)
                    }

                    if viewModel.hasDueDate {
                        DatePicker(
                            "Срок",
                            selection: $viewModel.dueDate,
                            in: viewModel.firstDueDate...,
                            displayedComponents: .date
                        )
                        .datePickerStyle(.graphical)
                        .tint(colors.primary)
                        .environment(\.locale, ScheduleCalendar.locale)
                        .environment(\.calendar, ScheduleCalendar.calendar)
                        .padding(.horizontal, 8)
                    }
                }
                .glassSurface(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))

                if let error = state.projectError {
                    Button {
                        viewModel.loadProject()
                    } label: {
                        Label(error, systemImage: "arrow.clockwise")
                            .textStyle(AppType.bodyMedium)
                            .foregroundStyle(colors.danger)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 4)
                }
            }

            IssueTextField(
                title: "Тема",
                prompt: "Что нужно сделать",
                text: $viewModel.subject,
                limit: RedmineFormat.subjectLimit,
                lines: 1...3
            )

            IssueTextField(title: "Описание", prompt: "Необязательно", text: $viewModel.description, lines: 4...10)

            if let error = state.error {
                Text(error)
                    .textStyle(AppType.bodyMedium)
                    .foregroundStyle(colors.danger)
                    .padding(.horizontal, 4)
            }

            Button {
                viewModel.submit()
            } label: {
                Text(state.isSubmitting ? "Создаём…" : "Создать задачу")
                    .textStyle(AppType.titleMedium)
            }
            .accentAction(isEnabled: viewModel.canSubmit)
            .disabled(!viewModel.canSubmit)
        }
    }
}

private struct ProjectChoices: View {
    @Bindable var viewModel: NewIssueViewModel

    var body: some View {
        if let project = viewModel.state.project {
            ChoiceRow(icon: "tag", title: "Трекер") {
                Picker("Трекер", selection: $viewModel.trackerID) {
                    ForEach(project.trackers) { tracker in
                        Text(tracker.name).tag(Optional(tracker.id))
                    }
                }
            }
            IssueDivider()
            ChoiceRow(icon: "person", title: "Исполнитель") {
                Picker("Исполнитель", selection: $viewModel.assigneeID) {
                    Text("Не назначен").tag(Int?.none)
                    ForEach(project.members) { member in
                        Text(member.name).tag(Optional(member.id))
                    }
                }
            }
        } else if viewModel.state.projectError == nil {
            ChoiceRow(icon: "person", title: "Трекер и исполнитель") {
                ProgressView()
            }
        }
    }
}

private struct ChoiceRow<Content: View>: View {
    @Environment(\.colors) private var colors

    let icon: String
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(colors.onSurfaceVariant)
                .frame(width: 22)
                .accessibilityHidden(true)

            Text(title)
                .textStyle(AppType.bodyLarge)
                .foregroundStyle(colors.onSurfaceVariant)
                .fixedSize()

            Spacer(minLength: 8)

            content()
                .pickerStyle(.menu)
                .tint(colors.accentText)
                .lineLimit(1)
        }
        .padding(.horizontal, Metrics.cardPadding)
        .frame(minHeight: 52)
    }
}

#if DEBUG
#Preview {
    NewIssueSheet(viewModel: NewIssueViewModel(repository: MockRedmineRepository { PreviewMocks.sampleUser }))
        .environment(\.colors, .dark)
}
#endif

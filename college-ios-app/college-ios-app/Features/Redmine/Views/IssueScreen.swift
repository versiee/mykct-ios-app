//
//  IssueScreen.swift
//  college-ios-app
//

import SwiftUI

struct IssueScreen: View {
    @Bindable var viewModel: IssueViewModel

    private var state: IssueState { viewModel.state }

    var body: some View {
        Fade(value: phase) { phase in
            body(for: phase)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .appBackground()
        .navigationTitle("#\(String(viewModel.issueID))")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear(perform: viewModel.appear)
        .onDisappear(perform: viewModel.disappear)
        .sheet(item: $viewModel.sheet, onDismiss: viewModel.sheetDismissed) { sheet in
            content(for: sheet)
        }
        .alert("Не получилось", isPresented: isNoticePresented) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(state.notice ?? "")
        }
    }

    @ViewBuilder
    private func body(for phase: Phase) -> some View {
        switch phase {
        case .loading:
            Swirl()
                .frame(width: 44, height: 44)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .error:
            ScreenFailure(
                message: state.error ?? "Не удалось загрузить задачу",
                onRetry: state.canRetry ? { viewModel.load() } : nil
            )
            .padding(.horizontal, Metrics.screenPadding)
            .frame(maxHeight: .infinity)

        case .empty, .content:
            if let details = state.details {
                IssueDetails(
                    details: details,
                    isLocked: state.isSaving,
                    onStatus: { viewModel.edit(.status($0)) },
                    onDescription: { viewModel.edit(.description) },
                    onAssign: { viewModel.edit(.assignee) }
                )
                .refreshable { await viewModel.refresh() }
                .bottomBar {
                    VStack(spacing: 0) {
                        if let error = state.error {
                            RefreshNotice(message: error, onRetry: { viewModel.load() })
                        }
                        CommentComposer(
                            text: $viewModel.comment,
                            isSending: state.isSending,
                            canSend: viewModel.canSendComment,
                            onSend: { viewModel.sendComment() }
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func content(for sheet: IssueSheet) -> some View {
        switch sheet {
        case .status, .description:
            IssueEditSheet(
                mode: sheet,
                currentStatus: state.details?.issue.status,
                description: viewModel.descriptionBase,
                remindsAboutComment: viewModel.remindsAboutComment,
                isSaving: state.isSaving,
                error: state.saveError,
                onSave: { viewModel.save(description: $0, notes: $1) }
            )
            .presentationDragIndicator(.visible)

        case .assignee:
            AssigneeSheet(
                members: state.members,
                error: state.membersError,
                currentID: viewModel.assigneeBase,
                remindsAboutComment: viewModel.remindsAboutComment,
                isSaving: state.isSaving,
                saveError: state.saveError,
                onRetry: { viewModel.loadMembers() },
                onSave: { viewModel.assign($0, notes: $1) }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private var phase: Phase {
        phaseOf(isLoading: state.details == nil && state.error == nil, error: state.details == nil ? state.error : nil)
    }

    private var isNoticePresented: Binding<Bool> {
        Binding(
            get: { state.notice != nil },
            set: { presented in if !presented { viewModel.dismissNotice() } }
        )
    }
}

private struct IssueDetails: View {
    @Environment(\.openURL) private var openURL

    let details: RedmineIssueDetails
    let isLocked: Bool
    let onStatus: (RedmineStatus) -> Void
    let onDescription: () -> Void
    let onAssign: () -> Void

    var body: some View {
        let issue = details.issue
        let now = Date.now
        let today = ScheduleCalendar.day(of: now)

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                IssueHeader(
                    tracker: issue.tracker.name,
                    subject: issue.subject,
                    status: issue.status,
                    allowedStatuses: details.allowedStatuses,
                    isLocked: isLocked,
                    onStatus: onStatus
                )

                IssueProperties(
                    project: issue.project.name,
                    priority: issue.priority.name,
                    author: issue.author.name,
                    assignee: issue.assignee?.name,
                    dueDate: issue.dueDate,
                    startDate: issue.startDate,
                    doneRatio: issue.doneRatio,
                    isOverdue: RedmineFormat.isOverdue(issue, today: today),
                    today: today,
                    onAssign: onAssign
                )

                IssueDescription(text: details.description, onEdit: onDescription)

                if !details.attachments.isEmpty {
                    IssueFiles(attachments: details.attachments)
                }

                if let url = details.webURL {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Открыть в Redmine", systemImage: "safari")
                            .textStyle(AppType.titleMedium)
                    }
                    .glassAction()
                }

                IssueComments(comments: details.comments, now: now)
            }
            .padding(.horizontal, Metrics.screenPadding)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        IssueScreen(
            viewModel: IssueViewModel(
                issueID: 9933,
                repository: MockRedmineRepository { PreviewMocks.sampleUser }
            )
        )
    }
    .environment(\.colors, .dark)
}
#endif

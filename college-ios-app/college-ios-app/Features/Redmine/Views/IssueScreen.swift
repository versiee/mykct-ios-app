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
        .onAppear(perform: viewModel.appear)
        .onDisappear(perform: viewModel.disappear)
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
                IssueDetails(details: details)
                    .refreshable { await viewModel.refresh() }
            }
        }
    }

    private var phase: Phase {
        phaseOf(isLoading: state.details == nil && state.error == nil, error: state.details == nil ? state.error : nil)
    }
}

private struct IssueDetails: View {
    @Environment(\.openURL) private var openURL

    let details: RedmineIssueDetails

    var body: some View {
        let issue = details.issue
        let now = Date.now
        let today = ScheduleCalendar.day(of: now)

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                IssueHeader(tracker: issue.tracker.name, subject: issue.subject, status: issue.status)

                IssueProperties(
                    project: issue.project.name,
                    priority: issue.priority.name,
                    author: issue.author.name,
                    assignee: issue.assignee?.name,
                    dueDate: issue.dueDate,
                    startDate: issue.startDate,
                    doneRatio: issue.doneRatio,
                    isOverdue: RedmineFormat.isOverdue(issue, today: today),
                    today: today
                )

                IssueDescription(text: details.description)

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

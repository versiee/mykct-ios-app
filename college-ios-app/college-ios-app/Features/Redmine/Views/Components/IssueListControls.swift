//
//  IssueListControls.swift
//  college-ios-app
//

import SwiftUI

struct IssueListControls: View {
    @Environment(\.colors) private var colors

    @Binding var scope: IssueScope
    @Binding var filter: IssueStatusFilter
    let total: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SegmentedSwitch(items: IssueScope.allCases, title: \.title, selection: $scope)

            HStack(spacing: 8) {
                Text(summary)
                    .textStyle(AppType.labelLarge)
                    .foregroundStyle(colors.onSurfaceVariant)
                    .contentTransition(.numericText())
                    .frame(maxWidth: .infinity, alignment: .leading)

                Menu {
                    Picker("Показывать", selection: $filter) {
                        ForEach(IssueStatusFilter.allCases) { filter in
                            Text(filter.title).tag(filter)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(filter.title)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .textStyle(AppType.labelLarge)
                    .foregroundStyle(colors.accentText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .contentShape(Capsule())
                }
                .glassSurface(Capsule(), interactive: true)
                .accessibilityLabel("Показывать: \(filter.title)")
            }
            .padding(.leading, 4)
        }
    }

    private var summary: String {
        guard let total else { return " " }
        return RedmineFormat.issuesCount(total)
    }
}

#Preview {
    @Previewable @State var scope = IssueScope.assigned
    @Previewable @State var filter = IssueStatusFilter.open

    return IssueListControls(scope: $scope, filter: $filter, total: 27)
        .padding(20)
        .appBackground()
        .environment(\.colors, .dark)
}

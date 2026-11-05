//
//  IssueSection.swift
//  college-ios-app
//

import SwiftUI

struct IssueSection<Accessory: View, Content: View>: View {
    @Environment(\.colors) private var colors

    let title: String
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .textStyle(AppType.labelLarge)
                    .foregroundStyle(colors.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)

                accessory()
            }
            .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassSurface(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        }
    }
}

extension IssueSection where Accessory == EmptyView {
    init(title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, accessory: { EmptyView() }, content: content)
    }
}

struct IssueDivider: View {
    @Environment(\.colors) private var colors

    var inset: CGFloat = 50

    var body: some View {
        Rectangle()
            .fill(colors.onSurface.opacity(Metrics.hairlineOpacity))
            .frame(height: 1)
            .padding(.leading, inset)
    }
}

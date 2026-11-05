//
//  StatusChip.swift
//  college-ios-app
//

import SwiftUI

struct StatusChip: View {
    @Environment(\.colors) private var colors

    let name: String
    let tone: RedmineTone

    var body: some View {
        Text(name)
            .textStyle(AppType.labelMedium)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(tint.opacity(tone == .closed ? 0.1 : 0.16), in: Capsule())
    }

    private var tint: Color {
        switch tone {
        case .idle, .closed: colors.onSurfaceVariant
        case .working: colors.accentText
        case .review: colors.warning
        case .done: colors.success
        }
    }
}

#Preview {
    HStack {
        StatusChip(name: "ToDo", tone: .idle)
        StatusChip(name: "In Progress", tone: .working)
        StatusChip(name: "Review", tone: .review)
        StatusChip(name: "Done", tone: .done)
        StatusChip(name: "Archive", tone: .closed)
    }
    .padding(20)
    .appBackground()
    .environment(\.colors, .dark)
}

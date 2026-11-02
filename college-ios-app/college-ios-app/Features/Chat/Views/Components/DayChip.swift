//
//  DayChip.swift
//  college-ios-app
//

import SwiftUI

struct DayChip: View {
    @Environment(\.colors) private var colors

    let title: String

    var body: some View {
        Text(title)
            .textStyle(AppType.labelLarge)
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .glassSurface(Capsule())
            .frame(maxWidth: .infinity)
    }
}

//
//  BottomBar.swift
//  college-ios-app
//

import SwiftUI

private struct BottomBar<Bar: View>: ViewModifier {
    let bar: Bar

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
                .scrollEdgeEffectStyle(.soft, for: .bottom)
                .safeAreaBar(edge: .bottom) { bar }
        } else {
            content.safeAreaInset(edge: .bottom) { bar }
        }
    }
}

extension View {
    func bottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(BottomBar(bar: bar()))
    }
}

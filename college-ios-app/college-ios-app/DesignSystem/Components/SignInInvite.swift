//
//  SignInInvite.swift
//  college-ios-app
//

import SwiftUI

struct SignInInvite: View {
    @Environment(\.colors) private var colors

    let title: String
    let message: String
    let onLogin: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .textStyle(AppType.heroValue)
                .foregroundStyle(colors.onBackground)

            Text(message)
                .textStyle(AppType.bodyLarge)
                .foregroundStyle(colors.onSurfaceVariant)
                .padding(.top, 8)

            Button(action: onLogin) {
                Text("Войти")
                    .textStyle(AppType.titleMedium)
            }
            .accentAction()
            .padding(.top, 28)
        }
        .padding(.top, 40)
    }
}

#Preview {
    SignInInvite(
        title: "Посещаемость и баллы",
        message: "Колледж отдаёт их только вошедшим. Нужен корпоративный логин и пароль.",
        onLogin: {}
    )
    .padding(.horizontal, 20)
    .appBackground()
    .environment(\.colors, .dark)
}

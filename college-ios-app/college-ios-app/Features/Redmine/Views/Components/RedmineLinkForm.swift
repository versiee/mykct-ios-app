//
//  RedmineLinkForm.swift
//  college-ios-app
//

import SwiftUI

private nonisolated enum LinkField: Hashable {
    case password
}

struct RedmineLinkForm: View {
    @Environment(\.colors) private var colors

    @Binding var password: String
    let isLinking: Bool
    let error: String?
    let onLink: () -> Void

    @FocusState private var focus: LinkField?

    private var canLink: Bool {
        !password.isEmpty && !isLinking
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Подключите Redmine")
                .textStyle(AppType.heroValue)
                .foregroundStyle(colors.onBackground)

            Text("""
                Задачи берутся из Redmine колледжа. Обычно он подключается сам при входе в приложение. \
                Если этого не случилось, введите пароль от Redmine - для учётной записи колледжа это \
                тот же пароль, что и при входе.
                """)
                .textStyle(AppType.bodyLarge)
                .foregroundStyle(colors.onSurfaceVariant)
                .padding(.top, 8)

            GlassField(
                title: "Пароль от Redmine",
                text: $password,
                isSecure: true,
                contentType: .password,
                submitLabel: .go,
                field: LinkField.password,
                focus: $focus,
                onSubmit: submit
            )
            .disabled(isLinking)
            .padding(.top, 24)

            if let error {
                Text(error)
                    .textStyle(AppType.bodyMedium)
                    .foregroundStyle(colors.danger)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
            }

            Button(action: submit) {
                Text(isLinking ? "Подключаем…" : "Подключить")
                    .textStyle(AppType.titleMedium)
            }
            .accentAction(isEnabled: canLink)
            .disabled(!canLink)
            .padding(.top, 20)

            Text("Пароль не сохраняется: сервер получает ключ Redmine и хранит его зашифрованным.")
                .textStyle(AppType.bodyMedium)
                .foregroundStyle(colors.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
        }
        .padding(.top, 40)
    }

    private func submit() {
        guard canLink else { return }
        focus = nil
        onLink()
    }
}

#Preview {
    @Previewable @State var password = "secret"

    return RedmineLinkForm(
        password: $password,
        isLinking: false,
        error: "Неверный пароль или учётной записи нет в Redmine",
        onLink: {}
    )
    .padding(.horizontal, Metrics.screenPadding)
    .appBackground()
    .environment(\.colors, .dark)
}

import SwiftUI
import GoogleSignInSwift

struct AuthView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    enum Mode: CaseIterable {
        case login, register, verify, reset
        var title: String {
            switch self {
            case .login: return L10n.text("Вход")
            case .register: return L10n.text("Регистрация")
            case .verify: return L10n.text("Подтверждение")
            case .reset: return L10n.text("Сброс пароля")
            }
        }
    }
    @EnvironmentObject private var state: AppState
    @State private var mode: Mode = .login
    @State private var email = ""
    @State private var username = ""
    @State private var password = ""
    @State private var code = ""
    @State private var showPassword = false
    @State private var message: String?
    private var cleanEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    private var heading: String {
        switch mode {
        case .login: return L10n.text("С возвращением!")
        case .register: return L10n.text("Твоя история побед")
        case .verify: return L10n.text("Проверь почту")
        case .reset: return L10n.text("Вернём тебя в игру")
        }
    }
    private var subtitle: String {
        switch mode {
        case .login: return L10n.text("Твой английский. Твои друзья. Твои победы.")
        case .register: return L10n.text("Создай аккаунт и начни расти с каждой дуэлью.")
        case .verify: return L10n.text("Остался один шаг — введи код из письма.")
        case .reset: return L10n.text("Получи код на почту и придумай новый пароль.")
        }
    }
    var body: some View {
        let _ = interfaceLanguage
        NavigationStack {
            ScrollView {
                VStack(spacing: 26) {
                    VStack(spacing: 16) {
                        Image("brand_icon").resizable().scaledToFit().frame(width: 112, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 30))
                            .shadow(color: RushTheme.gold.opacity(0.3), radius: 28, y: 10).accessibilityHidden(true)
                        Text("DUELRUSH").font(.caption.bold()).tracking(4).foregroundStyle(RushTheme.accent)
                        Text(heading).font(.system(.largeTitle, design: .rounded, weight: .heavy))
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineSpacing(4)
                    }.multilineTextAlignment(.center).padding(.top, 20)
                    RushCard {
                        VStack(spacing: 20) {
                            if mode == .login || mode == .register {
                                HStack {
                                    modeButton(L10n.text("Войти"), value: .login)
                                    modeButton(L10n.text("Создать аккаунт"), value: .register)
                                }.padding(5).background(RushTheme.background, in: Capsule())
                            }
                            RushField(L10n.text("Электронная почта"), symbol: "envelope.fill") {
                                TextField("you@example.com", text: $email).keyboardType(.emailAddress)
                                    .textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                            }
                            if mode == .register {
                                RushField(L10n.text("Имя в игре"), symbol: "person.fill") {
                                    TextField(L10n.text("Никнейм от 5 символов"), text: $username)
                                        .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                                }
                            }
                            if mode == .verify || mode == .reset {
                                RushField(L10n.text("Код из письма"), symbol: "lock.shield.fill") {
                                    TextField(L10n.text("6 цифр"), text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                                        .onChange(of: code) { _, value in code = String(value.filter(\.isNumber).prefix(6)) }
                                }
                            }
                            if mode != .verify {
                                RushField(mode == .reset ? L10n.text("Новый пароль") : L10n.text("Пароль"), symbol: "lock.fill") {
                                    Group {
                                        if showPassword { TextField(L10n.text("Введите пароль"), text: $password) }
                                        else { SecureField(L10n.text("Введите пароль"), text: $password) }
                                    }.textContentType(mode == .login ? .password : .newPassword)
                                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                                    Button { showPassword.toggle() } label: {
                                        Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill").foregroundStyle(.secondary)
                                    }.accessibilityLabel(showPassword ? L10n.text("Скрыть пароль") : L10n.text("Показать пароль"))
                                }
                                if mode != .login {
                                    Text(L10n.text("Не менее 8 символов, латинская буква и цифра")).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            if let message {
                                Label(message, systemImage: "info.circle.fill").font(.footnote).foregroundStyle(RushTheme.teal)
                            }
                            if mode == .reset {
                                Button(L10n.text("Получить код восстановления"), action: requestReset)
                                    .buttonStyle(SoftButtonStyle()).disabled(state.busy || !cleanEmail.contains("@"))
                            }
                            Button(action: submit) {
                                HStack {
                                    if state.busy { ProgressView().tint(.white) }
                                    Text(mode == .login ? L10n.text("Войти в DuelRush") : mode == .register ? L10n.text("Создать аккаунт") : mode == .reset ? L10n.text("Сохранить пароль") : L10n.text("Подтвердить почту"))
                                    Image(systemName: "arrow.right")
                                }
                            }.buttonStyle(RushButtonStyle()).disabled(state.busy || !valid)
                            if mode == .login {
                                Button(L10n.text("Забыли пароль?")) { mode = .reset; password = ""; message = nil; code = "" }.font(.subheadline.bold())
                                Button(L10n.text("Подтвердить почту")) { mode = .verify; message = nil; code = "" }.font(.caption)
                            }
                            if mode == .verify {
                                Button(L10n.text("Отправить письмо повторно"), action: resend).buttonStyle(SoftButtonStyle()).disabled(state.busy)
                            }
                            if mode == .login || mode == .register {
                                HStack { Rectangle().frame(height: 1); Text(L10n.text("или")).font(.caption); Rectangle().frame(height: 1) }.foregroundStyle(.secondary.opacity(0.4))
                                AppleLoginButton()
                                ViewThatFits(in: .horizontal) {
                                    googleButton(style: .wide)
                                    googleButton(style: .standard)
                                }.frame(maxWidth: .infinity)

                            }
                        }
                    }
                    if mode == .verify || mode == .reset {
                        Button(L10n.text("Вернуться ко входу")) { mode = .login; password = ""; code = ""; message = nil }.disabled(state.busy)
                    }
                    Link(L10n.text("Политика конфиденциальности"), destination: AppConfig.privacyURL).font(.caption).foregroundStyle(.secondary)
                }.padding(24).frame(maxWidth: 520).frame(maxWidth: .infinity)
            }.scrollDismissesKeyboard(.interactively).background(RushTheme.background).toolbar(.hidden, for: .navigationBar)
        }
    }
    private func googleButton(style: GoogleSignInButtonStyle) -> some View {
        GoogleSignInButton(viewModel: GoogleSignInButtonViewModel(scheme: .light, style: style, state: state.busy ? .disabled : .normal)) {
            state.perform {
                guard let token = try await GoogleLogin.idToken() else { return }
                let tokens: Tokens = try await state.api.call("auth/google", method: "POST", body: ["idToken": token], authenticated: false)
                try await state.authenticate(tokens)
            }
        }.disabled(state.busy).accessibilityLabel(L10n.text("Продолжить с Google"))
    }
    private func modeButton(_ title: String, value: Mode) -> some View {
        Button { mode = value; message = nil; code = "" } label: {
            Text(title).font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 12)
                .foregroundStyle(mode == value ? Color.primary : Color.secondary)
                .background(mode == value ? RushTheme.card : .clear, in: Capsule())
        }.buttonStyle(.plain).disabled(state.busy)
    }

    private var valid: Bool {
        guard cleanEmail.contains("@") else { return false }
        switch mode {
        case .login: return !password.isEmpty
        case .register: return (5...50).contains(username.count) && validNewPassword
        case .verify: return code.count == 6 && code.allSatisfy(\.isNumber)
        case .reset: return code.count == 6 && code.allSatisfy(\.isNumber) && validNewPassword
        }
    }
    private var validNewPassword: Bool {
        (8...255).contains(password.count) && password.range(of: "[A-Za-z]", options: .regularExpression) != nil
            && password.range(of: "[0-9]", options: .regularExpression) != nil
    }
    private func submit() {
        state.perform {
            switch mode {
            case .login:
                let tokens: Tokens = try await state.api.call("auth/sign-in", method: "POST",
                    body: ["username": cleanEmail, "password": password], authenticated: false)
                password = ""
                try await state.authenticate(tokens)
            case .register:
                let result: Registration = try await state.api.call("auth/sign-up", method: "POST",
                    body: ["email": cleanEmail, "password": password, "username": username], authenticated: false)
                email = result.email; password = ""; mode = .verify
                message = result.emailSent ? L10n.text("Введите шестизначный код из письма.") : L10n.text("Аккаунт создан. Запросите письмо повторно.")
            case .verify:
                let tokens: Tokens = try await state.api.call("auth/verify-email", method: "POST",
                    body: ["email": cleanEmail, "code": code], authenticated: false)
                code = ""
                try await state.authenticate(tokens)
            case .reset:
                let result: MessageResponse = try await state.api.call("auth/password-reset/confirm", method: "POST",
                    body: ["email": cleanEmail, "code": code, "newPassword": password], authenticated: false)
                mode = .login; password = ""; code = ""; message = result.message
            }
        }
    }
    private func requestReset() {
        state.perform {
            let result: MessageResponse = try await state.api.call("auth/password-reset/request", method: "POST", body: ["email": cleanEmail], authenticated: false)
            message = result.message
        }
    }
    private func resend() {
        state.perform {
            let result: Registration = try await state.api.call("auth/resend-verification", method: "POST", body: ["email": cleanEmail], authenticated: false)
            message = result.emailSent ? L10n.text("Письмо отправлено.") : L10n.text("Письмо пока не отправлено. Попробуйте позже.")
        }
    }
}

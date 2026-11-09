import SwiftUI
import PhotosUI

struct ProfileView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 14) {
                    NavigationLink { AvatarPickerView() } label: {
                        ZStack(alignment: .bottomTrailing) {
                            AvatarImage(path: state.profile?.avatarUrl, size: 112).padding(7)
                                .overlay(Circle().strokeBorder(RushTheme.gold.opacity(0.65), lineWidth: 2))
                            JewelIcon(symbol: "pencil", color: RushTheme.teal, size: 32)
                        }
                    }.buttonStyle(.plain).accessibilityLabel(L10n.text("Изменить аватар"))
                    Text(L10n.text("Нажми на аватар, чтобы изменить")).font(.caption).foregroundStyle(.secondary)
                    Text(state.profile?.username ?? "DuelRush").font(.system(.largeTitle, design: .rounded, weight: .heavy))
                    Text(state.profile?.email ?? "").font(.subheadline).foregroundStyle(.secondary)
                }.padding(.vertical, 12)
                if let economy = state.economy {
                    RushCard {
                        HStack(spacing: 18) {
                            LeagueBadge(id: economy.league.id)
                            VStack(alignment: .leading, spacing: 10) {
                                Text(L10n.text("Уровень \(economy.level ?? 1) · \(L10n.content(economy.league.name))")).font(.headline)
                                ProgressView(value: Double(economy.experienceIntoLevel ?? 0), total: Double(max(1, economy.experienceForNextLevel ?? 100))).tint(RushTheme.teal)
                                Text(L10n.text("\(economy.experienceIntoLevel ?? 0) / \(economy.experienceForNextLevel ?? 100) опыта")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                NavigationLink { LevelProgressView() } label: { FeatureTile(title: L10n.text("Уровень и энергия"), detail: L10n.text("Опыт, бонусы и рост запаса искр"), symbol: "sparkles", color: RushTheme.gold) }.buttonStyle(.plain)
                NavigationLink { AchievementsView() } label: {
                    FeatureTile(
                        title: claimableAchievements > 0 ? L10n.text("Можно забрать награду") : L10n.text("Достижения"),
                        detail: claimableAchievements > 0 ? L10n.text("Наград можно забрать: \(claimableAchievements)") : L10n.text("Твои победы заслуживают наград"),
                        symbol: "medal.fill", color: RushTheme.gold)
                }.buttonStyle(.plain)
                NavigationLink { FriendsView() } label: { FeatureTile(title: L10n.text("Друзья"), detail: L10n.text("Играй вместе и бросай вызовы"), symbol: "person.2.fill") }.buttonStyle(.plain)
                NavigationLink { HistoryView() } label: { FeatureTile(title: L10n.text("История дуэлей"), detail: L10n.text("Результаты и разбор ответов"), symbol: "clock.arrow.circlepath", color: .purple) }.buttonStyle(.plain)
                NavigationLink { SettingsView() } label: { FeatureTile(title: L10n.text("Настройки"), detail: L10n.text("Аккаунт и оформление"), symbol: "slider.horizontal.3", color: .gray) }.buttonStyle(.plain)
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Профиль"))
            .task { await load() }.refreshable { await load() }
    }
    private var claimableAchievements: Int { state.achievements.filter { $0.isAchieved && !$0.rewardClaimed }.count }
    private func load() async { do { try await state.loadProfile() } catch { state.error = error.localizedDescription } }
}

struct AvatarImage: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let path: String?
    var size: CGFloat = 96
    @EnvironmentObject private var state: AppState
    @State private var customImage: UIImage?
    var body: some View {
        let _ = interfaceLanguage
        Group {
            if let path, let index = Self.defaultIndex(path) {
                Image(String(format: "avatar_%02d", index)).resizable().scaledToFit()
            } else if let customImage {
                Image(uiImage: customImage).resizable().scaledToFill()
            } else { Image("avatar_01").resizable().scaledToFit() }
        }.frame(width: size, height: size).clipShape(Circle()).accessibilityLabel(L10n.text("Аватар"))
            .task(id: path) {
                customImage = nil
                guard let path, Self.defaultIndex(path) == nil, let url = AppConfig.mediaURL(path) else { return }
                do { customImage = UIImage(data: try await state.api.avatarData(at: url)) }
                catch { /* Keep the local placeholder when a remote avatar is temporarily unavailable. */ }
            }
    }
    static func defaultIndex(_ path: String) -> Int? {
        if path.hasPrefix("default:"), let index = Int(path.dropFirst(8)), (1...14).contains(index) { return index }
        guard let range = path.range(of: "avatar[_-]?(\\d{1,2})", options: .regularExpression) else { return nil }
        let digits = path[range].filter(\.isNumber)
        guard let index = Int(digits), (1...14).contains(index) else { return nil }
        return index
    }
}

struct AvatarPickerView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var buyingIndex: Int?
    @State private var buyingCustom = false
    private let prices = [4: 100, 5: 150, 6: 225, 7: 325, 8: 450, 9: 600, 10: 800, 11: 1100, 12: 1400, 13: 1800, 14: 2300]
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 24) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], spacing: 20) {
                    ForEach(1...14, id: \.self) { index in
                        Button {
                            if isSelected(index) { return }
                            if unlocked(index) {
                                state.perform {
                                    let updated: Profile = try await state.api.call("users/profile/avatar/default/\(index)", method: "PUT")
                                    state.profile = updated; state.economy = updated.economy

                                }
                            } else if state.requireGold(prices[index] ?? 0) { buyingIndex = index }
                        } label: {
                            VStack(spacing: 8) {
                                Image(String(format: "avatar_%02d", index)).resizable().scaledToFit().frame(height: 86).clipShape(Circle())
                                if unlocked(index) { Label(isSelected(index) ? L10n.text("Выбран") : L10n.text("Выбрать"), systemImage: isSelected(index) ? "checkmark.circle.fill" : "circle").font(.caption.bold()).foregroundStyle(isSelected(index) ? RushTheme.teal : .secondary) }
                                else { Label("\(prices[index] ?? 0)", systemImage: "star.circle.fill").font(.caption.bold()).foregroundStyle(RushTheme.gold) }
                            }.padding(12)
                                .background(isSelected(index) ? RushTheme.teal.opacity(0.10) : RushTheme.card, in: RoundedRectangle(cornerRadius: 22))
                                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(isSelected(index) ? RushTheme.teal : .clear, lineWidth: 2))
                        }.buttonStyle(.plain).disabled(state.busy)
                            .accessibilityAddTraits(isSelected(index) ? .isSelected : [])
                    }
                }
                if state.busy { ProgressView(L10n.text("Сохраняем аватар…")) }
                if state.profile?.customAvatarUnlocked == true {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label(L10n.text("Загрузить своё фото"), systemImage: "photo")
                    }.buttonStyle(SoftButtonStyle()).disabled(state.busy)
                } else {
                    Button(L10n.text("Свой аватар · 5000 золота")) {
                        guard state.requireGold(5000) else { return }
                        buyingCustom = true
                    }.buttonStyle(SoftButtonStyle()).disabled(state.busy)
                }
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.navigationTitle(L10n.text("Аватары")).background(RushTheme.background)
            .confirmationDialog(L10n.text("Купить аватар за \(prices[buyingIndex ?? 0] ?? 0) золота?"), isPresented: Binding(get: { buyingIndex != nil }, set: { if !$0 { buyingIndex = nil } }), titleVisibility: .visible) {
                if let index = buyingIndex {
                    Button(L10n.text("Купить")) {
                        let price = prices[index] ?? 0
                        buyingIndex = nil
                        guard state.requireGold(price) else { return }
                        state.perform {
                            let _: Profile = try await state.api.call("users/profile/avatar/default/\(index)/purchase", method: "POST")
                            try await state.loadProfile()
                        }
                    }
                }
            }
            .confirmationDialog(L10n.text("Открыть загрузку своего фото за 5000 золота?"), isPresented: $buyingCustom, titleVisibility: .visible) {
                Button(L10n.text("Открыть за 5000 золота")) {
                    guard state.requireGold(5000) else { return }
                    state.perform {
                        let _: Profile = try await state.api.call("users/profile/avatar/custom/purchase", method: "POST")
                        try await state.loadProfile()
                    }
                }
            }
            .onChange(of: selectedPhoto) { _, item in
                guard let item else { return }
                state.perform {
                    guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                        throw APIError.response(0, L10n.text("Не удалось открыть выбранное изображение."))
                    }
                    let scale = min(1, 1024 / max(image.size.width, image.size.height))
                    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                    let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
                    let prepared = UIGraphicsImageRenderer(size: size, format: format).image { context in
                        UIColor.white.setFill(); context.fill(CGRect(origin: .zero, size: size))
                        image.draw(in: CGRect(origin: .zero, size: size))
                    }
                    guard let jpeg = prepared.jpegData(compressionQuality: 0.8), jpeg.count < 5_000_000 else {
                        throw APIError.response(0, L10n.text("Выберите изображение размером до 5 МБ."))
                    }
                    let _: Profile = try await state.api.uploadAvatar(jpeg)
                    selectedPhoto = nil
                    try await state.loadProfile()
                }
            }
    }
    private func isSelected(_ index: Int) -> Bool {
        guard let path = state.profile?.avatarUrl else { return index == 1 }
        return AvatarImage.defaultIndex(path) == index
    }
    private func unlocked(_ index: Int) -> Bool { index <= 3 || state.profile?.unlockedAvatarIndices?.contains(index) == true }
}

struct AchievementsView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    var body: some View {
        let _ = interfaceLanguage
        ScrollView { LazyVStack(spacing: 16) { ForEach(claimableFirst) { achievement in
            RushCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    JewelIcon(symbol: achievement.isAchieved ? "medal.fill" : "lock.fill", color: achievement.isAchieved ? RushTheme.gold : .gray, size: 46)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.content(achievement.title)).font(.headline)
                        Text(L10n.text("Награда · \(achievement.rewardGold) золота")).font(.caption).foregroundStyle(RushTheme.gold)
                    }
                }
                Text(L10n.content(achievement.description)).font(.subheadline)
                ProgressView(value: Double(min(achievement.currentValue, achievement.requiredValue)), total: Double(max(1, achievement.requiredValue)))
                Text("\(achievement.currentValue) / \(achievement.requiredValue)").font(.caption).foregroundStyle(.secondary)
                if achievement.isAchieved && !achievement.rewardClaimed {
                    Button(L10n.text("Получить \(achievement.rewardGold) золота")) { state.perform { try await state.claimAchievement(achievement) } }
                        .buttonStyle(SoftButtonStyle()).disabled(state.busy)
                } else if achievement.rewardClaimed { Text(L10n.text("Награда получена")).font(.caption).foregroundStyle(.green) }
            }
            }
        } }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity) }.background(RushTheme.background).navigationTitle(L10n.text("Достижения"))
            .task { await load() }.refreshable { await load() }
    }
    private var claimableFirst: [Achievement] {
        state.achievements.sorted { lhs, rhs in
            let leftReady = lhs.isAchieved && !lhs.rewardClaimed
            let rightReady = rhs.isAchieved && !rhs.rewardClaimed
            if leftReady != rightReady { return leftReady }
            return false
        }
    }
    private func load() async { do { try await state.loadAchievements() } catch { state.error = error.localizedDescription } }
}

struct SettingsView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("duelrush.language") private var language = "system"
    @AppStorage("duelrush.sounds") private var sounds = true
    @AppStorage("duelrush.haptics") private var haptics = true
    @AppStorage("duelrush.studyReminder.enabled") private var reminder = false
    @AppStorage("duelrush.studyReminder.hour") private var reminderHour = 22
    @AppStorage("duelrush.studyReminder.minute") private var reminderMinute = 0
    @State private var notificationMessage: String?
    @State private var email = ""
    @State private var deleting = false
    @State private var confirmText = ""
    @State private var loggingOut = false
    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                var parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                let clock = StudyReminderPlan.clamped(hour: reminderHour, minute: reminderMinute)
                parts.hour = clock.hour
                parts.minute = clock.minute
                return Calendar.current.date(from: parts) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                reminderHour = parts.hour ?? 22
                reminderMinute = parts.minute ?? 0
                guard reminder else { return }
                Task { await StudyReminder.refreshIfEnabled() }
            }
        )
    }
    var body: some View {
        let _ = interfaceLanguage
        Form {
            Section(L10n.text("Язык приложения")) {
                Picker(L10n.text("Язык"), selection: $language) {
                    ForEach(AppLanguage.allCases, id: \.rawValue) { item in Text(item.title).tag(item.rawValue) }
                }
                Text(L10n.text("Язык обучения — английский. Язык интерфейса можно менять в любое время.")).font(.footnote)
            }
            Section(L10n.text("Звуки и напоминания")) {
                Toggle(L10n.text("Звуки приложения"), isOn: $sounds)
                Toggle(L10n.text("Тактильный отклик"), isOn: $haptics)
                Button(L10n.text("Проверить звук")) { InteractionFeedback.play(.tap) }
                Toggle(L10n.text("Напоминать о практике"), isOn: Binding(get: { reminder }, set: { value in
                    if !value { reminder = false; StudyReminder.cancel() }
                    else {
                        Task {
                            do {
                                reminder = try await StudyReminder.enable()
                                if !reminder { notificationMessage = L10n.text("Разреши уведомления DuelRush в настройках iPhone.") }
                            } catch { notificationMessage = error.localizedDescription }
                        }
                    }
                }))
                if reminder {
                    DatePicker(L10n.text("Время напоминания"), selection: reminderTime, displayedComponents: .hourAndMinute)
                }
                if let notificationMessage { Text(notificationMessage).font(.footnote).foregroundStyle(.secondary) }
            }
            Section(L10n.text("Оформление")) {
                Picker(L10n.text("Тема"), selection: $appearance) {
                    Text(L10n.text("Как на устройстве")).tag("system")
                    Text(L10n.text("Светлая")).tag("light")
                    Text(L10n.text("Тёмная")).tag("dark")
                }
            }
            Section(L10n.text("Электронная почта")) {
                TextField("Email", text: $email).keyboardType(.emailAddress).textContentType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(L10n.text("Сохранить")) {
                    state.perform {
                        let _: Profile = try await state.api.call("users/profile", method: "PUT", body: ["email": email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()])
                        try await state.loadProfile()
                        state.notice = RewardNotice(title: L10n.text("Профиль обновлён"), detail: L10n.text("Электронная почта сохранена"))
                    }
                }.disabled(state.busy || !email.contains("@") || email == state.profile?.email)
            }
            Section(L10n.text("Поддержка")) {
                if AppConfig.applePurchasesEnabled {
                    Link(L10n.text("Управлять подпиской Apple"), destination: AppConfig.subscriptionsURL)
                    Text(L10n.text("Удаление аккаунта DuelRush не отменяет подписку Apple. Отмените её отдельно, если она больше не нужна."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Link(L10n.text("Написать нам"), destination: AppConfig.supportURL)
                Link(L10n.text("Политика конфиденциальности"), destination: AppConfig.privacyURL)
                LabeledContent(L10n.text("Версия"), value: "1.1.0 · iOS Parity")
                NavigationLink(L10n.text("Правила экономики")) { EconomyGuideView() }
                NavigationLink(L10n.text("Как играть")) { OnboardingView() }
                #if DEBUG
                NavigationLink(L10n.text("Тестовый магазин без оплаты")) { CommercePreviewView() }
                NavigationLink(L10n.text("Предпросмотр функций")) { FeaturePreviewView() }
                #endif
            }
            Section {
                Button(L10n.text("Выйти из аккаунта"), role: .destructive) { loggingOut = true }.disabled(state.busy || state.searching)
                Button(L10n.text("Удалить аккаунт"), role: .destructive) { confirmText = ""; deleting = true }.disabled(state.busy || state.searching)
            } footer: { Text(L10n.text("Удаление затронет общий аккаунт DuelRush, включая прогресс на Android. Восстановить его нельзя.")) }
        }.navigationTitle(L10n.text("Настройки")).onAppear { email = state.profile?.email ?? "" }
            .confirmationDialog(L10n.text("Выйти из аккаунта?"), isPresented: $loggingOut, titleVisibility: .visible) {
                Button(L10n.text("Выйти"), role: .destructive) { state.perform { try state.signOut() } }
            }
            .alert(L10n.text("Удалить аккаунт навсегда?"), isPresented: $deleting) {
                TextField(L10n.text("Введите УДАЛИТЬ"), text: $confirmText)
                Button(L10n.text("Удалить навсегда"), role: .destructive) {
                    state.perform { try await state.deleteAccount() }
                }.disabled(confirmText != L10n.text("УДАЛИТЬ"))
                Button(L10n.text("Отмена"), role: .cancel) { }
            } message: { Text(L10n.text("Аккаунт и связанный прогресс будут удалены с сервера. Для подтверждения введите УДАЛИТЬ.")) }
    }
}

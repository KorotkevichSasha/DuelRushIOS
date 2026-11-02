import SwiftUI

@main
struct DuelRushApp: App {
    @StateObject private var state = AppState()
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("duelrush.language") private var language = "system"

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(state)
                .tint(RushTheme.accent)
                .environment(\.locale, Locale(identifier: AppLanguage.resolved(language)))
                .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
                .task { await state.restore() }
                .onOpenURL { GoogleLogin.handle($0) }
        }
    }
}

struct RootView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("duelrush.onboarding.complete") private var onboardingComplete = false
    var body: some View {
        let _ = interfaceLanguage
        Group {
            if state.restoring { ProgressView(L10n.text("Восстанавливаем сеанс…")) }
            else if !onboardingComplete { OnboardingView { onboardingComplete = true } }
            else if state.signedIn { MainTabs() }
            else { AuthView() }
        }
        .alert(L10n.text("Не удалось выполнить действие"), isPresented: Binding(
            get: { state.error != nil }, set: { if !$0 { state.error = nil } }
        ), actions: { Button(L10n.text("Понятно"), role: .cancel) { state.error = nil } },
        message: { Text(state.error ?? "") })
        .fullScreenCover(item: $state.workout) { WorkoutView(workout: $0) }
        .sheet(item: $state.notice) { RewardView(notice: $0) }
        .safeAreaInset(edge: .top) {
            if state.signedIn, onboardingComplete, state.workout == nil, let challenge = state.challenges.first {
                FriendChallengeBanner(challenge: challenge)
            }
        }
        .task(id: "\(state.signedIn)-\(scenePhase)") {
            guard state.signedIn, scenePhase == .active else { return }
            await StudyReminder.refreshIfEnabled()
            while !Task.isCancelled {
                await state.refreshSocial()
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && state.searching { state.cancelSearch() }
        }
    }
}

struct MainTabs: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    var body: some View {
        let _ = interfaceLanguage
        TabView(selection: $state.selectedTab) {
            NavigationStack { StoreView() }
                .tabItem { Label(L10n.text("Магазин"), systemImage: "gift.fill") }
                .badge(state.economy?.dailyGiftAvailable == true ? "!" : nil)
                .tag(0)
            NavigationStack { LearnView() }
                .tabItem { Label(L10n.text("Обучение"), systemImage: "book.fill") }
                .tag(1)
            NavigationStack { ArenaView() }
                .tabItem { Label(L10n.text("Дуэли"), systemImage: "bolt.shield.fill") }
                .tag(2)
            NavigationStack { RankingView() }
                .tabItem { Label(L10n.text("Рейтинг"), systemImage: "trophy.fill") }
                .tag(3)
            NavigationStack { ProfileView() }
                .tabItem { Label(L10n.text("Профиль"), systemImage: "person.fill") }
                .badge(state.incoming.count + state.challenges.count)
                .tag(4)
        }
    }
}

struct FriendChallengeBanner: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    let challenge: Challenge
    var body: some View {
        let _ = interfaceLanguage
        VStack(alignment: .leading, spacing: 10) {
            Label(L10n.text("\(challenge.challengerUsername) зовёт на дуэль"), systemImage: "bolt.shield.fill").font(.subheadline.bold())
            HStack {
                Text(difficultyLabel(challenge.difficulty)).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("Играть")) { state.perform { try await state.respond(challenge, accept: true) } }.buttonStyle(SoftButtonStyle())
                    .disabled(state.busy || state.searching || state.savedWorkout != nil || state.pendingFriendChallenge != nil || state.acceptingFriendChallenge != nil)
                Button(L10n.text("Отклонить")) { state.perform { try await state.respond(challenge, accept: false) } }.font(.caption.bold()).disabled(state.busy)
            }
        }.padding(14).background(RushTheme.card).overlay(alignment: .bottom) { Divider() }
    }
}

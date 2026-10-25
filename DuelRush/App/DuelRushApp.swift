import SwiftUI

@main
struct DuelRushApp: App {
    @StateObject private var state = AppState()
    @AppStorage("appearance") private var appearance = "system"

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(state)
                .tint(RushTheme.accent)
                .environment(\.locale, Locale(identifier: "ru"))
                .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
                .task { await state.restore() }
                .onOpenURL { GoogleLogin.handle($0) }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("duelrush.onboarding.complete") private var onboardingComplete = false
    var body: some View {
        Group {
            if state.restoring { ProgressView("Восстанавливаем сеанс…") }
            else if !onboardingComplete { OnboardingView { onboardingComplete = true } }
            else if state.signedIn { MainTabs() }
            else { AuthView() }
        }
        .alert("Не удалось выполнить действие", isPresented: Binding(
            get: { state.error != nil }, set: { if !$0 { state.error = nil } }
        ), actions: { Button("Понятно", role: .cancel) { state.error = nil } },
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
    @EnvironmentObject private var state: AppState
    var body: some View {
        TabView(selection: $state.selectedTab) {
            NavigationStack { StoreView() }
                .tabItem { Label("Магазин", systemImage: "gift.fill") }
                .badge(state.economy?.dailyGiftAvailable == true ? "!" : nil)
                .tag(0)
            NavigationStack { LearnView() }
                .tabItem { Label("Обучение", systemImage: "book.fill") }
                .tag(1)
            NavigationStack { ArenaView() }
                .tabItem { Label("Дуэли", systemImage: "bolt.shield.fill") }
                .tag(2)
            NavigationStack { RankingView() }
                .tabItem { Label("Рейтинг", systemImage: "trophy.fill") }
                .tag(3)
            NavigationStack { ProfileView() }
                .tabItem { Label("Профиль", systemImage: "person.fill") }
                .badge(state.incoming.count + state.challenges.count)
                .tag(4)
        }
    }
}

struct FriendChallengeBanner: View {
    @EnvironmentObject private var state: AppState
    let challenge: Challenge
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("\(challenge.challengerUsername) зовёт на дуэль", systemImage: "bolt.shield.fill").font(.subheadline.bold())
            HStack {
                Text(difficultyLabel(challenge.difficulty)).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Играть") { state.perform { try await state.respond(challenge, accept: true) } }.buttonStyle(SoftButtonStyle())
                    .disabled(state.busy || state.searching || state.savedWorkout != nil || state.pendingFriendChallenge != nil || state.acceptingFriendChallenge != nil)
                Button("Отклонить") { state.perform { try await state.respond(challenge, accept: false) } }.font(.caption.bold()).disabled(state.busy)
            }
        }.padding(14).background(RushTheme.card).overlay(alignment: .bottom) { Divider() }
    }
}

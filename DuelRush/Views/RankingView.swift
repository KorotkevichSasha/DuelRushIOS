import SwiftUI

struct RankingView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @State private var scope = BoardScope.nearby
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 22) {
                if let economy = state.economy {
                    VStack(spacing: 16) {
                        Text(L10n.text("ТВОЯ ЛИГА")).font(.caption.bold()).tracking(3).foregroundStyle(.secondary)
                        LeagueBadge(id: economy.league.id, size: 112).padding(12)
                        Text(L10n.content(economy.league.name)).font(.system(.largeTitle, design: .rounded, weight: .heavy))
                        Text(L10n.text("\(economy.ratingPoints) рейтинга")).font(.title3.bold()).foregroundStyle(RushTheme.teal)
                    }.frame(maxWidth: .infinity).padding(.vertical, 12)
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            ProgressView(value: Double(economy.league.progressPercent), total: 100).tint(RushTheme.gold)
                            Text(economy.league.pointsToNextLeague.map { L10n.text("Ещё \($0) очков до следующей лиги") } ?? L10n.text("Ты в высшей лиге!")).font(.subheadline)
                        }
                    }
                }
                if let board = state.leaderboard {
                    NavigationLink { LeagueCollectionView() } label: {
                        FeatureTile(title: L10n.text("Все лиги и награды"), detail: L10n.text("Посмотри путь до Legend"), symbol: "shield.lefthalf.filled", color: RushTheme.gold)
                    }.buttonStyle(.plain)
                    HStack {
                        Text(scope.title).font(.title2.bold())
                        Spacer()
                        Text(L10n.text("Ты #\(board.currentUser.rank)")).font(.subheadline.bold()).foregroundStyle(RushTheme.teal)
                    }
                    if let points = board.currentUser.pointsToNextRank {
                        Text(L10n.text("Ещё \(points) очков до следующего места")).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Picker(L10n.text("Таблица"), selection: $scope) {
                        ForEach(BoardScope.allCases) { item in Text(item.title).tag(item) }
                    }.pickerStyle(.segmented)
                    switch scope {
                    case .nearby: nearby(board)
                    case .top: top(board)
                    case .friends: friends
                    }
                } else { EmptyMessage(title: L10n.text("Рейтинг"), symbol: "trophy", detail: L10n.text("Потяните вниз, чтобы загрузить таблицу.")) }
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Рейтинг"))
            .task { await load() }.refreshable { await load() }
    }
    private func nearby(_ board: Leaderboard) -> some View {
        VStack(spacing: 12) {
            if state.nearbyPlayers.isEmpty {
                RushCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.text("Ты #\(board.currentUser.rank)")).font(.headline)
                        Text(L10n.text("Имена игроков на соседних местах сейчас недоступны."))
                            .font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                ForEach(state.nearbyPlayers) { user in rankedRow(user, youID: board.currentUser.id) }
            }
        }
    }
    private func top(_ board: Leaderboard) -> some View {
        LazyVStack(spacing: 12) {
            ForEach(board.top.content) { user in rankedRow(user, youID: board.currentUser.id) }
        }
    }
    private var friends: some View {
        VStack(spacing: 12) {
            if state.friends.isEmpty {
                EmptyMessage(title: L10n.text("Рейтинг друзей"), symbol: "person.2.fill", detail: L10n.text("Добавь друга, чтобы сравнить места."))
                NavigationLink { FriendsView() } label: {
                    FeatureTile(title: L10n.text("Друзья"), detail: L10n.text("Найди игрока и отправь заявку"), symbol: "person.badge.plus", color: RushTheme.teal)
                }.buttonStyle(.plain)
            } else {
                ForEach(friendPlaces) { place in
                    RushCard {
                        HStack(spacing: 12) {
                            Text("\(place.place)").font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(place.place <= 3 ? RushTheme.gold : .secondary).frame(width: 26)
                            AvatarImage(path: place.avatarUrl, size: 44)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(place.username).font(.headline).foregroundStyle(.primary).lineLimit(1)
                                if place.isYou { Text(L10n.text("Ты")).font(.caption.bold()).foregroundStyle(RushTheme.teal) }
                            }
                            Spacer(minLength: 0)
                            Text("\(place.points)").font(.caption.bold())
                        }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(place.isYou ? RushTheme.teal : .clear, lineWidth: 2))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(place.isYou ? L10n.text("Ты, место \(place.place), \(place.points) рейтинга") : L10n.text("\(place.username), место \(place.place), \(place.points) рейтинга"))
                }
            }
        }
    }
    private var friendPlaces: [FriendPlace] {
        guard let profile = state.profile else { return [] }
        return LeaderboardWindow.friendPlaces(
            youID: profile.id, youName: profile.username, youPoints: profile.points, youAvatar: profile.avatarUrl,
            friends: state.friends.map { FriendSeed(id: $0.id, username: $0.username, points: $0.points, avatarUrl: $0.avatarUrl) })
    }
    private func rankedRow(_ user: RankedUser, youID: String) -> some View {
        let mine = user.id == youID
        return NavigationLink { PlayerProfileView(user: user) } label: {
            RushCard {
                HStack(spacing: 12) {
                    Text("\(user.rank)").font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(user.rank <= 3 ? RushTheme.gold : .secondary).frame(width: 26)
                    AvatarImage(path: user.avatarUrl, size: 44)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(user.username).font(.headline).foregroundStyle(.primary).lineLimit(1)
                        Text(mine ? L10n.text("Ты") : L10n.text("Уровень \(user.level ?? 1)")).font(.caption).foregroundStyle(mine ? RushTheme.teal : .secondary)
                    }
                    Spacer(minLength: 0)
                    VStack(spacing: 5) {
                        LeagueBadge(id: user.league?.id ?? "EMBER", size: 32)
                        Text("\(user.points)").font(.caption.bold()).foregroundStyle(.primary)
                    }
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(mine ? RushTheme.teal : .clear, lineWidth: 2))
        }.buttonStyle(.plain).accessibilityLabel(mine ? L10n.text("Ты, место \(user.rank), \(user.points) рейтинга") : L10n.text("\(user.username), \(user.points) рейтинга. Открыть профиль"))
    }
    private func load() async {
        do {
            try await state.loadLeaderboard()
            if state.friends.isEmpty { try? await state.loadFriends() }
        } catch { state.error = error.localizedDescription }
    }
}

private enum BoardScope: String, CaseIterable, Identifiable {
    case nearby, top, friends
    var id: String { rawValue }
    var title: String {
        switch self {
        case .nearby: return L10n.text("Рядом")
        case .top: return L10n.text("Топ")
        case .friends: return L10n.text("Друзья")
        }
    }
}

struct PlayerProfileView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let user: RankedUser
    @EnvironmentObject private var state: AppState
    @State private var profile: Profile?
    @State private var loading = true
    @State private var failure: String?
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 24) {
                AvatarImage(path: profile?.avatarUrl ?? user.avatarUrl, size: 120).padding(.top, 24)
                Text(profile?.username ?? user.username).font(.system(.largeTitle, design: .rounded, weight: .heavy))
                LeagueBadge(id: profile?.economy?.league.id ?? user.league?.id ?? "EMBER", size: 90)
                Text(L10n.content(profile?.economy?.league.name ?? user.league?.name ?? "Ember")).font(.title2.bold())
                RushCard {
                    HStack {
                        metric(L10n.text("Рейтинг"), value: "\(profile?.points ?? user.points)")
                        Spacer()
                        metric(L10n.text("Уровень"), value: "\(profile?.economy?.level ?? user.level ?? 1)")
                        Spacer()
                        metric(L10n.text("Место"), value: "#\(user.rank)")
                    }
                }
                if let economy = profile?.economy {
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Label(L10n.text("Серия дуэлей: \(economy.duelStreakDays ?? 0)"), systemImage: "flame.fill").foregroundStyle(RushTheme.accent)
                            ProgressView(value: Double(economy.experienceIntoLevel ?? 0), total: Double(max(1, economy.experienceForNextLevel ?? 100))).tint(RushTheme.teal)
                            Text(L10n.text("\(economy.experienceIntoLevel ?? 0) / \(economy.experienceForNextLevel ?? 100) опыта до следующего уровня")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if loading { ProgressView(L10n.text("Обновляем профиль…")) }
                if let failure {
                    Text(failure).font(.footnote).foregroundStyle(.secondary)
                    Button(L10n.text("Попробовать снова")) { Task { await load() } }.buttonStyle(SoftButtonStyle())
                }
            }.padding(24).frame(maxWidth: 600).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Игрок")).navigationBarTitleDisplayMode(.inline)
            .task { await load() }.refreshable { await load() }
    }
    private func metric(_ title: String, value: String) -> some View {
        VStack(spacing: 8) { Text(value).font(.title2.bold()); Text(title).font(.caption).foregroundStyle(.secondary) }
    }
    private func load() async {
        loading = true; failure = nil
        defer { loading = false }
        do { profile = try await state.api.call("users/\(user.id)/profile") }
        catch { failure = error.localizedDescription }
    }
}

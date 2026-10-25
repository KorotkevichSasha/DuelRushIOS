import SwiftUI

struct RankingView: View {
    @EnvironmentObject private var state: AppState
    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                if let economy = state.economy {
                    VStack(spacing: 16) {
                        Text("ТВОЯ ЛИГА").font(.caption.bold()).tracking(3).foregroundStyle(.secondary)
                        LeagueBadge(id: economy.league.id, size: 112).padding(12)
                        Text(economy.league.name).font(.system(.largeTitle, design: .rounded, weight: .heavy))
                        Text("\(economy.ratingPoints) рейтинга").font(.title3.bold()).foregroundStyle(RushTheme.teal)
                    }.frame(maxWidth: .infinity).padding(.vertical, 12)
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            ProgressView(value: Double(economy.league.progressPercent), total: 100).tint(RushTheme.gold)
                            Text(economy.league.pointsToNextLeague.map { "Ещё \($0) очков до следующей лиги" } ?? "Ты в высшей лиге!").font(.subheadline)
                        }
                    }
                }
                if let board = state.leaderboard {
                    NavigationLink { LeagueCollectionView() } label: {
                        FeatureTile(title: "Все лиги и награды", detail: "Посмотри путь до Legend", symbol: "shield.lefthalf.filled", color: RushTheme.gold)
                    }.buttonStyle(.plain)
                    HStack {
                        Text("Лучшие игроки").font(.title2.bold())
                        Spacer()
                        Text("Ты #\(board.currentUser.rank)").font(.subheadline.bold()).foregroundStyle(RushTheme.teal)
                    }
                    if let points = board.currentUser.pointsToNextRank {
                        Text("Ещё \(points) очков до следующего места").font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    LazyVStack(spacing: 12) {
                        ForEach(board.top.content) { user in
                            NavigationLink { PlayerProfileView(user: user) } label: {
                                RushCard {
                                    HStack(spacing: 12) {
                                        Text("\(user.rank)").font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(user.rank <= 3 ? RushTheme.gold : .secondary).frame(width: 26)
                                        AvatarImage(path: user.avatarUrl, size: 44)
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(user.username).font(.headline).foregroundStyle(.primary).lineLimit(1)
                                            Text("Уровень \(user.level ?? 1)").font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 0)
                                        VStack(spacing: 5) {
                                            LeagueBadge(id: user.league?.id ?? "EMBER", size: 32)
                                            Text("\(user.points)").font(.caption.bold()).foregroundStyle(.primary)
                                        }
                                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                    }
                                }
                            }.buttonStyle(.plain).accessibilityLabel("\(user.username), \(user.points) рейтинга. Открыть профиль")
                        }
                    }
                } else { EmptyMessage(title: "Рейтинг", symbol: "trophy", detail: "Потяните вниз, чтобы загрузить таблицу.") }
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Рейтинг")
            .task { await load() }.refreshable { await load() }
    }
    private func load() async { do { try await state.loadLeaderboard() } catch { state.error = error.localizedDescription } }
}

struct PlayerProfileView: View {
    let user: RankedUser
    @EnvironmentObject private var state: AppState
    @State private var profile: Profile?
    @State private var loading = true
    @State private var failure: String?
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                AvatarImage(path: profile?.avatarUrl ?? user.avatarUrl, size: 120).padding(.top, 24)
                Text(profile?.username ?? user.username).font(.system(.largeTitle, design: .rounded, weight: .heavy))
                LeagueBadge(id: profile?.economy?.league.id ?? user.league?.id ?? "EMBER", size: 90)
                Text(profile?.economy?.league.name ?? user.league?.name ?? "Ember").font(.title2.bold())
                RushCard {
                    HStack {
                        metric("Рейтинг", value: "\(profile?.points ?? user.points)")
                        Spacer()
                        metric("Уровень", value: "\(profile?.economy?.level ?? user.level ?? 1)")
                        Spacer()
                        metric("Место", value: "#\(user.rank)")
                    }
                }
                if let economy = profile?.economy {
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Серия дуэлей: \(economy.duelStreakDays ?? 0)", systemImage: "flame.fill").foregroundStyle(RushTheme.accent)
                            ProgressView(value: Double(economy.experienceIntoLevel ?? 0), total: Double(max(1, economy.experienceForNextLevel ?? 100))).tint(RushTheme.teal)
                            Text("\(economy.experienceIntoLevel ?? 0) / \(economy.experienceForNextLevel ?? 100) опыта до следующего уровня").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if loading { ProgressView("Обновляем профиль…") }
                if let failure {
                    Text(failure).font(.footnote).foregroundStyle(.secondary)
                    Button("Попробовать снова") { Task { await load() } }.buttonStyle(SoftButtonStyle())
                }
            }.padding(24).frame(maxWidth: 600).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Игрок").navigationBarTitleDisplayMode(.inline)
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

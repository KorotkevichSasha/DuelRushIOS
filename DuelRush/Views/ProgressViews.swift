import SwiftUI

struct LearningPathCard: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    private var completed: Int { state.lessons.filter(\.isCompleted).count }
    private var next: LessonSummary? {
        state.lessons.filter { !$0.isCompleted }.sorted {
            let levels = ["EASY", "MEDIUM", "HARD"]
            let lhs = levels.firstIndex(of: $0.difficulty) ?? 1, rhs = levels.firstIndex(of: $1.difficulty) ?? 1
            return lhs == rhs ? $0.topic < $1.topic : lhs < rhs
        }.first
    }
    var body: some View {
        let _ = interfaceLanguage
        let habit = LearningProgress(results: state.localHistory)
        RushCard {
            VStack(alignment: .leading, spacing: 16) {
                Label(L10n.text("Твой путь обучения"), systemImage: "point.topleft.down.curvedto.point.bottomright.up").font(.title3.bold())
                ProgressView(value: Double(completed), total: Double(max(1, state.lessons.count))).tint(RushTheme.teal)
                Text(L10n.text("Пройдено \(completed) из \(state.lessons.count) уроков")).font(.subheadline)
                HStack {
                    Label(L10n.text("Серия практики: \(habit.streakDays)"), systemImage: "flame.fill")
                    Spacer()
                    Text(L10n.text("\(habit.minutesToday) / 10 мин сегодня"))
                }.font(.caption).foregroundStyle(.secondary)
                if let next {
                    Button { state.perform { try await state.startLesson(next) } } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(L10n.text("Продолжить обучение")).font(.headline)
                            Text("\(L10n.content(next.topic)) · \(difficultyLabel(next.difficulty))").font(.caption)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(RushButtonStyle()).disabled(state.busy || state.workout != nil || state.savedWorkout != nil)
                } else if !state.lessons.isEmpty {
                    Label(L10n.text("Все уроки пройдены! Можно повторить любую тему."), systemImage: "checkmark.seal.fill").foregroundStyle(RushTheme.teal).font(.subheadline)
                }
                Text(L10n.text("Время практики учитывается на этом устройстве; завершённые уроки общие с Android.")).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

struct LeagueCollectionView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            LazyVStack(spacing: 18) {
                Text(L10n.text("От первой искры до легенды")).font(.system(.title, design: .rounded, weight: .heavy)).multilineTextAlignment(.center).padding(.vertical)
                ForEach(LeagueMilestone.all) { league in
                    RushCard {
                        HStack(spacing: 22) {
                            LeagueBadge(id: league.id, size: 64)
                            VStack(alignment: .leading, spacing: 7) {
                                Text(L10n.content(league.name)).font(.title3.bold())
                                Text(L10n.text("От \(league.points) рейтинга")).font(.subheadline).foregroundStyle(.secondary)
                                if league.bonusGold > 0 {
                                    Label(L10n.text("Первое повышение: +\(league.bonusGold) золота"), systemImage: "star.circle.fill").font(.caption).foregroundStyle(RushTheme.gold)
                                }
                                if league.id == state.economy?.league.id { Label(L10n.text("Твоя лига"), systemImage: "checkmark.circle.fill").font(.caption.bold()).foregroundStyle(RushTheme.teal) }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Все лиги")).navigationBarTitleDisplayMode(.inline)
    }
}

struct LevelProgressView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 24) {
                JewelIcon(symbol: "sparkles", color: RushTheme.gold, size: 100)
                Text(L10n.text("Уровень \(state.economy?.level ?? 1)")).font(.system(.largeTitle, design: .rounded, weight: .heavy))
                if let economy = state.economy {
                    RushCard {
                        VStack(alignment: .leading, spacing: 16) {
                            ProgressView(value: Double(economy.experienceIntoLevel ?? 0), total: Double(max(1, economy.experienceForNextLevel ?? 100))).tint(RushTheme.teal)
                            Text(L10n.text("\(economy.experienceIntoLevel ?? 0) / \(economy.experienceForNextLevel ?? 100) опыта")).font(.headline)
                            Label(L10n.text("Запас энергии: \(economy.maxRushCharges) искр"), systemImage: "bolt.fill").foregroundStyle(RushTheme.teal)
                            Text(L10n.text("Каждый новый уровень приносит 25 золота. На 5-м уровне запас вырастает до 5 искр, затем прибавляется по одной каждые 5 уровней, максимум — 10."))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                NavigationLink { EconomyGuideView() } label: {
                    FeatureTile(title: L10n.text("Где получать опыт"), detail: L10n.text("Награды за дуэли и обучение"), symbol: "info.circle.fill", color: RushTheme.teal)
                }.buttonStyle(.plain)
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Твой уровень")).navigationBarTitleDisplayMode(.inline)
    }
}

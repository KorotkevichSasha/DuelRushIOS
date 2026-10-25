import SwiftUI

struct LearningPathCard: View {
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
        let habit = LearningProgress(results: state.localHistory)
        RushCard {
            VStack(alignment: .leading, spacing: 16) {
                Label("Твой путь обучения", systemImage: "point.topleft.down.curvedto.point.bottomright.up").font(.title3.bold())
                ProgressView(value: Double(completed), total: Double(max(1, state.lessons.count))).tint(RushTheme.teal)
                Text("Пройдено \(completed) из \(state.lessons.count) уроков").font(.subheadline)
                HStack {
                    Label("Серия практики: \(habit.streakDays)", systemImage: "flame.fill")
                    Spacer()
                    Text("\(habit.minutesToday) / 10 мин сегодня")
                }.font(.caption).foregroundStyle(.secondary)
                if let next {
                    Button { state.perform { try await state.startLesson(next) } } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Продолжить обучение").font(.headline)
                            Text("\(next.topic) · \(difficultyLabel(next.difficulty))").font(.caption)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(RushButtonStyle()).disabled(state.busy || state.workout != nil || state.savedWorkout != nil)
                } else if !state.lessons.isEmpty {
                    Label("Все уроки пройдены! Можно повторить любую тему.", systemImage: "checkmark.seal.fill").foregroundStyle(RushTheme.teal).font(.subheadline)
                }
                Text("Время практики учитывается на этом устройстве; завершённые уроки общие с Android.").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

struct LeagueCollectionView: View {
    @EnvironmentObject private var state: AppState
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                Text("От первой искры до легенды").font(.system(.title, design: .rounded, weight: .heavy)).multilineTextAlignment(.center).padding(.vertical)
                ForEach(LeagueMilestone.all) { league in
                    RushCard {
                        HStack(spacing: 22) {
                            LeagueBadge(id: league.id, size: 64)
                            VStack(alignment: .leading, spacing: 7) {
                                Text(league.name).font(.title3.bold())
                                Text("От \(league.points) рейтинга").font(.subheadline).foregroundStyle(.secondary)
                                if league.bonusGold > 0 {
                                    Label("Первое повышение: +\(league.bonusGold) золота", systemImage: "star.circle.fill").font(.caption).foregroundStyle(RushTheme.gold)
                                }
                                if league.id == state.economy?.league.id { Label("Твоя лига", systemImage: "checkmark.circle.fill").font(.caption.bold()).foregroundStyle(RushTheme.teal) }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Все лиги").navigationBarTitleDisplayMode(.inline)
    }
}

struct LevelProgressView: View {
    @EnvironmentObject private var state: AppState
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                JewelIcon(symbol: "sparkles", color: RushTheme.gold, size: 100)
                Text("Уровень \(state.economy?.level ?? 1)").font(.system(.largeTitle, design: .rounded, weight: .heavy))
                if let economy = state.economy {
                    RushCard {
                        VStack(alignment: .leading, spacing: 16) {
                            ProgressView(value: Double(economy.experienceIntoLevel ?? 0), total: Double(max(1, economy.experienceForNextLevel ?? 100))).tint(RushTheme.teal)
                            Text("\(economy.experienceIntoLevel ?? 0) / \(economy.experienceForNextLevel ?? 100) опыта").font(.headline)
                            Label("Запас энергии: \(economy.maxRushCharges) искр", systemImage: "bolt.fill").foregroundStyle(RushTheme.teal)
                            Text("Каждый новый уровень приносит 25 золота. На 5-м уровне запас вырастает до 5 искр, затем прибавляется по одной каждые 5 уровней, максимум — 10.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                NavigationLink { EconomyGuideView() } label: {
                    FeatureTile(title: "Где получать опыт", detail: "Награды за дуэли и обучение", symbol: "info.circle.fill", color: RushTheme.teal)
                }.buttonStyle(.plain)
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Твой уровень").navigationBarTitleDisplayMode(.inline)
    }
}

import SwiftUI

struct DuelChatButton: View {
    @ObservedObject var chat: DuelChatController
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: 6) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                if chat.unread > 0 {
                    Text("\(min(chat.unread, 99))").font(.caption2.bold()).foregroundStyle(.white)
                        .padding(5).background(RushTheme.accent, in: Circle())
                }
            }
        }.accessibilityLabel(chat.unread > 0 ? "Чат, новых сообщений: \(chat.unread)" : "Открыть чат дуэли")
    }
}

struct DuelOpponentStatus: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject var workout: Workout
    var body: some View {
        if let opponent = workout.opponent(ownID: state.profile?.id) {
            HStack(spacing: 12) {
                AvatarImage(path: opponent.avatarUrl, size: 36)
                VStack(alignment: .leading, spacing: 5) {
                    Text(opponent.username).font(.caption.bold())
                    if let progress = workout.opponentProgress {
                        ProgressView(value: Double(min(progress.answeredQuestions, progress.totalQuestions)), total: Double(max(1, progress.totalQuestions)))
                            .tint(RushTheme.teal)
                        Text(progress.finished ? "Закончил ответы" : "Ответил: \(progress.answeredQuestions) из \(progress.totalQuestions)")
                            .font(.caption2).foregroundStyle(.secondary)
                    } else { Text("Соперник в игре").font(.caption2).foregroundStyle(.secondary) }
                }
                Spacer()
                if opponent.virtualPlayer == true { Label("Бот", systemImage: "desktopcomputer").font(.caption) }
            }.padding(12).background(RushTheme.teal.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

struct DuelOutcomeView: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject var workout: Workout
    @State private var opponentReview = false
    @State private var retrying = false
    @State private var showEconomy = false
    private var settled: Bool { workout.settled || !workout.mode.isDuel }
    private var outcome: String {
        if let result = workout.result {
            if result.winner == "Draw" { return "Ничья!" }
            guard let winner = result.winner else { return "Дуэль завершена" }
            return winner == state.profile?.username ? "Победа!" : "В следующий раз получится"
        }
        if let history = workout.historyResult {
            let ownFirst = history.player1.userId == state.profile?.id
            let own = ownFirst ? history.player1Score : history.player2Score
            let other = ownFirst ? history.player2Score : history.player1Score
            if own == other { return "Ничья!" }
            return own > other ? "Победа!" : "В следующий раз получится"
        }
        if let opponent = workout.offlineOpponent {
            return OfflineDuelRules.outcome(yourScore: workout.engine.correctCount,
                yourTime: DuelPreparation.elapsed(since: workout.started, now: workout.finishedAt ?? Date()), opponent: opponent)
        }
        return "Твои ответы приняты"
    }

    var body: some View {
        VStack(spacing: 24) {
            hero
            if settled { score }
            else { waiting }
            if let result = workout.result { rewards(result) }
            if let boost = workout.rewardBoost {
                Label("Дополнительно: +\(boost.goldAwarded) золота · +\(boost.experienceAwarded) опыта", systemImage: "sparkles")
            }
            if workout.mode.isDuel && workout.historyResult != nil && workout.result == nil {
                Text("Счёт восстановлен из истории. Баланс обновлён с сервера; точная разбивка наград для этой дуэли недоступна.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if workout.offlineOpponent != nil {
                Label("Офлайн-тренировка", systemImage: "wifi.slash").font(.headline)
                Text("Результат сохранён на устройстве. Золото, опыт и рейтинг за офлайн-игру не начисляются.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            if workout.submitting { ProgressView("Отправляем ответы…") }
            if let error = workout.submissionError {
                Text(error).font(.footnote).foregroundStyle(RushTheme.accent)
                Button("Повторить отправку") { Task { await state.submitWorkout(workout) } }
                    .buttonStyle(SoftButtonStyle()).disabled(workout.submitting)
            }
            if settled { review }
            Button(settled ? "Вернуться в дуэли" : "На главный экран — результат сохранится в истории") {
                state.perform { try await state.closeWorkout(); state.selectedTab = 2 }
            }.buttonStyle(RushButtonStyle()).disabled(state.busy || workout.submitting || (!settled && !workout.submitted))
        }
        .sheet(isPresented: $showEconomy) { NavigationStack { EconomyGuideView() } }
    }

    private var hero: some View {
        VStack(spacing: 18) {
            JewelIcon(symbol: settled ? "trophy.fill" : "checkmark.seal.fill", color: RushTheme.gold, size: 110)
            Text(settled ? outcome : "Ты финишировал!").font(.system(.largeTitle, design: .rounded, weight: .heavy)).multilineTextAlignment(.center)
            Text(workout.opponent(ownID: state.profile?.id)?.virtualPlayer == true ? "ТРЕНИРОВКА С БОТОМ" : workout.duelContext?.friendChallenge == true ? "ДУЭЛЬ С ДРУГОМ" : workout.offlineOpponent != nil ? "ПРАКТИКА БЕЗ ИНТЕРНЕТА" : "РЕЗУЛЬТАТ ДУЭЛИ")
                .font(.caption.bold()).tracking(2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 12)
    }

    private var score: some View {
        let ownFirst = workout.duelContext?.duel.player1.userId == state.profile?.id || workout.historyResult?.player1.userId == state.profile?.id
        let leftScore = workout.result.map { ownFirst ? $0.player1Score : $0.player2Score }
            ?? workout.historyResult.map { ownFirst ? $0.player1Score : $0.player2Score } ?? workout.engine.correctCount
        let rightScore = workout.result.map { ownFirst ? $0.player2Score : $0.player1Score }
            ?? workout.historyResult.map { ownFirst ? $0.player2Score : $0.player1Score } ?? workout.offlineOpponent?.score ?? 0
        let opponent = workout.opponent(ownID: state.profile?.id)
        return RushCard {
            HStack(alignment: .center, spacing: 12) {
                player(name: "Ты", avatar: state.profile?.avatarUrl)
                Text("\(leftScore) : \(rightScore)").font(.system(size: 40, weight: .heavy, design: .rounded)).monospacedDigit().minimumScaleFactor(0.6)
                player(name: opponent?.username ?? workout.offlineOpponent?.name ?? "Соперник", avatar: opponent?.avatarUrl)
            }.frame(maxWidth: .infinity)
        }
    }

    private func player(name: String, avatar: String?) -> some View {
        VStack(spacing: 10) { AvatarImage(path: avatar, size: 50); Text(name).font(.caption.bold()).lineLimit(2).multilineTextAlignment(.center) }
            .frame(maxWidth: .infinity)
    }

    private var waiting: some View {
        RushCard {
            VStack(spacing: 18) {
                ProgressView()
                Text("Соперник ещё играет").font(.title3.bold())
                DuelOpponentStatus(workout: workout)
                Text("Мы автоматически получим результат и начисленные сервером награды. Можно пока открыть чат.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Проверить результат") {
                    retrying = true
                    Task {
                        defer { retrying = false }
                        do { try await state.recoverDuelResult(workout) }
                        catch { workout.submissionError = error.localizedDescription }
                    }
                }.buttonStyle(SoftButtonStyle()).disabled(retrying || workout.submitting)
            }.frame(maxWidth: .infinity)
        }
    }

    private func rewards(_ result: DuelResult) -> some View {
        VStack(spacing: 16) {
            RushCard {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Твои награды").font(.title2.bold())
                    HStack(spacing: 12) {
                        reward("Золото", value: "+\(result.goldAwarded)", symbol: "star.circle.fill", color: RushTheme.gold)
                        reward("Опыт", value: "+\(result.experienceAwarded)", symbol: "sparkles", color: RushTheme.teal)
                        reward("Рейтинг", value: "\(result.ratingDelta >= 0 ? "+" : "")\(result.ratingDelta)", symbol: "trophy.fill", color: .purple)
                    }
                    if result.rewardMultiplierApplied == true { Label("Усилитель наград применён", systemImage: "bolt.fill").foregroundStyle(RushTheme.gold).font(.subheadline.bold()) }
                    if let streak = result.duelStreakDays, streak > 0 { Label("Серия дуэлей: \(streak)", systemImage: "flame.fill").font(.subheadline) }
                    if workout.duelContext?.friendChallenge == true {
                        Text("Нерейтинговая игра не расходует искры и не меняет рейтинг. Опыт и серия учитываются сервером.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if result.leaguePromoted {
                RushCard {
                    HStack(spacing: 18) {
                        LeagueBadge(id: result.leagueId)
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Новая лига!").font(.title2.bold())
                            Text(state.economy?.league.name ?? result.leagueId).font(.headline)
                            Text("Бонус: +\(result.leagueBonusGold ?? 0) золота — включён в награду").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if result.levelPromoted == true || result.newLevel > (result.previousLevel ?? result.newLevel) {
                RushCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Новый уровень: \(result.newLevel)", systemImage: "star.fill").font(.title2.bold()).foregroundStyle(RushTheme.teal)
                        Text("Бонус: +\(result.levelBonusGold ?? 0) золота — включён в награду").font(.subheadline)
                        if let old = result.previousMaxRushCharges, let new = result.newMaxRushCharges, new > old {
                            Label("Запас искр вырос: \(old) → \(new)", systemImage: "bolt.fill").font(.headline)
                        }
                    }
                }
            }
            Button("Как начисляются награды?", systemImage: "info.circle") { showEconomy = true }.font(.footnote)
        }
    }

    private func reward(_ title: String, value: String, symbol: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(color).font(.title2)
            Text(value).font(.system(.title2, design: .rounded, weight: .heavy)).minimumScaleFactor(0.6)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity)
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Разбор ответов").font(.title2.bold())
            if workout.historyResult?.opponentAnswers?.isEmpty == false {
                Picker("Чьи ответы", selection: $opponentReview) { Text("Твои").tag(false); Text("Соперника").tag(true) }.pickerStyle(.segmented)
            }
            if let items = opponentReview ? workout.historyResult?.opponentAnswers : workout.historyResult?.yourAnswers, !items.isEmpty {
                ForEach(items) { item in
                    answerRow(number: item.questionNumber, question: item.questionText, answer: item.submittedAnswer ?? "",
                        correctAnswer: item.correctAnswer ?? "", correct: item.correct)
                }
            } else {
                ForEach(Array(workout.engine.questions.enumerated()), id: \.offset) { index, question in
                    let answer = workout.engine.answers.indices.contains(index) ? workout.engine.answers[index].submittedAnswer : ""
                    answerRow(number: index + 1, question: question.questionText, answer: answer,
                        correctAnswer: question.correctAnswers.first ?? "", correct: AnswerEvaluator.matches(question, answer: answer))
                }
            }
        }
        .task {
            guard case .duel(let id) = workout.mode, workout.historyResult == nil else { return }
            do {
                let page: Page<DuelHistory> = try await state.api.call("duels/history", query: ["size": "20"])
                workout.historyResult = page.content.first { $0.id == id }
            } catch { }
        }
    }

    private func answerRow(number: Int, question: String, answer: String, correctAnswer: String, correct: Bool) -> some View {
        RushCard {
            VStack(alignment: .leading, spacing: 10) {
                Label("Вопрос \(number)", systemImage: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.caption.bold()).foregroundStyle(correct ? RushTheme.teal : RushTheme.accent)
                Text(question).font(.headline)
                Text("Ответ: \(answer.isEmpty ? "Не отвечено" : answer)").font(.subheadline)
                if !correct { Text("Верно: \(correctAnswer)").font(.subheadline.bold()).foregroundStyle(RushTheme.teal) }
            }
        }
    }
}

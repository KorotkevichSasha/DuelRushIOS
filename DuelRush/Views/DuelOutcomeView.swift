import SwiftUI

struct DuelChatButton: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @ObservedObject var chat: DuelChatController
    let open: () -> Void
    var body: some View {
        let _ = interfaceLanguage
        Button(action: open) {
            HStack(spacing: 6) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                if chat.unread > 0 {
                    Text("\(min(chat.unread, 99))").font(.caption2.bold()).foregroundStyle(.white)
                        .padding(5).background(RushTheme.accent, in: Circle())
                }
            }
        }.accessibilityLabel(chat.unread > 0 ? L10n.text("Чат, новых сообщений: \(chat.unread)") : L10n.text("Открыть чат дуэли"))
    }
}

struct DuelOpponentStatus: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @ObservedObject var workout: Workout
    var body: some View {
        let _ = interfaceLanguage
        if let opponent = workout.opponent(ownID: state.profile?.id) {
            HStack(spacing: 12) {
                AvatarImage(path: opponent.avatarUrl, size: 36)
                VStack(alignment: .leading, spacing: 5) {
                    Text(opponent.username).font(.caption.bold())
                    if let progress = workout.opponentProgress {
                        ProgressView(value: Double(min(progress.answeredQuestions, progress.totalQuestions)), total: Double(max(1, progress.totalQuestions)))
                            .tint(RushTheme.teal)
                        Text(progress.finished ? L10n.text("Закончил ответы") : L10n.text("Ответил: \(progress.answeredQuestions) из \(progress.totalQuestions)"))
                            .font(.caption2).foregroundStyle(.secondary)
                    } else { Text(L10n.text("Соперник в игре")).font(.caption2).foregroundStyle(.secondary) }
                }
                Spacer()
                if opponent.virtualPlayer == true { Label(L10n.text("Бот"), systemImage: "desktopcomputer").font(.caption) }
            }.padding(12).background(RushTheme.teal.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

struct DuelOutcomeView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var workout: Workout
    @State private var opponentReview = false
    @State private var retrying = false
    @State private var showEconomy = false
    @State private var revealed = false
    @State private var scoreProgress = 0.0
    @State private var revealToken = ""
    private var settled: Bool { workout.settled || !workout.mode.isDuel }
    private var outcome: String {
        if let result = workout.result {
            if result.winner == "Draw" { return L10n.text("Ничья!") }
            guard let winner = result.winner else { return L10n.text("Дуэль завершена") }
            return winner == state.profile?.username ? L10n.text("Победа!") : L10n.text("В следующий раз получится")
        }
        if let history = workout.historyResult {
            let ownFirst = history.player1.userId == state.profile?.id
            let own = ownFirst ? history.player1Score : history.player2Score
            let other = ownFirst ? history.player2Score : history.player1Score
            if own == other { return L10n.text("Ничья!") }
            return own > other ? L10n.text("Победа!") : L10n.text("В следующий раз получится")
        }
        if let opponent = workout.offlineOpponent {
            return OfflineDuelRules.outcome(yourScore: workout.engine.correctCount,
                yourTime: DuelPreparation.elapsed(since: workout.started, now: workout.finishedAt ?? Date()), opponent: opponent)
        }
        return L10n.text("Твои ответы приняты")
    }

    var body: some View {
        let _ = interfaceLanguage
        VStack(spacing: 24) {
            hero
            if settled { score }
            else { waiting }
            if let result = workout.result { rewards(result) }
            if let boost = workout.rewardBoost {
                Label(L10n.text("Дополнительно: +\(boost.goldAwarded) золота · +\(boost.experienceAwarded) опыта"), systemImage: "sparkles")
            }
            if workout.mode.isDuel && workout.historyResult != nil && workout.result == nil {
                Text(L10n.text("Счёт восстановлен из истории. Баланс обновлён с сервера; точная разбивка наград для этой дуэли недоступна."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if workout.offlineOpponent != nil {
                Label(L10n.text("Офлайн-тренировка"), systemImage: "wifi.slash").font(.headline)
                Text(L10n.text("Результат сохранён на устройстве. Золото, опыт и рейтинг за офлайн-игру не начисляются."))
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            if workout.submitting { ProgressView(L10n.text("Отправляем ответы…")) }
            if let error = workout.submissionError {
                Text(error).font(.footnote).foregroundStyle(RushTheme.accent)
                Button(L10n.text("Повторить отправку")) { Task { await state.submitWorkout(workout) } }
                    .buttonStyle(SoftButtonStyle()).disabled(workout.submitting)
            }
            if settled { review }
            Button(settled ? L10n.text("Вернуться в дуэли") : L10n.text("На главный экран — результат сохранится в истории")) {
                state.perform { try await state.closeWorkout(); state.selectedTab = 2 }
            }.buttonStyle(RushButtonStyle()).disabled(state.busy || workout.submitting || (!settled && !workout.submitted))
        }
        .sheet(isPresented: $showEconomy) { NavigationStack { EconomyGuideView() } }
        .onAppear { beginReveal() }
        .onChange(of: outcomeStamp) { _, _ in beginReveal() }
    }

    private var outcomeStamp: String {
        settled ? "\(ownScore):\(rivalScore):\(workout.result?.goldAwarded ?? -1):\(workout.result?.leaguePromoted == true)" : "waiting"
    }

    private var ownFirst: Bool {
        workout.duelContext?.duel.player1.userId == state.profile?.id || workout.historyResult?.player1.userId == state.profile?.id
    }

    private var ownScore: Int {
        workout.result.map { ownFirst ? $0.player1Score : $0.player2Score }
            ?? workout.historyResult.map { ownFirst ? $0.player1Score : $0.player2Score }
            ?? workout.engine.correctCount
    }

    private var rivalScore: Int {
        workout.result.map { ownFirst ? $0.player2Score : $0.player1Score }
            ?? workout.historyResult.map { ownFirst ? $0.player2Score : $0.player1Score }
            ?? workout.offlineOpponent?.score ?? 0
    }

    private func beginReveal() {
        guard settled else {
            revealed = false
            scoreProgress = 0
            revealToken = ""
            return
        }
        guard outcomeStamp != revealToken else { return }
        revealToken = outcomeStamp
        if reduceMotion {
            revealed = true
            scoreProgress = 1
            return
        }
        revealed = false
        scoreProgress = 0
        Task { @MainActor in
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { revealed = true }
            withAnimation(.easeOut(duration: 0.7).delay(0.12)) { scoreProgress = 1 }
        }
    }

    private var hero: some View {
        VStack(spacing: 18) {
            JewelIcon(symbol: settled ? "trophy.fill" : "checkmark.seal.fill", color: RushTheme.gold, size: 110)
                .scaleEffect(reduceMotion || !settled || revealed ? 1 : 0.62)
                .rotationEffect(.degrees(reduceMotion || !settled || revealed ? 0 : -14))
                .opacity(reduceMotion || !settled || revealed ? 1 : 0)
                .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.68), value: revealed)
            Text(settled ? outcome : L10n.text("Ты финишировал!")).font(.system(.largeTitle, design: .rounded, weight: .heavy)).multilineTextAlignment(.center)
                .opacity(reduceMotion || !settled || revealed ? 1 : 0)
                .offset(y: reduceMotion || !settled || revealed ? 0 : 10)
                .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.82).delay(0.05), value: revealed)
            Text(workout.opponent(ownID: state.profile?.id)?.virtualPlayer == true ? L10n.text("ТРЕНИРОВКА С БОТОМ") : workout.duelContext?.friendChallenge == true ? L10n.text("ДУЭЛЬ С ДРУГОМ") : workout.offlineOpponent != nil ? L10n.text("ПРАКТИКА БЕЗ ИНТЕРНЕТА") : L10n.text("РЕЗУЛЬТАТ ДУЭЛИ"))
                .font(.caption.bold()).tracking(2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 12)
    }

    private var score: some View {
        let leftScore = MotionReveal.counted(target: ownScore, progress: scoreProgress)
        let rightScore = MotionReveal.counted(target: rivalScore, progress: scoreProgress)
        let opponent = workout.opponent(ownID: state.profile?.id)
        return RushCard {
            HStack(alignment: .center, spacing: 12) {
                player(name: L10n.text("Ты"), avatar: state.profile?.avatarUrl)
                Text("\(leftScore) : \(rightScore)")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                player(name: opponent?.username ?? workout.offlineOpponent?.name ?? L10n.text("Соперник"), avatar: opponent?.avatarUrl)
            }.frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(ownScore) : \(rivalScore)")
    }

    private func player(name: String, avatar: String?) -> some View {
        VStack(spacing: 10) { AvatarImage(path: avatar, size: 50); Text(name).font(.caption.bold()).lineLimit(2).multilineTextAlignment(.center) }
            .frame(maxWidth: .infinity)
    }

    private var waiting: some View {
        RushCard {
            VStack(spacing: 18) {
                ProgressView()
                Text(L10n.text("Соперник ещё играет")).font(.title3.bold())
                DuelOpponentStatus(workout: workout)
                Text(L10n.text("Мы автоматически получим результат и начисленные сервером награды. Можно пока открыть чат."))
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button(L10n.text("Проверить результат")) {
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
                    Text(L10n.text("Твои награды")).font(.title2.bold())
                    HStack(spacing: 12) {
                        reward(L10n.text("Золото"), value: "+\(result.goldAwarded)", symbol: "star.circle.fill", color: RushTheme.gold)
                            .modifier(ArrivalModifier(index: 0, visible: revealed))
                        reward(L10n.text("Опыт"), value: "+\(result.experienceAwarded)", symbol: "sparkles", color: RushTheme.teal)
                            .modifier(ArrivalModifier(index: 1, visible: revealed))
                        reward(L10n.text("Рейтинг"), value: "\(result.ratingDelta >= 0 ? "+" : "")\(result.ratingDelta)", symbol: "trophy.fill", color: .purple)
                            .modifier(ArrivalModifier(index: 2, visible: revealed))
                    }
                    if result.rewardMultiplierApplied == true { Label(L10n.text("Усилитель наград применён"), systemImage: "bolt.fill").foregroundStyle(RushTheme.gold).font(.subheadline.bold()) }
                    if let streak = result.duelStreakDays, streak > 0 { Label(L10n.text("Серия дуэлей: \(streak)"), systemImage: "flame.fill").font(.subheadline) }
                    if workout.duelContext?.friendChallenge == true {
                        Text(L10n.text("Нерейтинговая игра не расходует искры и не меняет рейтинг. Опыт и серия учитываются сервером.")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            if result.leaguePromoted {
                RushCard {
                    HStack(spacing: 18) {
                        LeagueBadge(id: result.leagueId)
                        VStack(alignment: .leading, spacing: 7) {
                            Text(L10n.text("Новая лига!")).font(.title2.bold())
                            Text(L10n.content(state.economy?.league.name ?? result.leagueId)).font(.headline)
                            Text(L10n.text("Бонус: +\(result.leagueBonusGold ?? 0) золота — включён в награду")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .overlay { ShineSweep().clipShape(RoundedRectangle(cornerRadius: 26)) }
                .modifier(ArrivalModifier(index: 3, visible: revealed))
            }
            if result.levelPromoted == true || result.newLevel > (result.previousLevel ?? result.newLevel) {
                RushCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(L10n.text("Новый уровень: \(result.newLevel)"), systemImage: "star.fill").font(.title2.bold()).foregroundStyle(RushTheme.teal)
                        Text(L10n.text("Бонус: +\(result.levelBonusGold ?? 0) золота — включён в награду")).font(.subheadline)
                        if let old = result.previousMaxRushCharges, let new = result.newMaxRushCharges, new > old {
                            Label(L10n.text("Запас искр вырос: \(old) → \(new)"), systemImage: "bolt.fill").font(.headline)
                        }
                    }
                }
                .overlay { ShineSweep().clipShape(RoundedRectangle(cornerRadius: 26)) }
                .modifier(ArrivalModifier(index: 4, visible: revealed))
            }
            Button(L10n.text("Как начисляются награды?"), systemImage: "info.circle") { showEconomy = true }.font(.footnote)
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
            Text(L10n.text("Разбор ответов")).font(.title2.bold())
            if workout.historyResult?.opponentAnswers?.isEmpty == false {
                Picker(L10n.text("Чьи ответы"), selection: $opponentReview) { Text(L10n.text("Твои")).tag(false); Text(L10n.text("Соперника")).tag(true) }.pickerStyle(.segmented)
            }
            if let items = opponentReview ? workout.historyResult?.opponentAnswers : workout.historyResult?.yourAnswers, !items.isEmpty {
                ForEach(items) { item in
                    AnswerReviewCard(number: item.questionNumber, questionText: item.questionText,
                        submitted: item.submittedAnswer ?? "", correctAnswer: item.correctAnswer ?? "", correct: item.correct)
                }
            } else {
                ForEach(Array(workout.engine.questions.enumerated()), id: \.offset) { index, question in
                    let answer = workout.engine.answers.indices.contains(index) ? workout.engine.answers[index].submittedAnswer : ""
                    AnswerReviewCard(number: index + 1, questionText: question.questionText, submitted: answer,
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

}

import SwiftUI

struct ArenaView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @StateObject private var rules = ChatRulesCoordinator()
    @State private var difficulty = "MEDIUM"
    @State private var stats: DuelStats?
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 20) {
                ResumeWorkoutCard()
                HeroCard(eyebrow: L10n.text("Дуэль онлайн"), title: L10n.text("Твой ход. Твоя победа."), detail: L10n.text("Сразись в английском с реальным соперником. Получай опыт и открывай новые лиги."), image: "arena")
                BalanceBar()
                DifficultyPicker(difficulty: $difficulty).disabled(state.searching)
                Label(L10n.text("Ожидание: примерно \(MatchmakingTiming.fallbackSeconds(state.matchmakingEstimates[difficulty]?.botFallbackSeconds)) с"), systemImage: "clock")
                    .font(.subheadline.bold()).foregroundStyle(.secondary)
                Text(L10n.text("Если игроков нет, автоматически начнётся дуэль с ботом."))
                    .font(.caption).foregroundStyle(.secondary)
                if state.acceptingFriendChallenge != nil {
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            ProgressView(L10n.text("Восстанавливаем дуэль с другом…"))
                            Text(L10n.text("Проверяем, принято ли приглашение. Это защищает от потери дуэли при обрыве связи."))
                                .font(.footnote).foregroundStyle(.secondary)
                            Button(L10n.text("Проверить сейчас")) { Task { await state.refreshSocial() } }.buttonStyle(SoftButtonStyle())
                        }
                    }
                }
                if let challenge = state.pendingFriendChallenge {
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                JewelIcon(symbol: "paperplane.fill", color: RushTheme.teal, size: 40)
                                Text(L10n.text("Вызов другу отправлен")).font(.headline)
                                Spacer()
                                Button { state.perform { try await state.cancelFriendChallenge() } } label: {
                                    Image(systemName: "xmark").font(.headline).padding(12)
                                }.buttonStyle(SoftButtonStyle(color: RushTheme.accent)).disabled(state.busy)
                                    .accessibilityLabel(L10n.text("Отменить вызов другу"))
                            }
                            if let expiry = parseDate(challenge.expiresAt) {
                                Text(L10n.text("Ожидаем ответ до \(expiry.formatted(date: .omitted, time: .shortened))")).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if state.searching {
                    RushCard {
                        VStack(spacing: 16) {
                            SearchRipple()
                            Text(state.startingFallback ? L10n.text("Готовим дуэль…") : L10n.text("Ищем соперника…")).font(.headline)
                            TimelineView(.periodic(from: .now, by: 0.2)) { context in
                                if let deadline = state.searchDeadline {
                                    Text(L10n.text("До дуэли: \(DuelPreparation.remaining(until: deadline, now: context.date)) с"))
                                        .font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
                                }
                            }
                            Text(L10n.text("Поиск продолжается, даже если свернуть приложение. Дуэль начнётся, когда вы вернётесь. Если игроков нет, после таймера стартует бот.")).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            Button(L10n.text("Отменить поиск")) { state.cancelSearch() }.buttonStyle(SoftButtonStyle()).disabled(state.startingFallback)
                        }.frame(maxWidth: .infinity)
                    }
                } else {
                    duelMode(
                        title: L10n.text("Найти соперника"),
                        detail: L10n.text("Живой соперник. Если никого нет, после таймера играет бот на тех же условиях."),
                        stakes: [( "bolt.fill", L10n.text("1 искра")), ("trophy.fill", L10n.text("Меняет рейтинг")), ("star.circle.fill", L10n.text("Золото и опыт"))],
                        symbol: "bolt.shield.fill", color: .orange,
                        disabled: state.busy || state.hasActiveInvitation || state.savedWorkout != nil || (state.economy?.rushCharges == 0 && state.economy?.unlimitedEnergy != true)
                    ) { rules.run { state.perform { try await state.startSearch(difficulty: difficulty) } } }
                    sparkNote
                    duelMode(
                        title: L10n.text("Онлайн-тренировка с ботом"),
                        detail: L10n.text("Бот на общем сервере. Искра для старта не нужна. Опыт, серия и золото начисляет сервер."),
                        stakes: [("bolt.slash.fill", L10n.text("Без искры")), ("flame.fill", L10n.text("Серия и опыт")), ("star.circle.fill", L10n.text("Золото с сервера"))],
                        symbol: "desktopcomputer", color: RushTheme.teal,
                        disabled: state.busy || state.hasActiveInvitation || state.savedWorkout != nil
                    ) { rules.run { state.perform { try await state.startComputerDuel(difficulty: difficulty) } } }
                    duelMode(
                        title: L10n.text("Офлайн-дуэль"),
                        detail: L10n.text("Только на этом устройстве. Искра, рейтинг и золото не меняются."),
                        stakes: [("wifi.slash", L10n.text("Без интернета")), ("bolt.slash.fill", L10n.text("Искра не списывается")), ("star.slash.fill", L10n.text("Без рейтинга и золота"))],
                        symbol: "wifi.slash", color: .purple,
                        disabled: state.busy
                    ) { rules.run { state.perform { try await state.startPractice(difficulty: difficulty, offline: true) } } }
                }
                if let stats {
                    RushCard {
                        HStack {
                            stat(L10n.text("Дуэлей"), value: "\(stats.total)")
                            Spacer()
                            stat(L10n.text("Побед"), value: "\(stats.wins)")
                            Spacer()
                            stat(L10n.text("Винрейт"), value: "\(stats.winRate)%")
                        }
                    }
                }
                HStack(alignment: .top, spacing: 12) {
                    arenaLink(L10n.text("Друзья"), detail: L10n.text("Вызови на дуэль"), symbol: "person.2.fill", color: RushTheme.teal) { FriendsView() }
                    arenaLink(L10n.text("История"), detail: L10n.text("Разбор игр"), symbol: "clock.arrow.circlepath", color: .purple) { HistoryView() }
                }
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Дуэли"))
            .chatRules(rules)
            .task(id: difficulty) { await state.loadMatchmakingEstimate(difficulty: difficulty) }
            .task { await load() }.refreshable { await load() }
    }
    @ViewBuilder private var sparkNote: some View {
        if let economy = state.economy, !economy.unlimitedEnergy, economy.rushCharges == 0 {
            RushCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label(L10n.text("Для рейтинговой дуэли нужна 1 искра."), systemImage: "bolt.fill")
                        .font(.subheadline.bold()).foregroundStyle(RushTheme.accent)
                    if let date = economy.nextRushChargeAt, let next = parseDate(date), next > Date() {
                        HStack(spacing: 4) {
                            Text(L10n.text("Следующая искра через"))
                            Text(next, style: .relative)
                        }.font(.footnote).foregroundStyle(.secondary)
                    }
                    Text(L10n.text("Онлайн-бот и дуэль с другом доступны сразу, искра для них не нужна."))
                        .font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(L10n.text("Пополнить искры")) { state.selectedTab = 0 }.buttonStyle(SoftButtonStyle())
                }
            }
        }
    }
    private func duelMode(title: String, detail: String, stakes: [(String, String)], symbol: String, color: Color, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            RushCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        JewelIcon(symbol: symbol, color: color, size: 48)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title).font(.headline).foregroundStyle(.primary)
                            Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.right").foregroundStyle(color)
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { stakeChips(stakes, color: color) }
                        VStack(alignment: .leading, spacing: 8) { stakeChips(stakes, color: color) }
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel("\(title). \(detail). \(stakes.map(\.1).joined(separator: ", "))")
    }
    private func stakeChips(_ stakes: [(String, String)], color: Color) -> some View {
        ForEach(Array(stakes.enumerated()), id: \.offset) { _, stake in
            Label(stake.1, systemImage: stake.0)
                .font(.caption2.bold()).foregroundStyle(color)
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(color.opacity(0.10), in: Capsule())
        }
    }
    private func arenaLink<Destination: View>(_ title: String, detail: String, symbol: String, color: Color, @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            RushCard {
                VStack(alignment: .leading, spacing: 14) {
                    JewelIcon(symbol: symbol, color: color, size: 44)
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                    Image(systemName: "arrow.right").foregroundStyle(color)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.buttonStyle(.plain)
    }
    private func stat(_ title: String, value: String) -> some View {
        VStack(spacing: 8) { Text(value).font(.title.bold()).foregroundStyle(RushTheme.accent); Text(title).font(.caption).foregroundStyle(.secondary) }
    }
    private func load() async {
        do { stats = try await state.api.call("duels/stats"); try await state.loadProfile() }
        catch { state.error = error.localizedDescription }
    }
}

struct LocalHistoryView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            LazyVStack(spacing: 16) {
                if state.localHistory.isEmpty {
                    EmptyMessage(title: L10n.text("Твоя практика"), symbol: "checkmark.seal", detail: L10n.text("Завершённые тренировки появятся здесь."))
                }
                ForEach(state.localHistory) { result in
                    NavigationLink { sessionDetail(result) } label: { sessionCard(result) }
                        .buttonStyle(.plain)
                }
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Практика на устройстве"))
            .task { do { try state.loadJournal() } catch { state.error = error.localizedDescription } }
    }

    private func sessionCard(_ result: LocalPracticeResult) -> some View {
        let perfect = result.questionCount > 0 && result.correctCount == result.questionCount
        let tint = perfect ? RushTheme.teal : RushTheme.accent
        return RushCard {
            HStack(spacing: 16) {
                VStack(spacing: 0) {
                    Text("\(result.correctCount)").font(.system(.title2, design: .rounded, weight: .heavy))
                    Text("/ \(result.questionCount)").font(.caption2.bold())
                }
                .foregroundStyle(tint)
                .frame(width: 68, height: 68)
                .background(tint.opacity(0.12), in: Circle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.text("Верных ответов: \(result.correctCount) из \(result.questionCount)"))
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.content(result.title)).font(.headline).foregroundStyle(.primary).lineLimit(2)
                    if result.opponent != nil {
                        Label(L10n.text("Офлайн-тренировка"), systemImage: "wifi.slash").font(.caption.bold()).foregroundStyle(.purple)
                    }
                    Text(result.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            }
        }
    }

    private func sessionDetail(_ result: LocalPracticeResult) -> some View {
        let perfect = result.questionCount > 0 && result.correctCount == result.questionCount
        return ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 8) {
                    Text("\(result.correctCount) / \(result.questionCount)")
                        .font(.system(size: 48, weight: .heavy, design: .rounded))
                        .foregroundStyle(perfect ? RushTheme.teal : RushTheme.accent)
                    Text(L10n.content(result.title)).font(.title3.bold()).multilineTextAlignment(.center)
                    Text(result.date.formatted(date: .abbreviated, time: .shortened)).font(.subheadline).foregroundStyle(.secondary)
                    if let opponent = result.opponent {
                        Text(OfflineDuelRules.outcome(yourScore: result.correctCount, yourTime: result.timeSpent, opponent: opponent))
                            .font(.headline).multilineTextAlignment(.center)
                        Text("\(opponent.name): \(opponent.score)").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                ForEach(Array(result.questions.enumerated()), id: \.offset) { index, question in
                    let submitted = result.answers.indices.contains(index) ? result.answers[index].submittedAnswer : ""
                    AnswerReviewCard(number: index + 1, questionText: question.questionText, submitted: submitted,
                        correctAnswer: question.correctAnswers.first ?? "", correct: AnswerEvaluator.matches(question, answer: submitted))
                }
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Результат")).navigationBarTitleDisplayMode(.inline)
    }
}

struct HistoryView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            LazyVStack(spacing: 18) {
                ForEach(state.history) { duel in
                    NavigationLink { DuelHistoryDetail(duel: duel) } label: {
                        RushCard {
                            VStack(spacing: 16) {
                                HStack(alignment: .center, spacing: 10) {
                                    historyPlayer(duel.player1)
                                    VStack(spacing: 6) {
                                        Text("\(duel.player1Score) : \(duel.player2Score)").font(.system(.title, design: .rounded, weight: .heavy)).foregroundStyle(.primary)
                                        Text(L10n.text("ДУЭЛЬ")).font(.caption2.bold()).tracking(2).foregroundStyle(RushTheme.teal)
                                    }
                                    historyPlayer(duel.player2)
                                }
                                HStack {
                                    Label(L10n.text("Результат и ответы"), systemImage: "checklist")
                                    Spacer(); Image(systemName: "arrow.right")
                                }.font(.caption.bold()).foregroundStyle(RushTheme.teal)
                            }
                        }
                    }.buttonStyle(.plain)
                }
                if state.historyHasMore { Button(L10n.text("Загрузить ещё")) { state.perform { try await state.loadHistory(more: true) } }.buttonStyle(SoftButtonStyle()).disabled(state.busy) }
                if state.history.isEmpty { EmptyMessage(title: L10n.text("Первая дуэль впереди"), symbol: "flag.checkered", detail: L10n.text("Здесь будут результаты игр и разбор твоих ответов.")) }
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("История дуэлей"))
            .task { await load() }.refreshable { await load() }
    }
    private func historyPlayer(_ player: DuelPlayer) -> some View {
        VStack(spacing: 8) {
            AvatarImage(path: player.avatarUrl, size: 48)
            Text(player.username).font(.caption.bold()).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity)
    }
    private func load() async { do { try await state.loadHistory() } catch { state.error = error.localizedDescription } }
}

struct DuelHistoryDetail: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let duel: DuelHistory
    @State private var opponentReview = false
    private var answers: [DuelReview] { (opponentReview ? duel.opponentAnswers : duel.yourAnswers) ?? [] }
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 18) {
                RushCard {
                    VStack(spacing: 12) {
                        Text("\(duel.player1Score) : \(duel.player2Score)").font(.system(size: 48, weight: .heavy, design: .rounded))
                        Text("\(duel.player1.username) × \(duel.player2.username)").font(.headline).multilineTextAlignment(.center)
                    }.frame(maxWidth: .infinity)
                }
                HStack {
                    Label(L10n.text("\(duel.player1Time / 1000) с"), systemImage: "timer")
                    Spacer()
                    Label(L10n.text("\(duel.player2Time / 1000) с"), systemImage: "timer")
                }.font(.caption).foregroundStyle(.secondary)
                Picker(L10n.text("Разбор ответов"), selection: $opponentReview) {
                    Text(L10n.text("Твои ответы")).tag(false)
                    Text(L10n.text("Соперник")).tag(true)
                }.pickerStyle(.segmented)
                ForEach(answers) { answer in
                    AnswerReviewCard(number: answer.questionNumber, questionText: answer.questionText,
                        submitted: answer.submittedAnswer ?? "", correctAnswer: answer.correctAnswer ?? "", correct: answer.correct)
                }
                if answers.isEmpty { Text(L10n.text("Для этой дуэли подробный разбор недоступен.")).font(.subheadline).foregroundStyle(.secondary) }
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Разбор дуэли")).navigationBarTitleDisplayMode(.inline)
    }
}

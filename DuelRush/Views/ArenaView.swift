import SwiftUI

struct ArenaView: View {
    @EnvironmentObject private var state: AppState
    @State private var difficulty = "MEDIUM"
    @State private var stats: DuelStats?
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                ResumeWorkoutCard()
                HeroCard(eyebrow: "Дуэль онлайн", title: "Твой ход. Твоя победа.", detail: "Сразись в английском с реальным соперником. Получай опыт и открывай новые лиги.", image: "arena")
                BalanceBar()
                DifficultyPicker(difficulty: $difficulty).disabled(state.searching)
                if state.acceptingFriendChallenge != nil {
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            ProgressView("Восстанавливаем дуэль с другом…")
                            Text("Проверяем, принято ли приглашение. Это защищает от потери дуэли при обрыве связи.")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("Проверить сейчас") { Task { await state.refreshSocial() } }.buttonStyle(SoftButtonStyle())
                        }
                    }
                }
                if let challenge = state.pendingFriendChallenge {
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                JewelIcon(symbol: "paperplane.fill", color: RushTheme.teal, size: 40)
                                Text("Вызов другу отправлен").font(.headline)
                                Spacer()
                                Button { state.perform { try await state.cancelFriendChallenge() } } label: {
                                    Image(systemName: "xmark").font(.headline).padding(12)
                                }.buttonStyle(SoftButtonStyle(color: RushTheme.accent)).disabled(state.busy)
                                    .accessibilityLabel("Отменить вызов другу")
                            }
                            if let expiry = parseDate(challenge.expiresAt) {
                                Text("Ожидаем ответ до \(expiry.formatted(date: .omitted, time: .shortened))").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if state.searching {
                    RushCard {
                        VStack(spacing: 16) {
                            ProgressView("Ищем соперника…")
                            Text("Оставайтесь на этом экране. Как только соперник найдётся, начнётся дуэль.").font(.footnote).foregroundStyle(.secondary)
                            Button("Отменить поиск") { state.cancelSearch() }.buttonStyle(SoftButtonStyle())
                        }.frame(maxWidth: .infinity)
                    }
                } else {
                    Button {
                        state.perform { try await state.startSearch(difficulty: difficulty) }
                    } label: {
                        HStack(spacing: 16) {
                            JewelIcon(symbol: "bolt.shield.fill", color: .orange, size: 48)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Найти соперника").font(.headline)
                                Text("Рейтинговая дуэль · 1 искра").font(.caption)
                            }
                            Spacer()
                            Image(systemName: "arrow.right")
                        }.padding(.horizontal, 8)
                    }.buttonStyle(RushButtonStyle())
                        .disabled(state.busy || state.hasActiveInvitation || state.savedWorkout != nil || (state.economy?.rushCharges == 0 && state.economy?.unlimitedEnergy != true))
                    Button { state.perform { try await state.startPractice(difficulty: difficulty, offline: true) } } label: {
                        FeatureTile(title: "Офлайн-дуэль", detail: "Тренируйся с виртуальным соперником без интернета", symbol: "wifi.slash", color: .purple)
                    }.buttonStyle(.plain).disabled(state.busy)
                    Button { state.perform { try await state.startComputerDuel(difficulty: difficulty) } } label: {
                        FeatureTile(title: "Онлайн-тренировка с ботом", detail: "Опыт, серия и результат на общем сервере", symbol: "desktopcomputer", color: RushTheme.teal)
                    }.buttonStyle(.plain).disabled(state.busy || state.hasActiveInvitation || state.savedWorkout != nil)
                }
                if let stats {
                    RushCard {
                        HStack {
                            stat("Дуэлей", value: "\(stats.total)")
                            Spacer()
                            stat("Побед", value: "\(stats.wins)")
                            Spacer()
                            stat("Винрейт", value: "\(stats.winRate)%")
                        }
                    }
                }
                HStack(alignment: .top, spacing: 12) {
                    arenaLink("Друзья", detail: "Вызови на дуэль", symbol: "person.2.fill", color: RushTheme.teal) { FriendsView() }
                    arenaLink("История", detail: "Разбор игр", symbol: "clock.arrow.circlepath", color: .purple) { HistoryView() }
                }
                NavigationLink { LocalHistoryView() } label: {
                    FeatureTile(title: "Твоя практика", detail: "Завершённые упражнения на устройстве", symbol: "checkmark.seal.fill", color: RushTheme.gold)
                }.buttonStyle(.plain)
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Дуэли")
            .task { await load() }.refreshable { await load() }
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
    @EnvironmentObject private var state: AppState
    var body: some View {
        List {
            ForEach(state.localHistory) { result in
                NavigationLink {
                    List {
                        Section("Результат") {
                            Text("\(result.correctCount) / \(result.questionCount)")
                            if let opponent = result.opponent {
                                Text(OfflineDuelRules.outcome(yourScore: result.correctCount, yourTime: result.timeSpent, opponent: opponent))
                                Text("\(opponent.name): \(opponent.score)")
                            }
                        }
                        Section("Разбор") {
                            ForEach(Array(result.questions.enumerated()), id: \.offset) { index, question in
                                let submitted = result.answers.indices.contains(index) ? result.answers[index].submittedAnswer : ""
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(question.questionText).font(.headline)
                                    Text("Ваш ответ: \(submitted.isEmpty ? "—" : submitted)")
                                    Text("Верно: \(question.correctAnswers.first ?? "")").foregroundStyle(.secondary)
                                }.padding(.vertical, 6)
                            }
                        }
                    }.navigationTitle(result.title)
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(result.title).font(.headline)
                        Text("\(result.correctCount) / \(result.questionCount)").foregroundStyle(RushTheme.accent)
                        Text(result.date, style: .date).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if state.localHistory.isEmpty { Text("Завершённые тренировки появятся здесь.").foregroundStyle(.secondary) }
        }.navigationTitle("Практика на устройстве")
            .task { do { try state.loadJournal() } catch { state.error = error.localizedDescription } }
    }
}

struct HistoryView: View {
    @EnvironmentObject private var state: AppState
    var body: some View {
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
                                        Text("ДУЭЛЬ").font(.caption2.bold()).tracking(2).foregroundStyle(RushTheme.teal)
                                    }
                                    historyPlayer(duel.player2)
                                }
                                HStack {
                                    Label("Результат и ответы", systemImage: "checklist")
                                    Spacer(); Image(systemName: "arrow.right")
                                }.font(.caption.bold()).foregroundStyle(RushTheme.teal)
                            }
                        }
                    }.buttonStyle(.plain)
                }
                if state.historyHasMore { Button("Загрузить ещё") { state.perform { try await state.loadHistory(more: true) } }.buttonStyle(SoftButtonStyle()).disabled(state.busy) }
                if state.history.isEmpty { EmptyMessage(title: "Первая дуэль впереди", symbol: "flag.checkered", detail: "Здесь будут результаты игр и разбор твоих ответов.") }
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("История дуэлей")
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
    let duel: DuelHistory
    @State private var opponentReview = false
    private var answers: [DuelReview] { (opponentReview ? duel.opponentAnswers : duel.yourAnswers) ?? [] }
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                RushCard {
                    VStack(spacing: 12) {
                        Text("\(duel.player1Score) : \(duel.player2Score)").font(.system(size: 48, weight: .heavy, design: .rounded))
                        Text("\(duel.player1.username) × \(duel.player2.username)").font(.headline).multilineTextAlignment(.center)
                    }.frame(maxWidth: .infinity)
                }
                HStack {
                    Label("\(duel.player1Time / 1000) с", systemImage: "timer")
                    Spacer()
                    Label("\(duel.player2Time / 1000) с", systemImage: "timer")
                }.font(.caption).foregroundStyle(.secondary)
                Picker("Разбор ответов", selection: $opponentReview) {
                    Text("Твои ответы").tag(false)
                    Text("Соперник").tag(true)
                }.pickerStyle(.segmented)
                ForEach(answers) { answer in
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .top, spacing: 12) {
                                JewelIcon(symbol: answer.correct ? "checkmark" : "xmark", color: answer.correct ? RushTheme.teal : RushTheme.accent, size: 36)
                                Text(answer.questionText).font(.headline)
                            }
                            Text("Ответ: \(answer.submittedAnswer ?? "—")").font(.subheadline)
                            if !answer.correct { Text("Верно: \(answer.correctAnswer ?? "—")").font(.subheadline.bold()).foregroundStyle(RushTheme.teal) }
                        }
                    }
                }
                if answers.isEmpty { Text("Для этой дуэли подробный разбор недоступен.").font(.subheadline).foregroundStyle(.secondary) }
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Разбор дуэли").navigationBarTitleDisplayMode(.inline)
    }
}

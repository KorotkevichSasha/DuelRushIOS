import Combine
import SwiftUI

struct WorkoutView: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject var workout: Workout
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var speech = SpeechController()
    @State private var answer = ""
    @State private var feedbackReady = false
    @State private var confirmExit = false
    @State private var showChat = false
    @State private var countdown = 0
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            workoutPage
        }.interactiveDismissDisabled()
            .onAppear { resetInput(); countdown = DuelPreparation.remaining(until: workout.preparationUntil); checkTime(); configureChat() }
            .sheet(isPresented: $showChat) { DuelChatView(workout: workout, chat: workout.chat) }
            .task(id: workout.preparationUntil) {
                guard let until = workout.preparationUntil else { return }
                while !Task.isCancelled {
                    countdown = DuelPreparation.remaining(until: until)
                    if countdown == 0 { return }
                    do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                }
            }
            .onChange(of: workout.engine.index) { _, _ in resetInput() }
            .onChange(of: workout.engine.answers.count) { _, _ in
                Task { await state.saveDuelProgress(workout) }
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { workout.chat.stop(); return }
                configureChat()
                while !Task.isCancelled {
                    guard state.workout?.id == workout.id else { return }
                    if workout.mode.isDuel && !workout.settled && !workout.preparing {
                        await state.saveDuelProgress(workout)
                        await state.refreshOpponent(workout)
                        // Recover an early opponent forfeit even while our question is still open.
                        do { try await state.recoverDuelResult(workout) } catch { }
                    }
                    do { try await Task.sleep(for: .seconds(3)) } catch { return }
                }
            }
            .task(id: workout.engine.finished) {
                guard workout.engine.finished else { return }
                await state.submitWorkout(workout)
            }
            .onReceive(timer) { _ in countdown = DuelPreparation.remaining(until: workout.preparationUntil); checkTime() }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { speech.stop(); workout.chat.stop(); state.persistWorkout(workout) }
                else {
                    checkTime()
                    if workout.mode.isDuel {
                        Task {
                            do { try await state.connectSocket(); try await state.recoverDuelResult(workout) }
                            catch { workout.submissionError = error.localizedDescription }
                        }
                    }
                }
            }
            .onDisappear { speech.stop(); workout.chat.stop() }
            .onChange(of: workout.settled) { _, settled in
                if settled { workout.chat.stop(); InteractionFeedback.play(.reward) }
            }
    }

    private var workoutPage: some View {
    ScrollView {
        VStack(spacing: 24) {
            if workout.engine.finished {
                if workout.mode.isCompetitive { DuelOutcomeView(workout: workout) }
                else { results }
            }
            else if countdown > 0 { preparation }
            else if let question = workout.engine.current {
                let questionIndex = workout.engine.index
                ProgressView(value: Double(workout.engine.index), total: Double(workout.engine.questions.count)).tint(RushTheme.accent)
                HStack {
                    Text("Вопрос \(workout.engine.index + 1) из \(workout.engine.questions.count)")
                    Spacer()
                    if let deadline = workout.deadline {
                        Text(deadline, style: .timer).monospacedDigit().foregroundStyle(.orange)
                    }
                }.font(.subheadline.bold())
                if workout.mode.isDuel { DuelOpponentStatus(workout: workout) }
                RushCard {
                    VStack(alignment: .leading, spacing: 24) {
                        Text(question.type == "AUDIO_RECOGNITION" ? "Прослушайте и напишите фразу" : QuestionPresentation.prompt(question).text).font(.title2.bold())
                        WorkoutAnswerInput(question: question, answer: Binding(
                            get: { answer },
                            set: { value in
                                guard state.workout?.id == workout.id, workout.engine.index == questionIndex, !workout.engine.checked, !workout.engine.finished else { return }
                                answer = value
                            }), checked: workout.engine.checked, speech: speech)
                            .id(workout.engine.index)
                        if workout.engine.checked { answerFeedback(question) }
                    }
                }
                Button(workout.engine.checked ? (workout.engine.index + 1 == workout.engine.questions.count ? "Посмотреть результат" : "Следующий вопрос") : "Проверить ответ") {
                    guard state.workout?.id == workout.id, workout.engine.index == questionIndex, !workout.engine.finished, !workout.preparing else { return }
                    if let deadline = workout.deadline, Date() >= deadline { checkTime(); return }
                    speech.stop()
                    if workout.engine.checked {
                        guard feedbackReady else { return }
                        answer = ""; feedbackReady = false
                        workout.engine.advance()
                    } else {
                        feedbackReady = false
                        workout.engine.check(answer)
                        InteractionFeedback.play(workout.engine.lastCorrect ? .correct : .incorrect)
                    }
                    state.persistWorkout(workout)
                }.buttonStyle(RushButtonStyle())
                    .disabled(workout.engine.checked ? !feedbackReady : answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .task(id: workout.engine.checked) {
                        guard workout.engine.checked, !workout.engine.finished else { return }
                        do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                        guard workout.engine.index == questionIndex, workout.engine.checked, !workout.engine.finished else { return }
                        feedbackReady = true
                    }
            }
        }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
    }.background(RushTheme.background).navigationTitle(workout.title).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarLeading) {
            Button("Закрыть") { confirmExit = true }.disabled(workout.submitting || state.busy)
        }
            if workout.mode.isCompetitive {
                ToolbarItem(placement: .topBarTrailing) {
                    DuelChatButton(chat: workout.chat) { showChat = true }.disabled(workout.preparing)
                }
            }
        }
        .confirmationDialog(workout.mode.isDuel && !workout.submitted && workout.result == nil ? "Выход засчитается как поражение. Выйти?" : "Закрыть упражнение?", isPresented: $confirmExit, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) { state.perform { try await state.closeWorkout() } }
        }
    }

    private var preparation: some View {
        VStack(spacing: 28) {
            Text("ГОТОВЫ К ДУЭЛИ?").font(.caption.bold()).tracking(3).foregroundStyle(RushTheme.teal)
            Text("\(countdown)").font(.system(size: 110, weight: .heavy, design: .rounded))
                .foregroundStyle(RushTheme.accent).contentTransition(.numericText())
                .frame(width: 190, height: 190).background(RushTheme.accent.opacity(0.08), in: Circle())
            Text(workout.opponent(ownID: state.profile?.id)?.username ?? "Соперник готов").font(.title2.bold())
            Text("Приготовься! Таймер начнётся после отсчёта.").foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(.vertical, 50)
    }

    private func configureChat() {
        guard workout.mode.isCompetitive, let ownID = state.profile?.id else { return }
        let duelID: String
        if case .duel(let id) = workout.mode { duelID = id } else { duelID = workout.id.uuidString }
        workout.chat.configure(duelID: duelID, ownID: ownID,
            local: !workout.mode.isDuel || workout.opponent(ownID: ownID)?.virtualPlayer == true)
        if !workout.settled { workout.chat.start(api: state.api) }
    }

    private func answerFeedback(_ question: Question) -> some View {
        let correct = workout.engine.lastCorrect
        return VStack(alignment: .leading, spacing: 10) {
            Label(correct ? "Верно! Отличная работа" : "Пока неверно — запомни ответ",
                  systemImage: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.headline)
            if !correct {
                Text(question.correctAnswers.first ?? "").font(.title3.bold())
            }
            Text("Нажми кнопку ниже, когда будешь готов продолжить.")
                .font(.footnote).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .foregroundStyle(correct ? Color.green : Color.red)
            .background((correct ? Color.green : Color.red).opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder((correct ? Color.green : Color.red).opacity(0.3)))
            .accessibilityElement(children: .combine)
    }

    private var results: some View {
        VStack(spacing: 24) {
            Image(systemName: workout.mode.isDuel ? "trophy.fill" : "checkmark.seal.fill").font(.system(size: 80)).foregroundStyle(RushTheme.gold)
            if !workout.mode.isDuel {
                Text("\(workout.engine.correctCount) / \(workout.engine.questions.count)").font(.system(size: 48, weight: .heavy, design: .rounded))
            }
            if let result = workout.result {
                Text(result.winner == "Draw" ? "Ничья" : result.winner == state.profile?.username ? "Победа!" : "В этот раз победил соперник").font(.title2.bold())
                Text("\(result.player1Score) : \(result.player2Score)").font(.title)
                Text("+\(result.goldAwarded) золота · \(result.ratingDelta >= 0 ? "+" : "")\(result.ratingDelta) рейтинга · +\(result.experienceAwarded) опыта")
            } else if let reward = workout.reward { Text(reward).multilineTextAlignment(.center) }
            if let historical = workout.historyResult, workout.result == nil {
                Text("\(historical.player1.username) \(historical.player1Score) : \(historical.player2Score) \(historical.player2.username)").font(.title3.bold())
                Text("Результат подтверждён сервером").font(.caption).foregroundStyle(.secondary)
            }
            if let opponent = workout.offlineOpponent {
                let elapsed = max(0, Int((workout.finishedAt ?? Date()).timeIntervalSince(workout.started) * 1000))
                Text(OfflineDuelRules.outcome(yourScore: workout.engine.correctCount, yourTime: elapsed, opponent: opponent)).font(.title2.bold())
                Text("Вы \(workout.engine.correctCount) : \(opponent.score) \(opponent.name)").font(.title3)
                Text("Офлайн-дуэль сохраняется на устройстве. Рейтинг и золото не начисляются.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            if workout.submitting { ProgressView("Сохраняем результат…") }
            if let error = workout.submissionError {
                Text(error).foregroundStyle(.red)
                Button("Повторить сохранение") { Task { await state.submitWorkout(workout) } }.buttonStyle(RushButtonStyle())
            }
            if let review = workout.historyResult?.yourAnswers {
                ForEach(review.filter { !$0.correct }) { item in
                    RushCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(item.questionText).font(.headline)
                            Text("Ваш ответ: \(item.submittedAnswer ?? "—")").foregroundStyle(.secondary)
                            Text("Верно: \(item.correctAnswer ?? "—")").foregroundStyle(.green)
                        }
                    }
                }
            } else if !workout.mode.isDuel || workout.result != nil || workout.historyResult != nil {
                ForEach(Array(workout.engine.questions.enumerated()), id: \.offset) { index, question in
                    let submitted = workout.engine.answers.indices.contains(index) ? workout.engine.answers[index].submittedAnswer : ""
                    if !AnswerEvaluator.matches(question, answer: submitted) {
                        RushCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(question.questionText).font(.headline)
                                Text("Ваш ответ: \(submitted.isEmpty ? "—" : submitted)").foregroundStyle(.secondary)
                                Text("Верно: \(question.correctAnswers.first ?? "")").foregroundStyle(.green)
                            }
                        }
                    }
                }
            }
            Button("Готово") { confirmExit = true }.buttonStyle(RushButtonStyle()).disabled(workout.submitting || state.busy)
        }
    }
    private func resetInput() {
        answer = workout.engine.checked ? (workout.engine.answers.last?.submittedAnswer ?? "") : ""
        feedbackReady = workout.engine.checked
    }
    private func checkTime() {
        guard let deadline = workout.deadline, Date() >= deadline, !workout.engine.finished else { return }
        speech.stop()
        workout.engine.finishOnTimeout()
        state.persistWorkout(workout)
    }
}

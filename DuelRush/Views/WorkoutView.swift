import Combine
import SwiftUI

struct WorkoutView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @ObservedObject var workout: Workout
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var speech = SpeechController()
    @State private var answer = ""
    @State private var feedbackReady = false
    @State private var confirmExit = false
    @State private var showChat = false
    @State private var countdown = 0
    @State private var attempt = 0
    @State private var summaryProgress = 0.0
    @State private var countdownPulse = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        let _ = interfaceLanguage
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
                    Text(L10n.text("Вопрос \(workout.engine.index + 1) из \(workout.engine.questions.count)"))
                    Spacer()
                    if let deadline = workout.deadline {
                        Text(deadline, style: .timer).monospacedDigit().foregroundStyle(.orange)
                    }
                }.font(.subheadline.bold())
                if workout.mode.isDuel { DuelOpponentStatus(workout: workout) }
                RushCard {
                    VStack(alignment: .leading, spacing: 24) {
                        Text(question.type == "AUDIO_RECOGNITION" ? L10n.text("Прослушайте и напишите фразу") : QuestionPresentation.prompt(question).text).font(.title2.bold())
                        WorkoutAnswerInput(question: question, answer: Binding(
                            get: { answer },
                            set: { value in
                                guard state.workout?.id == workout.id, workout.engine.index == questionIndex, !workout.engine.checked, !workout.engine.finished else { return }
                                answer = value
                            }), checked: workout.engine.checked, speech: speech)
                            .id("\(attempt)-\(questionIndex)")
                        if workout.engine.checked {
                            answerFeedback(question)
                                .transition(.scale(scale: 0.94).combined(with: .opacity))
                        }
                    }
                    .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: workout.engine.checked)
                }
                .id(questionIndex)
                .modifier(AnswerNudge(correct: workout.engine.lastCorrect, checked: workout.engine.checked))
                .transition(reduceMotion ? .identity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
            }
        }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: workout.engine.index)
    }
    .safeAreaInset(edge: .bottom, spacing: 0) { checkButtonBar }
    .task(id: "\(workout.engine.index)-\(workout.engine.checked)") {
        let questionIndex = workout.engine.index
        guard workout.engine.checked, !workout.engine.finished else { return }
        do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
        guard workout.engine.index == questionIndex, workout.engine.checked, !workout.engine.finished else { return }
        feedbackReady = true
    }
    .background(RushTheme.background).navigationTitle(L10n.content(workout.title)).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarLeading) {
            Button(L10n.text("Закрыть")) { requestClose() }.disabled(workout.submitting || state.busy)
        }
            if workout.mode.isCompetitive {
                ToolbarItem(placement: .topBarTrailing) {
                    DuelChatButton(chat: workout.chat) { showChat = true }.disabled(workout.preparing)
                }
            }
        }
        .alert(workout.mode.isDuel && !workout.submitted && workout.result == nil ? L10n.text("Выход засчитается как поражение") : L10n.text("Закрыть упражнение?"), isPresented: $confirmExit) {
            Button(L10n.text("Остаться"), role: .cancel) {}
            Button(L10n.text("Выйти"), role: .destructive) { state.perform { try await state.closeWorkout() } }
        } message: {
            Text(workout.mode.isDuel && !workout.submitted && workout.result == nil ? L10n.text("Незавершённая дуэль будет проиграна.") : L10n.text("Текущий вопрос не будет засчитан."))
        }
    }

    private var preparation: some View {
        VStack(spacing: 28) {
            Text(L10n.text("ГОТОВЫ К ДУЭЛИ?")).font(.caption.bold()).tracking(3).foregroundStyle(RushTheme.teal)
            ZStack {
                Circle()
                    .stroke(RushTheme.accent.opacity(countdownPulse ? 0 : 0.28), lineWidth: 3)
                    .frame(width: 190, height: 190)
                    .scaleEffect(reduceMotion || countdownPulse ? 1.18 : 0.92)
                Text("\(countdown)").font(.system(size: 110, weight: .heavy, design: .rounded))
                    .foregroundStyle(RushTheme.accent).contentTransition(.numericText())
                    .scaleEffect(reduceMotion || countdownPulse ? 1 : 0.82)
                    .frame(width: 190, height: 190).background(RushTheme.accent.opacity(0.08), in: Circle())
            }
            .onAppear { pulseCountdown() }
            .onChange(of: countdown) { _, _ in pulseCountdown() }
            Text(workout.opponent(ownID: state.profile?.id)?.username ?? L10n.text("Соперник готов")).font(.title2.bold())
            if workout.opponent(ownID: state.profile?.id)?.virtualPlayer == true {
                Label(L10n.text("Бот"), systemImage: "desktopcomputer").foregroundStyle(RushTheme.teal)
            }
            Text(L10n.text("Приготовься! Таймер начнётся после отсчёта.")).foregroundStyle(.secondary).multilineTextAlignment(.center)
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

    private func pulseCountdown() {
        guard countdown > 0, !reduceMotion else {
            countdownPulse = true
            return
        }
        countdownPulse = false
        Task { @MainActor in
            withAnimation(.spring(response: 0.34, dampingFraction: 0.55)) { countdownPulse = true }
        }
    }

    private func playSummary() {
        if reduceMotion {
            summaryProgress = 1
            return
        }
        summaryProgress = 0
        Task { @MainActor in
            withAnimation(.easeOut(duration: 0.7)) { summaryProgress = 1 }
        }
    }

    private func answerFeedback(_ question: Question) -> some View {
        let correct = workout.engine.lastCorrect
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .symbolEffect(.bounce, value: workout.engine.checked)
                Text(correct ? L10n.text("Верно! Отличная работа") : L10n.text("Пока неверно — запомни ответ"))
            }
            .font(.headline)
            if !correct {
                Text(question.correctAnswers.first ?? "").font(.title3.bold())
            }
            Text(L10n.text("Нажми кнопку ниже, когда будешь готов продолжить."))
                .font(.footnote).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .foregroundStyle(correct ? Color.green : Color.red)
            .background((correct ? Color.green : Color.red).opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder((correct ? Color.green : Color.red).opacity(0.3)))
            .accessibilityElement(children: .combine)
    }

    private var results: some View {
        VStack(spacing: 22) {
            practiceSummary
            if let result = workout.result {
                Text(result.winner == "Draw" ? L10n.text("Ничья") : result.winner == state.profile?.username ? L10n.text("Победа!") : L10n.text("В этот раз победил соперник")).font(.title2.bold())
                Text("\(result.player1Score) : \(result.player2Score)").font(.title)
                Text(L10n.text("+\(result.goldAwarded) золота · \(result.ratingDelta >= 0 ? "+" : "")\(result.ratingDelta) рейтинга · +\(result.experienceAwarded) опыта"))
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            if let historical = workout.historyResult, workout.result == nil {
                Text("\(historical.player1.username) \(historical.player1Score) : \(historical.player2Score) \(historical.player2.username)").font(.title3.bold())
                Text(L10n.text("Результат подтверждён сервером")).font(.caption).foregroundStyle(.secondary)
            }
            if let opponent = workout.offlineOpponent {
                let elapsed = max(0, Int((workout.finishedAt ?? Date()).timeIntervalSince(workout.started) * 1000))
                Text(OfflineDuelRules.outcome(yourScore: workout.engine.correctCount, yourTime: elapsed, opponent: opponent)).font(.title2.bold())
                Text(L10n.text("Вы \(workout.engine.correctCount) : \(opponent.score) \(opponent.name)")).font(.title3)
                Text(L10n.text("Офлайн-дуэль сохраняется на устройстве. Рейтинг и золото не начисляются.")).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            if workout.submitting { ProgressView(L10n.text("Сохраняем результат…")) }
            if let error = workout.submissionError {
                Text(error).foregroundStyle(RushTheme.accent).multilineTextAlignment(.center)
                Button(L10n.text("Повторить сохранение")) { Task { await state.submitWorkout(workout) } }.buttonStyle(RushButtonStyle())
            }
            if !missedAnswers.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L10n.text("Что поправить"))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                    ForEach(missedAnswers) { item in missedCard(item) }
                }
            }
            if !lessonMisses.isEmpty {
                Button(lessonMisses.count == 1 ? L10n.text("Повторить ошибку") : L10n.text("Повторить только ошибки")) { retryMissed() }
                    .buttonStyle(RushButtonStyle())
                    .disabled(workout.submitting || state.busy)
            }
            if lessonMisses.isEmpty {
                Button(L10n.text("Готово")) { requestClose() }.buttonStyle(RushButtonStyle()).disabled(workout.submitting || state.busy)
            } else {
                Button { requestClose() } label: { Text(L10n.text("Готово")).frame(maxWidth: .infinity) }
                    .buttonStyle(SoftButtonStyle()).disabled(workout.submitting || state.busy)
            }
        }
    }

    @ViewBuilder private var checkButtonBar: some View {
        if workout.engine.current != nil, !workout.engine.finished, countdown == 0 {
            Button(workout.engine.checked ? (workout.engine.index + 1 == workout.engine.questions.count ? L10n.text("Посмотреть результат") : L10n.text("Следующий вопрос")) : L10n.text("Проверить ответ")) {
                handleCheck()
            }
            .buttonStyle(RushButtonStyle())
            .disabled(workout.engine.checked ? !feedbackReady : answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
            .background(RushTheme.background.ignoresSafeArea(edges: .bottom))
        }
    }

    private func handleCheck() {
        let questionIndex = workout.engine.index
        guard state.workout?.id == workout.id, workout.engine.index == questionIndex, !workout.engine.finished, !workout.preparing else { return }
        if let deadline = workout.deadline, Date() >= deadline { checkTime(); return }
        speech.stop()
        if workout.engine.checked {
            guard feedbackReady else { return }
            answer = ""; feedbackReady = false
            if reduceMotion { workout.engine.advance() }
            else { withAnimation(.easeInOut(duration: 0.28)) { workout.engine.advance() } }
        } else {
            feedbackReady = false
            workout.engine.check(answer)
            InteractionFeedback.play(workout.engine.lastCorrect ? .correct : .incorrect)
        }
        state.persistWorkout(workout)
    }

    private var lessonMisses: [Question] {
        guard case .lesson = workout.mode, workout.engine.finished else { return [] }
        return workout.engine.questions.enumerated().compactMap { index, question in
            let submitted = workout.engine.answers.indices.contains(index) ? workout.engine.answers[index].submittedAnswer : ""
            return AnswerEvaluator.matches(question, answer: submitted) ? nil : question
        }
    }

    private func retryMissed() {
        let questions = lessonMisses
        guard !questions.isEmpty else { return }
        speech.stop()
        workout.engine = QuizEngine(questions: questions)
        workout.submitted = false
        workout.reward = nil
        workout.submissionError = nil
        workout.finishedAt = nil
        answer = ""
        feedbackReady = false
        attempt += 1
        state.persistWorkout(workout)
    }

    private var practiceSummary: some View {
        let total = workout.engine.questions.count
        let correct = workout.engine.correctCount
        let perfect = total > 0 && correct == total
        let progress = total == 0 ? 0 : Double(correct) / Double(total)
        let title = summaryTitle(correct: correct, total: total, perfect: perfect)
        let shown = MotionReveal.counted(target: correct, progress: summaryProgress)
        return VStack(spacing: 16) {
            ZStack {
                Circle().stroke(.primary.opacity(0.08), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: progress * summaryProgress)
                    .stroke(LinearGradient(colors: perfect ? [RushTheme.teal, RushTheme.teal.opacity(0.65)] : [RushTheme.accent, .orange], startPoint: .top, endPoint: .bottomTrailing), style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text("\(shown)").font(.system(size: 40, weight: .heavy, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                    Text(L10n.text("из \(total)")).font(.caption.bold()).foregroundStyle(.secondary)
                }
            }
            .frame(width: 148, height: 148)
            .scaleEffect(reduceMotion || summaryProgress > 0 ? 1 : 0.86)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.text("Верных ответов: \(correct) из \(total)"))
            .onAppear { playSummary() }
            Text(title).font(.system(.title, design: .rounded, weight: .heavy)).multilineTextAlignment(.center)
            if let reward = workout.reward {
                Text(reward)
                    .font(reward.hasPrefix("+") ? .headline : .subheadline)
                    .foregroundStyle(reward.hasPrefix("+") ? RushTheme.gold : .secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.frame(maxWidth: .infinity).padding(.top, 4)
    }

    private struct MissedAnswer: Identifiable {
        let id: String
        let questionText: String
        let hint: String?
        let submitted: String
        let correct: String
    }

    private var missedAnswers: [MissedAnswer] {
        if let review = workout.historyResult?.yourAnswers {
            return review.filter { !$0.correct }.map { item in
                let prompt = presented(item.questionText, correct: item.correctAnswer ?? "")
                return MissedAnswer(id: "\(item.questionNumber)", questionText: prompt.text, hint: prompt.hint, submitted: item.submittedAnswer ?? "", correct: item.correctAnswer ?? "")
            }
        }
        guard !workout.mode.isDuel || workout.result != nil || workout.historyResult != nil else { return [] }
        return workout.engine.questions.enumerated().compactMap { index, question in
            let submitted = workout.engine.answers.indices.contains(index) ? workout.engine.answers[index].submittedAnswer : ""
            guard !AnswerEvaluator.matches(question, answer: submitted) else { return nil }
            let prompt = QuestionPresentation.prompt(question)
            return MissedAnswer(id: question.id, questionText: prompt.text, hint: prompt.hint, submitted: submitted, correct: question.correctAnswers.first ?? "")
        }
    }

    private func presented(_ text: String, correct: String) -> (text: String, hint: String?) {
        QuestionPresentation.prompt(Question(id: "review", difficulty: "", type: "", questionText: text, options: [], correctAnswers: correct.isEmpty ? [] : [correct], audioUrl: nil))
    }

    private func missedCard(_ item: MissedAnswer) -> some View {
        RushCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(blankStyled(item.questionText))
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if let hint = item.hint, !hint.isEmpty {
                    Text(L10n.text("Подсказка · \(hint)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: 8) {
                    answerLine(L10n.text("Ваш ответ"), item.submitted.isEmpty ? "—" : item.submitted, RushTheme.accent)
                    answerLine(L10n.text("Верно"), item.correct.isEmpty ? "—" : item.correct, RushTheme.teal)
                }
            }
        }
    }

    private func blankStyled(_ text: String) -> AttributedString {
        var styled = AttributedString(text)
        if let range = styled.range(of: "___") {
            styled[range].foregroundColor = RushTheme.accent
        }
        return styled
    }

    private func answerLine(_ title: String, _ value: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(.caption.bold()).foregroundStyle(color).frame(width: 78, alignment: .leading)
            Text(value).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func summaryTitle(correct: Int, total: Int, perfect: Bool) -> String {
        if perfect { return L10n.text("Всё верно") }
        if correct == 0 { return L10n.text("Пока без верных ответов") }
        if total > 0, correct * 5 >= total * 4 { return L10n.text("Почти получилось") }
        return L10n.text("Есть что повторить")
    }

    private func requestClose() {
        if workout.engine.finished {
            state.perform { try await state.closeWorkout() }
        } else {
            confirmExit = true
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

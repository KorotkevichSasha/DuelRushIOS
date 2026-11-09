import SwiftUI

struct ListeningView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var speech = SpeechController()
    @State private var question: AudioQuestion?
    @State private var answer = ""
    @State private var speed = 1.0
    @State private var checked: Int?
    @State private var replaying = false
    private let passMark = 60

    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 24) {
                JewelIcon(symbol: "headphones", color: .purple, size: 100).padding(.vertical, 12)
                Text(replaying ? L10n.text("Повторяем нерасслышанное") : L10n.text("Слушай и повторяй")).font(.title.bold()).multilineTextAlignment(.center)
                Text(L10n.text("Прослушайте фразу, затем произнесите её или напишите услышанное.")).multilineTextAlignment(.center).foregroundStyle(.secondary)
                RushCard {
                    VStack(spacing: 20) {
                        Button(L10n.text("Прослушать фразу"), systemImage: "speaker.wave.2.fill") {
                            if let question { speech.speak(question.questionText, audioURL: question.audioUrl, speed: speed) }
                        }.buttonStyle(RushButtonStyle()).disabled(question == nil || speech.recording)
                        HStack { Text(L10n.text("Скорость")); Slider(value: $speed, in: 0.5...1.0); Text("\(Int(speed * 100))%") }
                        Button(speech.recording ? L10n.text("Закончить запись") : L10n.text("Произнести"), systemImage: speech.recording ? "stop.circle.fill" : "mic.fill") {
                            if speech.recording { speech.stopRecording() }
                            else { Task { await speech.startRecording() } }
                        }.buttonStyle(SoftButtonStyle(color: speech.recording ? RushTheme.accent : RushTheme.teal)).disabled(question == nil || checked != nil)
                        RushField(L10n.text("Что ты услышал?"), symbol: "pencil.line") {
                            TextField(L10n.text("Напиши фразу или используй микрофон"), text: $answer, axis: .vertical).lineLimit(3...6)
                                .textInputAutocapitalization(.never).autocorrectionDisabled().disabled(checked != nil || speech.recording)
                        }
                        if let message = speech.error { Text(message).font(.footnote).foregroundStyle(.red) }
                        if let checked, let question {
                            Text(checked >= passMark ? L10n.text("Отлично! Совпадение \(checked)%") : L10n.text("Попробуйте ещё. Совпадение \(checked)%"))
                                .font(.headline).foregroundStyle(checked >= passMark ? .green : .orange)
                            comparison(expected: question.questionText, spoken: answer)
                        }
                    }
                }
                if !state.listeningMisses.isEmpty { missedList }
            }.padding(24).frame(maxWidth: 600).frame(maxWidth: .infinity)
        }
        .background(RushTheme.background)
        .navigationTitle(L10n.text("Аудирование"))
        .safeAreaInset(edge: .bottom, spacing: 0) { checkBar }
        .task { do { try await loadRandom() } catch { state.error = error.localizedDescription } }
        .onChange(of: speech.recognized) { _, value in answer = value }
        .onChange(of: scenePhase) { _, phase in if phase != .active { speech.stop() } }
        .onDisappear { speech.stop() }
    }

    private var checkBar: some View {
        VStack(spacing: 8) {
            Button(checked == nil ? L10n.text("Проверить") : nextTitle) { handlePrimary() }
                .buttonStyle(RushButtonStyle())
                .disabled(state.busy || speech.recording || question == nil || (checked == nil && answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            if !state.listeningMisses.isEmpty && !replaying && checked != nil {
                Button(L10n.text("Повторить нерасслышанное")) { startReplay() }
                    .buttonStyle(SoftButtonStyle(color: .purple))
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .background(RushTheme.background.ignoresSafeArea(edges: .bottom))
    }

    private var nextTitle: String {
        if replaying, !state.listeningMisses.isEmpty { return L10n.text("Следующая ошибка") }
        return L10n.text("Следующая фраза")
    }

    private var missedList: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("Не расслышал · \(state.listeningMisses.count)")).font(.title3.bold())
            ForEach(state.listeningMisses) { miss in
                Button { replaying = true; show(miss) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(miss.text).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).multilineTextAlignment(.leading)
                            Text(L10n.text("Совпадение \(miss.percent)%")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "arrow.right").foregroundStyle(.purple)
                    }
                    .padding(14)
                    .background(RushTheme.card, in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.text("\(miss.text). Совпадение \(miss.percent)%"))
            }
        }
    }

    private func comparison(expected: String, spoken: String) -> some View {
        let aligned = SpeechSimilarity.alignment(expected: expected, actual: spoken)
        return VStack(alignment: .leading, spacing: 12) {
            Text(L10n.text("Так должно звучать")).font(.caption.bold()).foregroundStyle(.secondary)
            phrase(aligned.expected, missedColor: RushTheme.accent)
            Text(L10n.text("Ты сказал")).font(.caption.bold()).foregroundStyle(.secondary)
            phrase(aligned.spoken, missedColor: .orange)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(comparisonLabel(aligned.expected))
    }

    private func phrase(_ words: [SpeechSimilarity.SpeechWord], missedColor: Color) -> some View {
        Text(highlighted(words, missedColor: missedColor))
            .font(.title3.bold())
            .fixedSize(horizontal: false, vertical: true)
    }

    private func highlighted(_ words: [SpeechSimilarity.SpeechWord], missedColor: Color) -> AttributedString {
        var result = AttributedString()
        for (index, word) in words.enumerated() {
            var piece = AttributedString(word.text)
            piece.foregroundColor = word.matched ? Color.green : missedColor
            if !word.matched { piece.underlineStyle = .single }
            result += piece
            if index + 1 < words.count { result += AttributedString(" ") }
        }
        return result
    }

    private func comparisonLabel(_ expected: [SpeechSimilarity.SpeechWord]) -> String {
        let missed = expected.filter { !$0.matched }.map(\.text)
        if missed.isEmpty { return L10n.text("Все слова совпали") }
        return L10n.text("Не совпали: \(missed.joined(separator: ", "))")
    }

    private func handlePrimary() {
        if checked == nil { check() }
        else { advance() }
    }

    private func loadRandom() async throws {
        let questions: [AudioQuestion] = try await state.api.call("questions/audio/random", query: ["size": "1"])
        guard let value = questions.first else { throw APIError.emptyQuestions }
        replaying = false
        apply(value)
    }

    private func show(_ miss: ListeningMiss) {
        apply(AudioQuestion(id: miss.id, type: "AUDIO_RECOGNITION", questionText: miss.text, audioUrl: miss.audioURL))
    }

    private func apply(_ value: AudioQuestion) {
        speech.stop()
        question = value
        checked = nil
        answer = ""
    }

    private func check() {
        guard let question, checked == nil else { return }
        speech.stop()
        let percent = SpeechSimilarity.percent(expected: question.questionText, actual: answer)
        checked = percent
        if percent >= passMark {
            state.listeningMisses.removeAll { $0.id == question.id }
            if state.listeningMisses.isEmpty { replaying = false }
        } else if let index = state.listeningMisses.firstIndex(where: { $0.id == question.id }) {
            state.listeningMisses[index].percent = percent
        } else {
            state.listeningMisses.append(ListeningMiss(id: question.id, text: question.questionText, audioURL: question.audioUrl, percent: percent))
        }
        state.perform {
            let reward: LearningReward = try await state.api.call("users/economy/listening-reward", method: "POST", query: ["similarityPercent": "\(percent)"])
            if reward.goldAwarded > 0 { state.notice = RewardNotice(title: L10n.text("Аудирование"), detail: L10n.text("+\(reward.goldAwarded) золота")) }
            try await state.loadProfile()
        }
    }

    private func startReplay() {
        guard let first = state.listeningMisses.first else { return }
        replaying = true
        show(first)
    }

    private func advance() {
        if replaying {
            let pending = state.listeningMisses.filter { $0.id != question?.id }
            if let next = pending.first {
                show(next)
                return
            }
            if state.listeningMisses.isEmpty {
                replaying = false
                state.perform { try await loadRandom() }
                return
            }
            answer = ""
            checked = nil
            return
        }
        state.perform { try await loadRandom() }
    }
}

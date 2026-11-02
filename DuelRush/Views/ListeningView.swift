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
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 24) {
                JewelIcon(symbol: "headphones", color: .purple, size: 100).padding(.vertical, 12)
                Text(L10n.text("Слушай и повторяй")).font(.title.bold())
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
                            Text(checked >= 60 ? L10n.text("Отлично! Совпадение \(checked)%") : L10n.text("Попробуйте ещё. Совпадение \(checked)%"))
                                .font(.headline).foregroundStyle(checked >= 60 ? .green : .orange)
                            Text(L10n.content(question.questionText, exercise: true)).font(.title3)
                        }
                        Button(checked == nil ? L10n.text("Проверить") : L10n.text("Следующая фраза")) {
                            if checked == nil { check() } else { state.perform { try await load() } }
                        }.buttonStyle(RushButtonStyle()).disabled(state.busy || speech.recording || (checked == nil && answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                    }
                }
            }.padding(24).frame(maxWidth: 600).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Аудирование"))
            .task { do { try await load() } catch { state.error = error.localizedDescription } }
            .onChange(of: speech.recognized) { _, value in answer = value }
            .onChange(of: scenePhase) { _, phase in if phase != .active { speech.stop() } }
            .onDisappear { speech.stop() }
    }
    private func load() async throws {
        let questions: [AudioQuestion] = try await state.api.call("questions/audio/random", query: ["size": "1"])
        guard let value = questions.first else { throw APIError.emptyQuestions }
        speech.stop(); question = value; checked = nil; answer = ""
    }
    private func check() {
        guard let question, checked == nil else { return }
        speech.stop()
        let percent = SpeechSimilarity.percent(expected: question.questionText, actual: answer)
        checked = percent
        state.perform {
            let reward: LearningReward = try await state.api.call("users/economy/listening-reward", method: "POST", query: ["similarityPercent": "\(percent)"])
            if reward.goldAwarded > 0 { state.notice = RewardNotice(title: L10n.text("Аудирование"), detail: L10n.text("+\(reward.goldAwarded) золота")) }
            try await state.loadProfile()
        }
    }
}

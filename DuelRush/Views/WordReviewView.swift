import SwiftUI

/// A snapshot of due IDs prevents a successful review/reload from skipping the next card.
struct WordReviewView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var words: [Word]
    @State private var index = 0
    @State private var revealed = false
    @State private var saving = false
    @State private var failure: String?
    @StateObject private var speech = SpeechController()

    init(words: [Word]) { _words = State(initialValue: words) }

    var body: some View {
        let _ = interfaceLanguage
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    ProgressView(value: Double(index), total: Double(max(1, words.count))).tint(.purple)
                    if words.indices.contains(index) {
                        let word = words[index]
                        Text(L10n.text("Карточка \(index + 1) из \(words.count)")).font(.subheadline).foregroundStyle(.secondary)
                        RushCard {
                            VStack(spacing: 24) {
                                Text(word.term).font(.system(.largeTitle, design: .rounded, weight: .bold))
                                    .multilineTextAlignment(.center).textSelection(.enabled)
                                Button(L10n.text("Произнести слово"), systemImage: "speaker.wave.2.fill") { speech.speak(word.term) }
                                    .buttonStyle(SoftButtonStyle(color: .purple))
                                FlipCard(flipped: revealed) {
                                    VStack(spacing: 16) {
                                        Text(L10n.text("Вспомни перевод, затем переверни карточку.")).foregroundStyle(.secondary).multilineTextAlignment(.center)
                                        Button(L10n.text("Показать перевод")) { revealed = true }.buttonStyle(RushButtonStyle())
                                    }.frame(maxWidth: .infinity, minHeight: 150)
                                } back: {
                                    VStack(spacing: 16) {
                                        Text(word.translation).font(.title2).multilineTextAlignment(.center)
                                        Text(L10n.text("Как хорошо помнишь?")).foregroundStyle(.secondary)
                                        ForEach(WordReviewGrade.allCases, id: \.rawValue) { grade in
                                            Button(grade.title) { review(word, grade: grade) }
                                                .buttonStyle(SoftButtonStyle(color: grade == .forgot ? RushTheme.accent : grade == .hard ? .orange : RushTheme.teal))
                                                .disabled(saving)
                                        }
                                    }.frame(maxWidth: .infinity, minHeight: 150)
                                }
                            }.frame(maxWidth: .infinity).padding(.vertical, 24)
                        }
                    } else {
                        JewelIcon(symbol: "checkmark", color: RushTheme.teal, size: 90)
                        Text(L10n.text("На сегодня всё!")).font(.largeTitle.bold())
                        Text(L10n.text("Повторено слов: \(index)")).foregroundStyle(.secondary)
                        Button(L10n.text("Готово")) { dismiss() }.buttonStyle(RushButtonStyle())
                    }
                    if saving { ProgressView(L10n.text("Сохраняем повторение…")) }
                    if let failure { Text(failure).foregroundStyle(.red) }
                    if let error = speech.error { Text(error).font(.footnote).foregroundStyle(.red) }
                }.padding(24).frame(maxWidth: 650).frame(maxWidth: .infinity)
            }.background(RushTheme.background).navigationTitle(L10n.text("Интервальное повторение"))
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L10n.text("Закрыть")) { dismiss() }.disabled(saving) } }
        }.interactiveDismissDisabled(saving).onDisappear { speech.stop() }
            .onChange(of: scenePhase) { _, phase in if phase != .active { speech.stop() } }
    }

    private func review(_ word: Word, grade: WordReviewGrade) {
        guard !saving, revealed, words.indices.contains(index), words[index].id == word.id else { return }
        saving = true; failure = nil
        Task {
            defer { saving = false }
            do {
                try await state.api.empty("words/\(word.id)/review", query: ["quality": "\(grade.rawValue)"])
                speech.stop(); index += 1; revealed = false
                // Reload failure must not make the same successful review submit twice.
                do { try await state.loadWords() } catch { failure = error.localizedDescription }
            } catch { failure = error.localizedDescription }
        }
    }
}

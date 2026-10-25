import SwiftUI

// Every question owns value snapshots of its options. No index from another
// question is ever used to subscript the current server options array.
struct WorkoutAnswerInput: View {
    let question: Question
    @Binding var answer: String
    let checked: Bool
    @ObservedObject var speech: SpeechController
    @State private var options: [Option]
    @State private var selected: [Option] = []
    @State private var hintVisible = false

    private struct Option: Identifiable {
        let id: Int
        let text: String
    }
    init(question: Question, answer: Binding<String>, checked: Bool, speech: SpeechController) {
        self.question = question; self._answer = answer; self.checked = checked; self.speech = speech
        self._options = State(initialValue: QuestionPresentation.options(question).enumerated().map { Option(id: $0.offset, text: $0.element) }.shuffled())
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let hint = QuestionPresentation.prompt(question).hint {
                Button(hintVisible ? "Скрыть подсказку" : "Показать подсказку", systemImage: "lightbulb") { hintVisible.toggle() }.font(.footnote.bold())
                if hintVisible { Text(hint).font(.subheadline).foregroundStyle(.secondary).padding(14).background(RushTheme.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 16)) }
            }
            if question.type == "FILL_IN_CHOICE" { choiceInput }
            else if question.type == "SENTENCE_CONSTRUCTION" { sentenceInput }
            else { textInput }
        }
    }
    private var choiceInput: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(Array(options.enumerated()), id: \.element.id) { position, option in
                choiceButton(option, position: position)
            }
        }
    }
    private func choiceButton(_ option: Option, position: Int) -> some View {
        let isSelected = answer == option.text
        let isCorrect = checked && AnswerEvaluator.matches(question, answer: option.text)
        let isWrong = checked && isSelected && !isCorrect
        let tint: Color = isCorrect ? .green : isWrong ? .red : isSelected ? .indigo : .secondary
        let symbol = isCorrect ? "checkmark.circle.fill" : isWrong ? "xmark.circle.fill" : isSelected ? "largecircle.fill.circle" : "circle"
        return Button { answer = option.text } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("\(position + 1)").font(.caption.bold())
                    Spacer()
                    Image(systemName: symbol).font(.title3)
                }
                Text(option.text).font(.headline).frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            }.foregroundStyle(isSelected || isCorrect ? tint : Color.primary)
                .padding(16).frame(maxWidth: .infinity, minHeight: 104)
                .background(isSelected || isCorrect ? tint.opacity(0.09) : RushTheme.background, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(isSelected || isCorrect ? tint : Color.primary.opacity(0.07), lineWidth: 1.5))
        }.buttonStyle(.plain).disabled(checked)
            .animation(.easeOut(duration: 0.18), value: checked)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityValue(isCorrect ? "Правильный ответ" : isWrong ? "Неверный ответ" : isSelected ? "Выбрано, ещё не проверено" : "Не выбрано")
    }
    private var sentenceInput: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Твоё предложение", systemImage: "text.alignleft").font(.caption.bold()).foregroundStyle(.secondary)
                Spacer()
                Button("Сбросить") { selected = []; answer = "" }.font(.caption.bold()).disabled(selected.isEmpty || checked)
            }
            VStack(alignment: .leading, spacing: 12) {
                if selected.isEmpty {
                    Text(checked ? answer : "Нажимай на слова в нужном порядке")
                        .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 16)
                }
                WordFlow {
                    ForEach(selected) { option in
                        Button {
                            selected.removeAll { $0.id == option.id }; updateSentence()
                        } label: {
                            HStack(spacing: 8) { Text(option.text); Image(systemName: "xmark").font(.caption2) }
                        }.buttonStyle(SoftButtonStyle(color: .indigo)).disabled(checked)
                            .draggable(String(option.id))
                            .dropDestination(for: String.self) { values, _ in
                                guard !checked, let value = values.first, let sourceID = Int(value),
                                      let source = selected.firstIndex(where: { $0.id == sourceID }),
                                      let target = selected.firstIndex(where: { $0.id == option.id }) else { return false }
                                let moved = selected.remove(at: source)
                                selected.insert(moved, at: min(target, selected.count)); updateSentence()
                                return true
                            }
                    }
                }
            }.frame(maxWidth: .infinity, minHeight: 94, alignment: .leading).padding(16)
                .background(sentenceTint.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(sentenceTint.opacity(0.4), lineWidth: 1.5))
            Text("Банк слов").font(.caption.bold()).foregroundStyle(.secondary)
            WordFlow {
                ForEach(options) { option in
                    Button(option.text) {
                        guard !checked, !selected.contains(where: { $0.id == option.id }) else { return }
                        selected.append(option); updateSentence()
                    }.buttonStyle(SoftButtonStyle(color: .purple))
                        .opacity(selected.contains(where: { $0.id == option.id }) ? 0.25 : 1)
                        .disabled(checked || selected.contains(where: { $0.id == option.id }))
                }
            }
        }
    }
    private var sentenceTint: Color {
        checked ? (AnswerEvaluator.matches(question, answer: answer) ? .green : .red) : .indigo
    }
    private func updateSentence() { answer = selected.map(\.text).joined(separator: " ") }
    private var textInput: some View {
        VStack(spacing: 16) {
            if question.type == "AUDIO_RECOGNITION" {
                Button { speech.speak(question.correctAnswers.first ?? question.questionText, audioURL: question.audioUrl) } label: {
                    FeatureTile(title: "Прослушать фразу", detail: "Можно слушать несколько раз", symbol: "speaker.wave.2.fill", color: .purple)
                }.buttonStyle(.plain)
            }
            RushField("Твой ответ", symbol: "pencil.line") {
                TextField("Напиши ответ здесь…", text: $answer, axis: .vertical).lineLimit(3...6)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().disabled(checked)
            }.padding(checked ? 8 : 0)
                .background(checked ? sentenceTint.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

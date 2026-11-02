import SwiftUI
import UIKit

private let sentenceDragHintKey = "duelrush.sentenceDrag.hintSeen"

// Every question owns value snapshots of its options. No index from another
// question is ever used to subscript the current server options array.
struct WorkoutAnswerInput: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let question: Question
    @Binding var answer: String
    let checked: Bool
    @ObservedObject var speech: SpeechController
    @State private var options: [Option]
    @State private var selected: [Option] = []
    @State private var hintVisible = false
    @State private var drag: WordDrag?
    @State private var placedFrames: [Int: CGRect] = [:]
    @State private var bankFrames: [Int: CGRect] = [:]
    @State private var sentenceFrame: CGRect = .zero
    @State private var bankFrame: CGRect = .zero
    @State private var showsDragHint = !UserDefaults.standard.bool(forKey: sentenceDragHintKey)

    private struct Option: Identifiable {
        let id: Int
        let text: String
    }
    private struct WordDrag {
        let id: Int
        let text: String
        let fromSentence: Bool
        var location: CGPoint
    }
    init(question: Question, answer: Binding<String>, checked: Bool, speech: SpeechController) {
        self.question = question; self._answer = answer; self.checked = checked; self.speech = speech
        self._options = State(initialValue: QuestionPresentation.options(question).enumerated().map { Option(id: $0.offset, text: $0.element) }.shuffled())
    }
    var body: some View {
        let _ = interfaceLanguage
        VStack(alignment: .leading, spacing: 16) {
            if let hint = QuestionPresentation.prompt(question).hint {
                Button(hintVisible ? L10n.text("Скрыть подсказку") : L10n.text("Показать подсказку"), systemImage: "lightbulb") { hintVisible.toggle() }.font(.footnote.bold())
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
            .accessibilityValue(isCorrect ? L10n.text("Правильный ответ") : isWrong ? L10n.text("Неверный ответ") : isSelected ? L10n.text("Выбрано, ещё не проверено") : L10n.text("Не выбрано"))
    }
    private var sentenceInput: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(L10n.text("Твоё предложение"), systemImage: "text.alignleft").font(.caption.bold()).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("Сбросить")) { selected = []; answer = "" }.font(.caption.bold()).disabled(selected.isEmpty || checked)
            }
            if !checked && showsDragHint {
                Text(L10n.text("Перетащи слово на нужную позицию. Нажатие добавляет в конец, нажатие по слову в предложении убирает его."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            sentenceWell
            Text(L10n.text("Банк слов")).font(.caption.bold()).foregroundStyle(.secondary)
            WordFlow {
                ForEach(options) { option in
                    let used = selected.contains { $0.id == option.id }
                    let lifted = drag?.id == option.id && drag?.fromSentence == false
                    wordChip(option.text, color: .purple, showsRemove: false)
                        .opacity(used || lifted ? 0.28 : 1)
                        .background { bankChipFrame(option.id) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(option.text)
                        .accessibilityHint(used ? L10n.text("Уже в предложении") : L10n.text("Нажми, чтобы добавить в конец. Перетащи в предложение, чтобы вставить в нужное место."))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { activate(option, fromSentence: false) }
                }
            }
            .background { zoneReader("bank") }
        }
        .coordinateSpace(name: "wordBoard")
        .overlay { dragOverlay }
        .overlay {
            SentenceDragSurface(
                chips: dragTargets,
                enabled: !checked,
                onTap: { chip in handleDragTap(chip) },
                onChanged: { chip, point in handleDragChanged(chip, at: point) },
                onEnded: { chip, point in handleDragEnded(chip, at: point) },
                onCancel: { drag = nil }
            )
                .accessibilityHidden(true)
        }
        .onPreferenceChange(WordFrameKey.self) { frames in
            if frames != placedFrames { placedFrames = frames }
        }
        .onPreferenceChange(BankFrameKey.self) { frames in
            if frames != bankFrames { bankFrames = frames }
        }
        .onPreferenceChange(ZoneFrameKey.self) { zones in
            if let sentence = zones["sentence"], sentence != sentenceFrame { sentenceFrame = sentence }
            if let bank = zones["bank"], bank != bankFrame { bankFrame = bank }
        }
    }

    private var sentenceWords: [Option] {
        guard let drag, drag.fromSentence else { return selected }
        return selected.filter { $0.id != drag.id }
    }

    private var dragTargets: [SentenceDragChip] {
        let placed = sentenceWords.compactMap { option in
            placedFrames[option.id].map { SentenceDragChip(id: option.id, text: option.text, fromSentence: true, frame: $0) }
        }
        let bank = options.compactMap { option -> SentenceDragChip? in
            guard !selected.contains(where: { $0.id == option.id }), let frame = bankFrames[option.id] else { return nil }
            return SentenceDragChip(id: option.id, text: option.text, fromSentence: false, frame: frame)
        }
        return placed + bank
    }

    private var sentenceWell: some View {
        VStack(alignment: .leading, spacing: 12) {
            if selected.isEmpty {
                Text(checked ? answer : L10n.text("Перетащи сюда слова"))
                    .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 16)
            }
            WordFlow {
                ForEach(sentenceWords) { option in
                    wordChip(option.text, color: .indigo, showsRemove: !checked)
                        .background { sentenceChipFrame(option.id) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(option.text)
                        .accessibilityHint(L10n.text("Перетащи на новое место. Нажми, чтобы убрать."))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction(named: Text(L10n.text("Раньше"))) { move(option, by: -1) }
                        .accessibilityAction(named: Text(L10n.text("Позже"))) { move(option, by: 1) }
                        .accessibilityAction(named: Text(L10n.text("Убрать"))) { activate(option, fromSentence: true) }
                }
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.86), value: sentenceWords.map(\.id))
        }
        .frame(maxWidth: .infinity, minHeight: 94, alignment: .leading)
        .padding(16)
        .background(sentenceTint.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(sentenceTint.opacity(0.4), lineWidth: 1.5))
        .background { zoneReader("sentence") }
    }

    private var dragOverlay: some View {
        ZStack {
            if let drag, showsCursor(for: drag), let point = cursorPoint(ignoring: drag.fromSentence ? drag.id : nil) {
                Capsule().fill(RushTheme.accent).frame(width: 3, height: 28).position(point)
            }
            if let drag {
                wordChip(drag.text, color: drag.fromSentence ? .indigo : .purple, showsRemove: false)
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 6)
                    .scaleEffect(1.04)
                    .position(drag.location)
            }
        }
        .allowsHitTesting(false)
    }

    private func wordChip(_ text: String, color: Color, showsRemove: Bool) -> some View {
        HStack(spacing: 8) {
            Text(text)
            if showsRemove { Image(systemName: "xmark").font(.caption2.bold()) }
        }
        .font(.subheadline.bold())
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(minHeight: 44)
        .foregroundStyle(color)
        .background(color.opacity(0.10), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.18)))
        .contentShape(Capsule())
    }

    private func handleDragTap(_ chip: SentenceDragChip) {
        guard let option = options.first(where: { $0.id == chip.id }) ?? selected.first(where: { $0.id == chip.id }) else { return }
        activate(option, fromSentence: chip.fromSentence)
    }

    private func handleDragChanged(_ chip: SentenceDragChip, at point: CGPoint) {
        guard !checked else { return }
        if drag?.id != chip.id || drag?.fromSentence != chip.fromSentence {
            drag = WordDrag(id: chip.id, text: chip.text, fromSentence: chip.fromSentence, location: point)
        } else {
            drag?.location = point
        }
    }

    private func handleDragEnded(_ chip: SentenceDragChip, at point: CGPoint) {
        if drag != nil { commitDrag(at: point) }
        drag = nil
    }

    private func activate(_ option: Option, fromSentence: Bool) {
        guard !checked else { return }
        if fromSentence {
            selected.removeAll { $0.id == option.id }
        } else if !selected.contains(where: { $0.id == option.id }) {
            selected.append(option)
        }
        updateSentence()
    }

    private func move(_ option: Option, by offset: Int) {
        guard !checked, let source = selected.firstIndex(where: { $0.id == option.id }) else { return }
        let destination = min(max(source + offset, 0), selected.count - 1)
        guard destination != source else { return }
        let item = selected.remove(at: source)
        selected.insert(item, at: destination)
        updateSentence()
    }

    private func commitDrag(at point: CGPoint) {
        guard let drag, !checked else { return }
        if drag.fromSentence {
            if bankFrame.contains(point) {
                selected.removeAll { $0.id == drag.id }
                updateSentence()
                noteSuccessfulDrag()
                return
            }
            guard sentenceFrame.insetBy(dx: -16, dy: -20).contains(point),
                  let source = selected.firstIndex(where: { $0.id == drag.id }) else { return }
            let item = selected.remove(at: source)
            selected.insert(item, at: min(insertionIndex(at: point, ignoring: drag.id), selected.count))
            updateSentence()
            noteSuccessfulDrag()
            return
        }
        guard sentenceFrame.insetBy(dx: -16, dy: -20).contains(point),
              !selected.contains(where: { $0.id == drag.id }) else { return }
        selected.insert(Option(id: drag.id, text: drag.text), at: min(insertionIndex(at: point, ignoring: nil), selected.count))
        updateSentence()
        noteSuccessfulDrag()
    }

    private func noteSuccessfulDrag() {
        guard showsDragHint else { return }
        showsDragHint = false
        UserDefaults.standard.set(true, forKey: sentenceDragHintKey)
    }

    private func showsCursor(for drag: WordDrag) -> Bool {
        if drag.fromSentence, bankFrame.contains(drag.location) { return false }
        return sentenceFrame.insetBy(dx: -16, dy: -20).contains(drag.location)
    }

    private func placedWordFrames(ignoring id: Int?) -> [CGRect] {
        selected.filter { $0.id != id }.compactMap { placedFrames[$0.id] }
    }

    private func insertionIndex(at point: CGPoint, ignoring id: Int?) -> Int {
        let frames = placedWordFrames(ignoring: id)
        guard !frames.isEmpty else { return 0 }
        for (index, frame) in frames.enumerated() {
            let onRow = abs(point.y - frame.midY) <= frame.height * 0.75 + 8
            if point.y < frame.minY - 10 { return index }
            if onRow, point.x <= frame.midX { return index }
        }
        return frames.count
    }

    private func cursorPoint(ignoring id: Int?) -> CGPoint? {
        guard sentenceFrame != .zero, let drag else { return nil }
        let frames = placedWordFrames(ignoring: id)
        if frames.isEmpty { return CGPoint(x: sentenceFrame.minX + 28, y: sentenceFrame.midY) }
        let index = insertionIndex(at: drag.location, ignoring: id)
        if index <= 0 { return CGPoint(x: frames[0].minX - 6, y: frames[0].midY) }
        if index >= frames.count {
            let last = frames[frames.count - 1]
            return CGPoint(x: min(last.maxX + 6, sentenceFrame.maxX - 8), y: last.midY)
        }
        let previous = frames[index - 1]
        let next = frames[index]
        if next.minY > previous.maxY { return CGPoint(x: next.minX - 6, y: next.midY) }
        return CGPoint(x: (previous.maxX + next.minX) / 2, y: next.midY)
    }

    private func zoneReader(_ name: String) -> some View {
        GeometryReader { proxy in
            Color.clear.preference(key: ZoneFrameKey.self, value: [name: proxy.frame(in: .named("wordBoard"))])
        }
    }

    private func sentenceChipFrame(_ id: Int) -> some View {
        GeometryReader { proxy in
            Color.clear.preference(key: WordFrameKey.self, value: [id: proxy.frame(in: .named("wordBoard"))])
        }
    }

    private func bankChipFrame(_ id: Int) -> some View {
        GeometryReader { proxy in
            Color.clear.preference(key: BankFrameKey.self, value: [id: proxy.frame(in: .named("wordBoard"))])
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
                    FeatureTile(title: L10n.text("Прослушать фразу"), detail: L10n.text("Можно слушать несколько раз"), symbol: "speaker.wave.2.fill", color: .purple)
                }.buttonStyle(.plain)
            }
            RushField(L10n.text("Твой ответ"), symbol: "pencil.line") {
                TextField(L10n.text("Напиши ответ здесь…"), text: $answer, axis: .vertical).lineLimit(3...6)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().disabled(checked)
            }.padding(checked ? 8 : 0)
                .background(checked ? sentenceTint.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

private struct WordFrameKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

private struct BankFrameKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

private struct ZoneFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct SentenceDragChip: Equatable {
    let id: Int
    let text: String
    let fromSentence: Bool
    let frame: CGRect
}

struct SentenceDragSurface: UIViewRepresentable {
    var chips: [SentenceDragChip]
    var enabled: Bool
    var onTap: (SentenceDragChip) -> Void
    var onChanged: (SentenceDragChip, CGPoint) -> Void
    var onEnded: (SentenceDragChip, CGPoint) -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SentenceDragView {
        let view = SentenceDragView()
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        pan.require(toFail: tap)
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(pan)
        context.coordinator.view = view
        return view
    }

    func updateUIView(_ view: SentenceDragView, context: Context) {
        view.chips = chips
        view.isDragEnabled = enabled
        context.coordinator.chips = chips
        context.coordinator.enabled = enabled
        context.coordinator.onTap = onTap
        context.coordinator.onChanged = onChanged
        context.coordinator.onEnded = onEnded
        context.coordinator.onCancel = onCancel
        context.coordinator.view = view
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var chips: [SentenceDragChip] = []
        var enabled = true
        var onTap: (SentenceDragChip) -> Void = { _ in }
        var onChanged: (SentenceDragChip, CGPoint) -> Void = { _, _ in }
        var onEnded: (SentenceDragChip, CGPoint) -> Void = { _, _ in }
        var onCancel: () -> Void = {}
        weak var view: SentenceDragView?
        private var active: SentenceDragChip?

        @objc func handleTap(_ tap: UITapGestureRecognizer) {
            guard enabled, let view, tap.state == .ended, let chip = view.chip(at: tap.location(in: view)) else { return }
            onTap(chip)
        }

        @objc func handlePan(_ pan: UIPanGestureRecognizer) {
            guard enabled, let view else { return }
            let point = pan.location(in: view)
            switch pan.state {
            case .began, .changed:
                if active == nil {
                    let translation = pan.translation(in: view)
                    let start = CGPoint(x: point.x - translation.x, y: point.y - translation.y)
                    active = view.chip(at: start) ?? view.chip(at: point)
                }
                if let active { onChanged(active, point) }
            case .ended:
                if let active { onEnded(active, point) }
                active = nil
            case .cancelled, .failed:
                active = nil
                onCancel()
            default:
                break
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            otherGestureRecognizer.view is UIScrollView
        }
    }
}

final class SentenceDragView: UIView {
    var chips: [SentenceDragChip] = []
    var isDragEnabled = true

    func chip(at point: CGPoint) -> SentenceDragChip? {
        chips.first { $0.frame.insetBy(dx: -4, dy: -6).contains(point) }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        isDragEnabled && chip(at: point) != nil
    }
}

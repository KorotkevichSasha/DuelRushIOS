import SwiftUI

struct LearnView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @AppStorage("duelrush.learn.course") private var course = "grammar"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var state: AppState
    @State private var reviewing = false
    private var habit: LearningProgress { LearningProgress(results: state.localHistory) }
    private var showsWords: Bool { course == "words" }
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 20) {
                ResumeWorkoutCard()
                habitCard
                courseSwitcher
                if showsWords { wordsCourse } else { grammarCourse }
                practiceJournal
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: course)
        }.background(RushTheme.background).navigationTitle(L10n.text("Обучение"))
            .task { await load() }.refreshable { await load() }
            .sheet(isPresented: $reviewing) { WordReviewView(words: state.dueWords) }
    }

    private var habitCard: some View {
        RushCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label(L10n.text("Серия практики: \(habit.streakDays)"), systemImage: "flame.fill").foregroundStyle(RushTheme.accent)
                    Spacer(minLength: 8)
                    Text(L10n.text("\(habit.minutesToday) / 10 мин сегодня"))
                }.font(.subheadline.bold())
                NavigationLink { DailyTipView() } label: {
                    HStack {
                        Label(L10n.text("Совет дня"), systemImage: "lightbulb.fill")
                        Spacer()
                        if state.economy?.dailyTipAvailable == true {
                            Text(L10n.text("Можно забрать награду")).font(.caption.bold()).foregroundStyle(RushTheme.gold)
                        }
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                    }.font(.subheadline.bold())
                }.buttonStyle(.plain)
                Text(L10n.text("Время практики учитывается на этом устройстве; завершённые уроки общие с Android.")).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private var courseSwitcher: some View {
        HStack(alignment: .top, spacing: 12) {
            courseChoice("grammar", title: L10n.text("Грамматика"), detail: L10n.text("Пройдено \(state.lessons.filter(\.isCompleted).count) из \(state.lessons.count) уроков"), symbol: "text.book.closed.fill", color: RushTheme.teal)
            courseChoice("words", title: L10n.text("Слова"), detail: state.dueWords.isEmpty ? L10n.text("На сегодня всё!") : L10n.text("Повторить · \(state.dueWords.count)"), symbol: "rectangle.on.rectangle.fill", color: .purple)
        }
    }

    private var practiceJournal: some View {
        let latest = state.localHistory.first
        return NavigationLink { LocalHistoryView() } label: {
            RushCard {
                HStack(spacing: 16) {
                    JewelIcon(symbol: "checkmark.seal.fill", color: RushTheme.gold, size: 48)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.text("Твоя практика")).font(.headline)
                        if let latest {
                            Text(L10n.content(latest.title)).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            Text("\(latest.correctCount) / \(latest.questionCount) · \(latest.date.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption.bold()).foregroundStyle(RushTheme.accent)
                        } else {
                            Text(L10n.text("Завершённые тренировки появятся здесь.")).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                }
            }
        }.buttonStyle(.plain)
    }

    private var grammarCourse: some View {
        VStack(spacing: 20) {
            LearningPathCard()
            NavigationLink { TopicsView() } label: { FeatureTile(title: L10n.text("Темы и уроки"), detail: L10n.text("Выбери тему и проходи её в своём темпе"), symbol: "books.vertical.fill", color: RushTheme.gold) }.buttonStyle(.plain)
            NavigationLink { PracticeSetupView() } label: { FeatureTile(title: L10n.text("Быстрая практика"), detail: L10n.text("Несколько минут, чтобы стать увереннее"), symbol: "sparkles", color: RushTheme.accent) }.buttonStyle(.plain)
            Text(L10n.text("Уроки по темам. Словарь и повторения — в соседнем разделе.")).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var wordsCourse: some View {
        VStack(spacing: 20) {
            RushCard {
                VStack(alignment: .leading, spacing: 14) {
                    Label(L10n.text("Словарь и интервальное повторение"), systemImage: "rectangle.on.rectangle.fill").font(.title2.bold())
                    Text(L10n.text("\(state.words.count) в словаре · \(state.dueWords.count) пора повторить")).foregroundStyle(.secondary)
                    if state.dueWords.isEmpty {
                        Label(L10n.text("На сегодня всё!"), systemImage: "checkmark.seal.fill").foregroundStyle(RushTheme.teal).font(.headline)
                    } else {
                        Button(L10n.text("Повторить карточки · \(state.dueWords.count)"), systemImage: "play.rectangle.fill") { reviewing = true }
                            .buttonStyle(RushButtonStyle()).disabled(state.busy)
                    }
                }
            }
            NavigationLink { WordsView() } label: { FeatureTile(title: L10n.text("Твой словарь"), detail: L10n.text("Сохраняй новые слова, а мы напомним, когда их повторить."), symbol: "text.book.closed.fill", color: .purple) }.buttonStyle(.plain)
            NavigationLink { ListeningView() } label: { FeatureTile(title: L10n.text("Слушай и запоминай"), detail: L10n.text("Прослушайте фразу, затем произнесите её или напишите услышанное."), symbol: "waveform", color: RushTheme.teal) }.buttonStyle(.plain)
            Text(L10n.text("Словарь и повторения. Уроки по темам — в соседнем разделе.")).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func courseChoice(_ id: String, title: String, detail: String, symbol: String, color: Color) -> some View {
        let selected = course == id
        return Button {
            if reduceMotion { course = id }
            else { withAnimation(.easeInOut(duration: 0.2)) { course = id } }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.title3).foregroundStyle(selected ? color : .secondary)
                Text(title).font(.headline).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .background(selected ? color.opacity(0.12) : RushTheme.card, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(selected ? color.opacity(0.7) : Color.primary.opacity(0.06), lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func load() async {
        do { try state.loadJournal() } catch { state.error = error.localizedDescription }
        do { try await state.loadLessons() } catch { state.error = error.localizedDescription }
        do { try await state.loadWords() } catch { state.error = error.localizedDescription }
    }
}

struct PracticeSetupView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @State private var difficulty = "MEDIUM"
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 24) {
                HeroCard(eyebrow: L10n.text("Маленький шаг вперёд"), title: L10n.text("Быстрая практика"), detail: L10n.text("Выбери комфортную сложность. Здесь можно учиться без спешки и потери рейтинга."), image: "learning")
                DifficultyPicker(difficulty: $difficulty)
                Button(L10n.text("Начать практику"), systemImage: "play.fill") { state.perform { try await state.startPractice(difficulty: difficulty) } }.buttonStyle(RushButtonStyle()).disabled(state.busy)
                ResumeWorkoutCard()
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Практика")).navigationBarTitleDisplayMode(.inline)
    }
}

struct TopicsView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var state: AppState
    private var topics: [String] { Array(Set(state.lessons.map(\.topic))).sorted() }
    private var ordered: [LessonSummary] { topics.flatMap { lessons(in: $0) } }
    private var nextLessonID: String? { ordered.first { !$0.isCompleted }?.id }
    var body: some View {
        let _ = interfaceLanguage
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 28) {
                    if state.lessons.isEmpty {
                        EmptyMessage(title: L10n.text("Загружаем уроки"), symbol: "book", detail: L10n.text("Если список не появился, потяните экран вниз для обновления."))
                    }
                    ForEach(Array(topics.enumerated()), id: \.element) { index, topic in
                        pathSection(topic, number: index + 1)
                    }
                    if !state.lessons.isEmpty, nextLessonID == nil {
                        Label(L10n.text("Все уроки пройдены! Можно повторить любую тему."), systemImage: "checkmark.seal.fill")
                            .foregroundStyle(RushTheme.teal).font(.subheadline).multilineTextAlignment(.center)
                    }
                }.padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .background(RushTheme.background)
            .navigationTitle(L10n.text("Темы и уроки"))
            .task {
                await load()
                guard let id = nextLessonID else { return }
                if reduceMotion { proxy.scrollTo(id, anchor: .center) }
                else { withAnimation { proxy.scrollTo(id, anchor: .center) } }
            }
            .refreshable { await load() }
        }
    }

    private func pathSection(_ topic: String, number: Int) -> some View {
        let items = lessons(in: topic)
        return VStack(spacing: 22) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text("Раздел \(number)")).font(.caption.bold()).tracking(1)
                Text(L10n.content(topic)).font(.title3.bold())
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(RushTheme.teal, in: RoundedRectangle(cornerRadius: 18))
            .accessibilityElement(children: .combine)
            VStack(spacing: 26) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, lesson in
                    lessonNode(lesson, lane: index)
                }
            }
            .padding(.vertical, 8)
            .background {
                Capsule().fill(RushTheme.teal.opacity(0.16)).frame(width: 8)
            }
        }
    }

    private func lessonNode(_ lesson: LessonSummary, lane: Int) -> some View {
        let current = lesson.id == nextLessonID
        let done = lesson.isCompleted
        return Button { state.perform { try await state.startLesson(lesson) } } label: {
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(done ? RushTheme.teal : current ? RushTheme.accent : RushTheme.card)
                        .frame(width: current ? 86 : 68, height: current ? 86 : 68)
                        .overlay(Circle().strokeBorder(done || current ? Color.white.opacity(0.4) : RushTheme.accent.opacity(0.35), lineWidth: 3))
                        .shadow(color: (done ? RushTheme.teal : RushTheme.accent).opacity(current ? 0.28 : 0.08), radius: 10, y: 4)
                    Image(systemName: done ? "checkmark" : "play.fill")
                        .font(current ? .title.bold() : .title3.bold())
                        .foregroundStyle(done || current ? .white : RushTheme.accent)
                }
                if current {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.content(lesson.topic)).font(.headline)
                        Text(difficultyLabel(lesson.difficulty)).font(.subheadline)
                        Text(L10n.text("Начать")).font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(14)
                    .frame(width: 230)
                    .background(RushTheme.accent, in: RoundedRectangle(cornerRadius: 18))
                    .foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity, alignment: laneAlignment(lane))
            .padding(.horizontal, 12)
        }
        .buttonStyle(.plain)
        .disabled(state.busy)
        .id(lesson.id)
        .accessibilityLabel("\(L10n.content(lesson.topic)), \(difficultyLabel(lesson.difficulty))")
        .accessibilityValue(done ? L10n.text("Пройден") : L10n.text("Начать"))
    }

    private func laneAlignment(_ index: Int) -> Alignment {
        switch index % 4 {
        case 1: return .trailing
        case 3: return .leading
        default: return .center
        }
    }

    private func lessons(in topic: String) -> [LessonSummary] {
        state.lessons.filter { $0.topic == topic }.sorted {
            let levels = ["EASY", "MEDIUM", "HARD"]
            let lhs = levels.firstIndex(of: $0.difficulty) ?? 1
            let rhs = levels.firstIndex(of: $1.difficulty) ?? 1
            return lhs == rhs ? $0.id < $1.id : lhs < rhs
        }
    }

    private func load() async { do { try await state.loadLessons() } catch { state.error = error.localizedDescription } }
}

struct WordsView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var state: AppState
    @State private var term = ""
    @State private var translation = ""
    @State private var dueOnly = false
    @State private var flipped: Set<String> = []
    @State private var adding = false
    @State private var search = ""
    @State private var reviewing = false
    private var visibleWords: [Word] {
        (dueOnly ? state.dueWords : state.words).filter {
            search.isEmpty || $0.term.localizedCaseInsensitiveContains(search) || $0.translation.localizedCaseInsensitiveContains(search)
        }
    }
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            LazyVStack(spacing: 18) {
                RushCard {
                    HStack(spacing: 18) {
                        JewelIcon(symbol: "rectangle.on.rectangle.fill", color: .purple, size: 60)
                        VStack(alignment: .leading, spacing: 7) {
                            Text(L10n.text("Слова, которые остаются с тобой")).font(.title3.bold())
                            Text(L10n.text("\(state.words.count) в словаре · \(state.dueWords.count) пора повторить")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                HStack(spacing: 10) {
                    filter(L10n.text("Все слова"), due: false)
                    filter(L10n.text("Повторить · \(state.dueWords.count)"), due: true)
                }
                Text(L10n.text("Повторения синхронизируются с Android. Оценка ответа определяет следующую дату повторения."))
                    .font(.footnote).foregroundStyle(.secondary)
                Button(L10n.text("Повторить карточки · \(state.dueWords.count)"), systemImage: "play.rectangle.fill") { reviewing = true }
                    .buttonStyle(RushButtonStyle()).disabled(state.busy || state.dueWords.isEmpty)
                Button(L10n.text("Добавить слово"), systemImage: "plus") { adding = true }.buttonStyle(RushButtonStyle())
                ForEach(visibleWords) { word in
                    RushCard {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack(alignment: .top) {
                                Text(word.term).font(.system(.title, design: .rounded, weight: .bold))
                                Spacer()
                                Menu {
                                    Button(L10n.text("Удалить слово"), role: .destructive) {
                                        state.perform { try await state.api.empty("words/\(word.id)", method: "DELETE"); flipped.remove(word.id); try await state.loadWords() }
                                    }.disabled(state.busy)
                                } label: { Image(systemName: "ellipsis").padding(12).foregroundStyle(.secondary) }.accessibilityLabel(L10n.text("Действия со словом"))
                            }
                            Button {
                                let turn = {
                                    if flipped.contains(word.id) { flipped.remove(word.id) } else { flipped.insert(word.id) }
                                }
                                if reduceMotion { turn() } else { withAnimation(.spring(response: 0.48, dampingFraction: 0.86)) { turn() } }
                            } label: {
                                FlipCard(flipped: flipped.contains(word.id)) {
                                    wordFace(title: L10n.text("ПРОВЕРЬ СЕБЯ"), detail: L10n.text("Вспомни перевод и нажми сюда"), tint: .secondary)
                                } back: {
                                    wordFace(title: L10n.text("ПЕРЕВОД"), detail: word.translation, tint: RushTheme.teal)
                                }
                            }.buttonStyle(.plain)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(flipped.contains(word.id) ? "\(L10n.text("ПЕРЕВОД")). \(word.translation)" : L10n.text("ПРОВЕРЬ СЕБЯ"))
                            .accessibilityAddTraits(.isButton)
                            if flipped.contains(word.id) {
                                Text(L10n.text("Как хорошо помнишь?")).font(.caption.bold()).foregroundStyle(.secondary)
                                WordFlow {
                                    reviewButton(L10n.text("Забыл"), quality: 1, word: word, color: RushTheme.accent)
                                    reviewButton(L10n.text("С трудом"), quality: 3, word: word, color: .orange)
                                    reviewButton(L10n.text("Помню"), quality: 5, word: word, color: RushTheme.teal)
                                }
                            }
                            HStack {
                                Label(L10n.text("\(word.repetitions) повторений"), systemImage: "arrow.clockwise")
                                Spacer()
                                if let date = parseDate(word.nextReviewDate) { Text(date, style: .date) }
                                else { Text(word.nextReviewDate) }
                            }.font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if visibleWords.isEmpty {
                    EmptyMessage(title: search.isEmpty ? (dueOnly ? L10n.text("На сегодня всё!") : L10n.text("Твоё первое слово")) : L10n.text("Слово не найдено"), symbol: "book.closed.fill", detail: search.isEmpty ? (dueOnly ? L10n.text("Возвращайся за следующими повторениями.") : L10n.text("Сохраняй новые слова, а мы напомним, когда их повторить.")) : L10n.text("Попробуй другой запрос."))
                }
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Твой словарь")).searchable(text: $search, prompt: L10n.text("Слово или перевод"))
            .task { await load() }.refreshable { await load() }
            .sheet(isPresented: $reviewing) { WordReviewView(words: state.dueWords) }
            .sheet(isPresented: $adding) {
                NavigationStack {
                    ScrollView {
                        VStack(spacing: 24) {
                            JewelIcon(symbol: "plus", color: .purple, size: 64).padding(.top, 16)
                            Text(L10n.text("Ещё одно слово в твою копилку")).font(.title2.bold()).multilineTextAlignment(.center)
                            RushField(L10n.text("Английское слово"), symbol: "character.book.closed.fill") { TextField(L10n.text("Например, knowledge"), text: $term).autocorrectionDisabled().textInputAutocapitalization(.never) }
                            RushField(L10n.text("Перевод"), symbol: "text.bubble.fill") { TextField(L10n.text("Например, знание"), text: $translation) }
                            Button(L10n.text("Сохранить слово")) {
                                state.perform {
                                    try await state.api.empty("words", body: ["term": term.trimmingCharacters(in: .whitespacesAndNewlines), "translation": translation.trimmingCharacters(in: .whitespacesAndNewlines)])
                                    term = ""; translation = ""; adding = false
                                    try await state.loadWords()
                                }
                            }.buttonStyle(RushButtonStyle()).disabled(state.busy || term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }.padding(24)
                    }.background(RushTheme.background).navigationTitle(L10n.text("Новое слово")).navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L10n.text("Закрыть")) { adding = false }.disabled(state.busy) } }
                }.presentationDetents([.large]).interactiveDismissDisabled(state.busy)
            }
    }
    private func wordFace(title: String, detail: String, tint: Color) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.caption2.bold()).tracking(2)
                Text(detail).font(.title3)
            }
            Spacer()
            Image(systemName: "arrow.triangle.2.circlepath")
        }
        .foregroundStyle(tint)
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
        .padding(16)
        .background(RushTheme.teal.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
    }
    private func filter(_ title: String, due: Bool) -> some View {
        Button { dueOnly = due } label: {
            Text(title).font(.subheadline.bold()).padding(.vertical, 14).frame(maxWidth: .infinity)
                .foregroundStyle(dueOnly == due ? Color.white : Color.secondary)
                .background(dueOnly == due ? Color.purple : RushTheme.card, in: Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(dueOnly == due ? .isSelected : [])
    }
    private func reviewButton(_ title: String, quality: Int, word: Word, color: Color) -> some View {
        Button(title) {
            state.perform {
                try await state.api.empty("words/\(word.id)/review", query: ["quality": "\(quality)"])
                flipped.remove(word.id); try await state.loadWords()
            }
        }.buttonStyle(SoftButtonStyle(color: color)).disabled(state.busy)
    }
    private func load() async { do { try await state.loadWords() } catch { state.error = error.localizedDescription } }
}

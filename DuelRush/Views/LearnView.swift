import SwiftUI

struct LearnView: View {
    @EnvironmentObject private var state: AppState
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                ResumeWorkoutCard()
                HeroCard(eyebrow: "Каждый день — шаг вперёд", title: "Твой английский", detail: "Уроки, практика и умное повторение.", image: "learning")
                LearningPathCard()
                NavigationLink { PracticeSetupView() } label: { FeatureTile(title: "Быстрая практика", detail: "Несколько минут, чтобы стать увереннее", symbol: "sparkles", color: RushTheme.accent) }.buttonStyle(.plain)
                NavigationLink { WordsView() } label: { FeatureTile(title: "Твой словарь", detail: "Сохраняй слова и запоминай их надолго", symbol: "rectangle.on.rectangle.fill", color: .purple) }.buttonStyle(.plain)
                NavigationLink { ListeningView() } label: { FeatureTile(title: "Аудирование", detail: "Слушай, произноси и понимай на слух", symbol: "headphones", color: RushTheme.teal) }.buttonStyle(.plain)
                NavigationLink { TopicsView() } label: { FeatureTile(title: "Темы и уроки", detail: "Выбери тему и проходи её в своём темпе", symbol: "books.vertical.fill", color: RushTheme.gold) }.buttonStyle(.plain)
                NavigationLink { DailyTipView() } label: { FeatureTile(title: "Совет дня", detail: "Полезная привычка и ежедневная награда", symbol: "lightbulb.fill", color: RushTheme.gold) }.buttonStyle(.plain)
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Обучение")
            .task { do { try await state.loadLessons() } catch { state.error = error.localizedDescription } }
            .refreshable { do { try await state.loadLessons() } catch { state.error = error.localizedDescription } }
    }
}

struct PracticeSetupView: View {
    @EnvironmentObject private var state: AppState
    @State private var difficulty = "MEDIUM"
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                HeroCard(eyebrow: "Маленький шаг вперёд", title: "Быстрая практика", detail: "Выбери комфортную сложность. Здесь можно учиться без спешки и потери рейтинга.", image: "learning")
                DifficultyPicker(difficulty: $difficulty)
                Button("Начать практику", systemImage: "play.fill") { state.perform { try await state.startPractice(difficulty: difficulty) } }.buttonStyle(RushButtonStyle()).disabled(state.busy)
                ResumeWorkoutCard()
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Практика").navigationBarTitleDisplayMode(.inline)
    }
}

struct TopicsView: View {
    @EnvironmentObject private var state: AppState
    private var topics: [String] { Array(Set(state.lessons.map(\.topic))).sorted() }
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if state.lessons.isEmpty {
                    EmptyMessage(title: "Загружаем уроки", symbol: "book", detail: "Если список не появился, потяните экран вниз для обновления.")
                }
                ForEach(topics, id: \.self) { topic in
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(topic).font(.title3.bold())
                            ForEach(state.lessons.filter { $0.topic == topic }.sorted { (["EASY", "MEDIUM", "HARD"].firstIndex(of: $0.difficulty) ?? 0) < (["EASY", "MEDIUM", "HARD"].firstIndex(of: $1.difficulty) ?? 0) }) { lesson in
                                Button { state.perform { try await state.startLesson(lesson) } } label: {
                                    HStack {
                                        Image(systemName: lesson.isCompleted ? "checkmark.circle.fill" : "play.circle.fill")
                                            .foregroundStyle(lesson.isCompleted ? .green : RushTheme.accent)
                                        Text(difficultyLabel(lesson.difficulty))
                                        Spacer()
                                        Text(lesson.isCompleted ? "Пройден" : "Начать").font(.caption)
                                    }.padding(14)
                                        .background(lesson.isCompleted ? RushTheme.teal.opacity(0.08) : RushTheme.background, in: RoundedRectangle(cornerRadius: 16))
                                }.buttonStyle(.plain).disabled(state.busy)
                            }
                        }
                    }
                }
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Темы и уроки")
            .task { await load() }.refreshable { await load() }
    }
    private func load() async { do { try await state.loadLessons() } catch { state.error = error.localizedDescription } }
}

struct WordsView: View {
    @EnvironmentObject private var state: AppState
    @State private var term = ""
    @State private var translation = ""
    @State private var dueOnly = false
    @State private var flipped: Set<String> = []
    @State private var adding = false
    @State private var search = ""
    private var visibleWords: [Word] {
        (dueOnly ? state.dueWords : state.words).filter {
            search.isEmpty || $0.term.localizedCaseInsensitiveContains(search) || $0.translation.localizedCaseInsensitiveContains(search)
        }
    }
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                RushCard {
                    HStack(spacing: 18) {
                        JewelIcon(symbol: "rectangle.on.rectangle.fill", color: .purple, size: 60)
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Слова, которые остаются с тобой").font(.title3.bold())
                            Text("\(state.words.count) в словаре · \(state.dueWords.count) пора повторить").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                HStack(spacing: 10) {
                    filter("Все слова", due: false)
                    filter("Повторить · \(state.dueWords.count)", due: true)
                }
                Button("Добавить слово", systemImage: "plus") { adding = true }.buttonStyle(RushButtonStyle())
                ForEach(visibleWords) { word in
                    RushCard {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack(alignment: .top) {
                                Text(word.term).font(.system(.title, design: .rounded, weight: .bold))
                                Spacer()
                                Menu {
                                    Button("Удалить слово", role: .destructive) {
                                        state.perform { try await state.api.empty("words/\(word.id)", method: "DELETE"); flipped.remove(word.id); try await state.loadWords() }
                                    }.disabled(state.busy)
                                } label: { Image(systemName: "ellipsis").padding(12).foregroundStyle(.secondary) }.accessibilityLabel("Действия со словом")
                            }
                            Button {
                                if flipped.contains(word.id) { flipped.remove(word.id) } else { flipped.insert(word.id) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(flipped.contains(word.id) ? "ПЕРЕВОД" : "ПРОВЕРЬ СЕБЯ").font(.caption2.bold()).tracking(2)
                                        Text(flipped.contains(word.id) ? word.translation : "Вспомни перевод и нажми сюда").font(.title3)
                                    }
                                    Spacer(); Image(systemName: "arrow.triangle.2.circlepath")
                                }.foregroundStyle(flipped.contains(word.id) ? RushTheme.teal : .secondary)
                                    .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading).padding(16)
                                    .background(RushTheme.teal.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
                            }.buttonStyle(.plain)
                            if flipped.contains(word.id) {
                                Text("Как хорошо помнишь?").font(.caption.bold()).foregroundStyle(.secondary)
                                WordFlow {
                                    reviewButton("Забыл", quality: 1, word: word, color: RushTheme.accent)
                                    reviewButton("С трудом", quality: 3, word: word, color: .orange)
                                    reviewButton("Помню", quality: 5, word: word, color: RushTheme.teal)
                                }
                            }
                            HStack {
                                Label("\(word.repetitions) повторений", systemImage: "arrow.clockwise")
                                Spacer()
                                if let date = parseDate(word.nextReviewDate) { Text(date, style: .date) }
                                else { Text(word.nextReviewDate) }
                            }.font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if visibleWords.isEmpty {
                    EmptyMessage(title: search.isEmpty ? (dueOnly ? "На сегодня всё!" : "Твоё первое слово") : "Слово не найдено", symbol: "book.closed.fill", detail: search.isEmpty ? (dueOnly ? "Возвращайся за следующими повторениями." : "Сохраняй новые слова, а мы напомним, когда их повторить.") : "Попробуй другой запрос.")
                }
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Твой словарь").searchable(text: $search, prompt: "Слово или перевод")
            .task { await load() }.refreshable { await load() }
            .sheet(isPresented: $adding) {
                NavigationStack {
                    ScrollView {
                        VStack(spacing: 24) {
                            JewelIcon(symbol: "plus", color: .purple, size: 64).padding(.top, 16)
                            Text("Ещё одно слово в твою копилку").font(.title2.bold()).multilineTextAlignment(.center)
                            RushField("Английское слово", symbol: "character.book.closed.fill") { TextField("Например, knowledge", text: $term).autocorrectionDisabled().textInputAutocapitalization(.never) }
                            RushField("Перевод", symbol: "text.bubble.fill") { TextField("Например, знание", text: $translation) }
                            Button("Сохранить слово") {
                                state.perform {
                                    try await state.api.empty("words", body: ["term": term.trimmingCharacters(in: .whitespacesAndNewlines), "translation": translation.trimmingCharacters(in: .whitespacesAndNewlines)])
                                    term = ""; translation = ""; adding = false
                                    try await state.loadWords()
                                }
                            }.buttonStyle(RushButtonStyle()).disabled(state.busy || term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }.padding(24)
                    }.background(RushTheme.background).navigationTitle("Новое слово").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { adding = false }.disabled(state.busy) } }
                }.presentationDetents([.large]).interactiveDismissDisabled(state.busy)
            }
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

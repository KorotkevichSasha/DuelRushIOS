import SwiftUI

struct LearnView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 20) {
                ResumeWorkoutCard()
                HeroCard(eyebrow: L10n.text("Каждый день — шаг вперёд"), title: L10n.text("Твой английский"), detail: L10n.text("Уроки, практика и умное повторение."), image: "learning")
                RushCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Label(L10n.text("Слушай и запоминай"), systemImage: "headphones").font(.title2.bold())
                        Text(L10n.text("Два самостоятельных режима для ежедневной практики.")).foregroundStyle(.secondary)
                        NavigationLink { ListeningView() } label: {
                            Label(L10n.text("Открыть аудирование"), systemImage: "waveform").frame(maxWidth: .infinity)
                        }.buttonStyle(RushButtonStyle())
                        NavigationLink { WordsView() } label: {
                            Label(L10n.text("Словарь и интервальное повторение"), systemImage: "rectangle.on.rectangle.fill").frame(maxWidth: .infinity)
                        }.buttonStyle(SoftButtonStyle(color: .purple))
                    }
                }
                LearningPathCard()
                NavigationLink { PracticeSetupView() } label: { FeatureTile(title: L10n.text("Быстрая практика"), detail: L10n.text("Несколько минут, чтобы стать увереннее"), symbol: "sparkles", color: RushTheme.accent) }.buttonStyle(.plain)
                NavigationLink { TopicsView() } label: { FeatureTile(title: L10n.text("Темы и уроки"), detail: L10n.text("Выбери тему и проходи её в своём темпе"), symbol: "books.vertical.fill", color: RushTheme.gold) }.buttonStyle(.plain)
                NavigationLink { DailyTipView() } label: { FeatureTile(title: L10n.text("Совет дня"), detail: L10n.text("Полезная привычка и ежедневная награда"), symbol: "lightbulb.fill", color: RushTheme.gold) }.buttonStyle(.plain)
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Обучение"))
            .task { do { try await state.loadLessons() } catch { state.error = error.localizedDescription } }
            .refreshable { do { try await state.loadLessons() } catch { state.error = error.localizedDescription } }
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
    @EnvironmentObject private var state: AppState
    private var topics: [String] { Array(Set(state.lessons.map(\.topic))).sorted() }
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 20) {
                if state.lessons.isEmpty {
                    EmptyMessage(title: L10n.text("Загружаем уроки"), symbol: "book", detail: L10n.text("Если список не появился, потяните экран вниз для обновления."))
                }
                ForEach(topics, id: \.self) { topic in
                    RushCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L10n.content(topic)).font(.title3.bold())
                            ForEach(state.lessons.filter { $0.topic == topic }.sorted { (["EASY", "MEDIUM", "HARD"].firstIndex(of: $0.difficulty) ?? 0) < (["EASY", "MEDIUM", "HARD"].firstIndex(of: $1.difficulty) ?? 0) }) { lesson in
                                Button { state.perform { try await state.startLesson(lesson) } } label: {
                                    HStack {
                                        Image(systemName: lesson.isCompleted ? "checkmark.circle.fill" : "play.circle.fill")
                                            .foregroundStyle(lesson.isCompleted ? .green : RushTheme.accent)
                                        Text(difficultyLabel(lesson.difficulty))
                                        Spacer()
                                        Text(lesson.isCompleted ? L10n.text("Пройден") : L10n.text("Начать")).font(.caption)
                                    }.padding(14)
                                        .background(lesson.isCompleted ? RushTheme.teal.opacity(0.08) : RushTheme.background, in: RoundedRectangle(cornerRadius: 16))
                                }.buttonStyle(.plain).disabled(state.busy)
                            }
                        }
                    }
                }
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Темы и уроки"))
            .task { await load() }.refreshable { await load() }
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

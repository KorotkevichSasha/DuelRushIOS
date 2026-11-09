import SwiftUI

enum RushTheme {
    static let gold = Color(red: 0.95, green: 0.69, blue: 0.20)
    static let accent = Color(red: 0.91, green: 0.34, blue: 0.23)
    static let teal = Color(red: 0.08, green: 0.60, blue: 0.47)
    static let background = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
}

struct RushCard<Content: View>: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        let _ = interfaceLanguage
        content.frame(maxWidth: .infinity, alignment: .leading)
            .padding(20).background(RushTheme.card, in: RoundedRectangle(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(.primary.opacity(0.045)))
            .shadow(color: .black.opacity(0.035), radius: 14, x: 0, y: 6)
    }
}

struct RushButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(.white)
            .frame(maxWidth: .infinity).padding(.vertical, 16).padding(.horizontal, 12)
            .background(LinearGradient(colors: [RushTheme.accent, .orange], startPoint: .leading, endPoint: .trailing), in: Capsule())
            .shadow(color: RushTheme.accent.opacity(isEnabled ? 0.22 : 0), radius: 12, x: 0, y: 6)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct HeroCard: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let eyebrow: String
    let title: String
    let detail: String
    let image: String
    var body: some View {
        let _ = interfaceLanguage
        VStack(spacing: 12) {
            Image(image).resizable().scaledToFit().frame(height: 150)
                .shadow(color: RushTheme.gold.opacity(0.18), radius: 24).accessibilityHidden(true)
            Text(eyebrow.uppercased()).font(.caption.bold()).tracking(2).foregroundStyle(RushTheme.accent)
            Text(title).font(.system(.largeTitle, design: .rounded, weight: .heavy))
            Text(detail).font(.subheadline).foregroundStyle(.secondary).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 12)
    }
}

struct BalanceBar: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    var body: some View {
        let _ = interfaceLanguage
        if let economy = state.economy {
            RushCard {
                HStack(spacing: 8) {
                    balance(economy.unlimitedEnergy ? "∞" : "\(economy.rushCharges)/\(economy.maxRushCharges)", name: L10n.text("Искры"), symbol: "bolt.fill", color: RushTheme.teal)
                    balance("\(economy.duelStreakDays ?? 0)", name: L10n.text("Серия"), symbol: "flame.fill", color: RushTheme.accent)
                    balance("\(economy.gold)", name: L10n.text("Золото"), symbol: "star.circle.fill", color: RushTheme.gold)
                }
                if let date = economy.nextRushChargeAt, let next = parseDate(date), !economy.unlimitedEnergy {
                    HStack {
                        Text(L10n.text("Следующая искра через"))
                        Text(next, style: .relative)
                    }.font(.caption).foregroundStyle(.secondary)
                }
            }
        } else {
            Button(L10n.text("Обновить профиль")) { state.perform { try await state.loadProfile() } }
                .disabled(state.busy)
        }
    }
    private func balance(_ value: String, name: String, symbol: String, color: Color) -> some View {
        Button { state.selectedTab = 0 } label: {
            VStack(spacing: 7) {
                Image(systemName: symbol).font(.title2).foregroundStyle(color)
                Text(value).font(.system(.headline, design: .rounded)).foregroundStyle(.primary)
                Text(name).font(.caption2).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity).padding(.vertical, 4).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(L10n.text("\(name): \(value). Открыть магазин"))
    }
}

struct DifficultyPicker: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @Binding var difficulty: String
    var body: some View {
        let _ = interfaceLanguage
        HStack(spacing: 10) {
            choice("EASY", symbol: "leaf.fill", color: RushTheme.teal)
            choice("MEDIUM", symbol: "flame.fill", color: .orange)
            choice("HARD", symbol: "bolt.fill", color: RushTheme.accent)
        }
    }
    private func choice(_ value: String, symbol: String, color: Color) -> some View {
        Button { difficulty = value } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.title3)
                Text(difficultyLabel(value)).font(.subheadline.bold())
                Image(systemName: difficulty == value ? "checkmark.circle.fill" : "circle").font(.caption)
            }.foregroundStyle(difficulty == value ? color : .secondary)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(difficulty == value ? color.opacity(0.12) : RushTheme.card, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(color.opacity(difficulty == value ? 0.7 : 0.08), lineWidth: 1.5))
        }.buttonStyle(.plain).accessibilityAddTraits(difficulty == value ? .isSelected : [])
    }
}

struct EmptyMessage: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let title: String
    let symbol: String
    let detail: String
    var body: some View {
        let _ = interfaceLanguage
        ContentUnavailableView(title, systemImage: symbol, description: Text(detail))
    }
}

struct RewardView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let notice: RewardNotice
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        let _ = interfaceLanguage
        VStack(spacing: 24) {
            Image(systemName: "sparkles").font(.system(size: 70)).foregroundStyle(RushTheme.gold)
                .symbolEffect(.pulse, isActive: !reduceMotion)
            Text(L10n.content(notice.title)).font(.largeTitle.bold()).multilineTextAlignment(.center)
            Text(notice.detail).font(.title3).multilineTextAlignment(.center)
            Button(L10n.text("Отлично")) { dismiss() }.buttonStyle(RushButtonStyle())
        }.padding(32).presentationDetents([.medium])
    }
}

struct AnswerReviewCard: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    var number: Int?
    let questionText: String
    let submitted: String
    let correctAnswer: String
    let correct: Bool
    private var trimmed: String { submitted.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var timedOut: Bool { !correct && trimmed.isEmpty }
    private var prompt: (text: String, hint: String?) {
        QuestionPresentation.prompt(Question(
            id: "review", difficulty: "", type: "", questionText: questionText, options: [],
            correctAnswers: correctAnswer.isEmpty ? [] : [correctAnswer], audioUrl: nil))
    }
    var body: some View {
        let _ = interfaceLanguage
        let shown = prompt
        RushCard {
            VStack(alignment: .leading, spacing: 14) {
                Label(status, systemImage: timedOut ? "timer" : correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.caption.bold())
                    .foregroundStyle(timedOut ? .orange : correct ? RushTheme.teal : RushTheme.accent)
                if let number {
                    Text(L10n.text("Вопрос \(number)")).font(.caption).foregroundStyle(.secondary)
                }
                Text(blankStyled(shown.text))
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if let hint = shown.hint, !hint.isEmpty {
                    Text(L10n.text("Подсказка · \(hint)"))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                answerLine(L10n.text("Ваш ответ"), timedOut ? L10n.text("Время вышло") : (trimmed.isEmpty ? "—" : trimmed), timedOut || !correct ? RushTheme.accent : RushTheme.teal)
                if !correct {
                    answerLine(L10n.text("Верно"), correctAnswer.isEmpty ? "—" : correctAnswer, RushTheme.teal)
                }
                if timedOut {
                    Text(L10n.text("Ответ не отправлен: вопрос сгорел по таймеру."))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
    private var status: String {
        if timedOut { return L10n.text("Время вышло") }
        return correct ? L10n.text("Верно") : L10n.text("Ошибка")
    }
    private func blankStyled(_ text: String) -> AttributedString {
        var styled = AttributedString(text)
        if let range = styled.range(of: "___") { styled[range].foregroundColor = RushTheme.accent }
        return styled
    }
    private func answerLine(_ title: String, _ value: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(.caption.bold()).foregroundStyle(color).frame(width: 92, alignment: .leading)
            Text(value).font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct ResumeWorkoutCard: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    var body: some View {
        let _ = interfaceLanguage
        if let snapshot = state.savedWorkout {
            RushCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L10n.text("Незаконченное упражнение")).font(.headline)
                    Text(L10n.content(snapshot.title)).foregroundStyle(.secondary)
                    HStack {
                        Button(L10n.text("Продолжить")) { state.resumeSavedWorkout() }
                        Spacer()
                        Button(L10n.text("Закрыть"), role: .destructive) { state.perform { try await state.discardSavedWorkout() } }
                    }.disabled(state.busy)
                }
            }
        }
    }
}

func difficultyLabel(_ value: String) -> String {
    switch value { case "EASY": return L10n.text("Легко"); case "HARD": return L10n.text("Сложно"); default: return L10n.text("Средне") }
}

func parseDate(_ value: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = formatter.date(from: value) { return date }
    formatter.formatOptions = [.withInternetDateTime]
    if let date = formatter.date(from: value) { return date }
    // Existing Android API interprets timezone-free server LocalDateTime values as UTC.
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = formatter.date(from: value + "Z") { return date }
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.date(from: value + "Z")
}

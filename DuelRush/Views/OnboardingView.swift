import SwiftUI

struct OnboardingView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    var complete: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    private let titles = [L10n.text("Английский, который хочется практиковать"), L10n.text("Твой ход. Твоя победа."), L10n.text("Расти вместе с друзьями")]
    private let details = [
        L10n.text("Проходи темы, слушай речь и сохраняй слова. Несколько минут каждый день складываются в уверенность."),
        L10n.text("Отвечай на вопросы в дуэлях, получай опыт и открывай лиги. Перед игрой с человеком будет три секунды на подготовку."),
        L10n.text("Приглашай друзей с iOS и Android, общайся в чате дуэли и собирай награды. Для общего прогресса нужен аккаунт.")
    ]
    var body: some View {
        let _ = interfaceLanguage
        VStack(spacing: 22) {
            HStack {
                Text("DUELRUSH").font(.caption.bold()).tracking(3).foregroundStyle(RushTheme.accent)
                Spacer()
                Button(L10n.text("Пропустить")) { finish() }.font(.subheadline.bold())
            }.padding(.horizontal, 24).padding(.top, 20)
            TabView(selection: $step) {
                ForEach(0..<titles.count, id: \.self) { index in
                    ScrollView {
                        VStack(spacing: 24) {
                            Image(index == 0 ? "learning" : index == 1 ? "arena" : "brand_icon")
                                .resizable().scaledToFit().frame(maxHeight: 230).padding(.vertical, 28).accessibilityHidden(true)
                            Text(titles[index]).font(.system(.largeTitle, design: .rounded, weight: .heavy)).multilineTextAlignment(.center)
                            Text(details[index]).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(5)
                        }.padding(28).frame(maxWidth: 650).frame(maxWidth: .infinity)
                    }.tag(index)
                }
            }.tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 10) {
                ForEach(0..<titles.count, id: \.self) { index in
                    Capsule().fill(step == index ? RushTheme.accent : Color.secondary.opacity(0.2))
                        .frame(width: step == index ? 28 : 8, height: 8)
                }
            }.accessibilityLabel(L10n.text("Шаг \(step + 1) из \(titles.count)"))
            Button(step == titles.count - 1 ? L10n.text("Начать") : L10n.text("Дальше")) {
                if step == titles.count - 1 { finish() }
                else { withAnimation(.easeInOut(duration: 0.2)) { step += 1 } }
            }.buttonStyle(RushButtonStyle()).padding(.horizontal, 24).padding(.bottom, 20)
        }.background(RushTheme.background)
    }
    private func finish() { if let complete { complete() } else { dismiss() } }
}

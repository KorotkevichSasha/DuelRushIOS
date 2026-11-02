import SwiftUI

struct CommercePreviewView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @State private var ledger = CommercePreview()
    @State private var selected: CommercePreview.Product?
    @State private var message: String?
    private var key: String { "duelrush.previewCommerce.\(state.profile?.id ?? "guest")" }

    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 22) {
                Label(L10n.text("ДЕМО · БЕЗ СПИСАНИЙ"), systemImage: "testtube.2").font(.caption.bold()).foregroundStyle(.purple)
                Text(L10n.text("Попробуй магазин")).font(.system(.largeTitle, design: .rounded, weight: .heavy))
                Text(L10n.text("Это отдельный тестовый баланс. Настоящие деньги, золото аккаунта и прогресс на Android не меняются."))
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                RushCard {
                    HStack {
                        Label(L10n.text("\(ledger.gold) демо-золота"), systemImage: "star.circle.fill").font(.headline).foregroundStyle(RushTheme.gold)
                        Spacer()
                        Text(ledger.subscribed() ? L10n.text("Plus активен") : L10n.text("Без подписки")).font(.caption.bold())
                    }
                }
                subscription
                ForEach(CommercePreview.Product.allCases.filter { $0 != .monthly }) { product in
                    Button { selected = product } label: {
                        FeatureTile(title: product.title, detail: L10n.text("Тестовая покупка · без оплаты"), symbol: "star.circle.fill", color: RushTheme.gold)
                    }.buttonStyle(.plain)
                }
                RushCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(L10n.text("Проверь открытие реакций")).font(.title3.bold())
                        HStack(spacing: 12) {
                            ForEach(Array(ChatRules.premiumReactions.enumerated()), id: \.offset) { index, emoji in
                                Button {
                                    message = ledger.unlockReaction(index) ? L10n.text("Реакция открыта в демо-магазине.") : L10n.text("Недостаточно демо-золота.")
                                    save()
                                } label: {
                                    VStack(spacing: 10) {
                                        Text(emoji).font(.largeTitle)
                                        Image(systemName: ChatRules.unlocked(index, mask: ledger.reactionMask) ? "checkmark.circle.fill" : "lock.fill")
                                        Text("150").font(.caption)
                                    }.frame(maxWidth: .infinity)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                if let message { Text(message).font(.footnote).foregroundStyle(RushTheme.teal) }
                Button(L10n.text("Восстановить демо-покупки")) { load(); message = L10n.text("Тестовые покупки восстановлены с этого устройства.") }.buttonStyle(SoftButtonStyle())
                Button(L10n.text("Сбросить тестовый баланс"), role: .destructive) { ledger = CommercePreview(); save(); message = L10n.text("Демо сброшено.") }
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Тестовый магазин")).navigationBarTitleDisplayMode(.inline)
            .onAppear { load() }
            .confirmationDialog(selected.map { L10n.text("\($0.title): выполнить тестовую покупку?") } ?? L10n.text("Тестовая покупка"), isPresented: Binding(
                get: { selected != nil }, set: { if !$0 { selected = nil } }), titleVisibility: .visible) {
                if let product = selected {
                    Button(L10n.text("Подтвердить — без списания денег")) {
                        ledger.purchase(product); selected = nil; save(); message = L10n.text("Демо-покупка завершена.")
                    }
                }
            }
    }

    private var subscription: some View {
        RushCard {
            VStack(alignment: .leading, spacing: 18) {
                Label("DuelRush Plus", systemImage: "crown.fill").font(.title.bold()).foregroundStyle(RushTheme.gold)
                Text(L10n.text("Безлимитные искры и игра без рекламы")).font(.headline)
                Text(L10n.text("Месячная подписка. В реальном магазине цену и оплату покажет Apple. Здесь проверяется только сценарий покупки."))
                    .font(.footnote).foregroundStyle(.secondary)
                if let date = ledger.subscriptionUntil, ledger.subscribed() {
                    Text(L10n.text("Демо активно до \(date.formatted(date: .abbreviated, time: .omitted))")).font(.subheadline.bold())
                    Button(L10n.text("Проверить окончание подписки")) { ledger.expireSubscription(); save() }.buttonStyle(SoftButtonStyle())
                } else {
                    Button(L10n.text("Попробовать подписку — демо")) { selected = .monthly }.buttonStyle(RushButtonStyle())
                }
            }
        }
    }
    private func save() { if let data = try? JSONEncoder().encode(ledger) { UserDefaults.standard.set(data, forKey: key) } }
    private func load() {
        ledger = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(CommercePreview.self, from: $0) } ?? CommercePreview()
    }
}

struct EconomyGuideView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(L10n.text("Каждая дуэль — шаг вперёд")).font(.system(.title, design: .rounded, weight: .heavy))
                guide(L10n.text("Рейтинговые дуэли"), text: L10n.text("Одна дуэль расходует одну искру. Золото за победу / ничью / поражение: лёгкая — 12 / 7 / 4; средняя — 18 / 10 / 6; сложная — 25 / 14 / 8."), symbol: "trophy.fill")
                guide(L10n.text("Уровень и запас энергии"), text: L10n.text("Базовый опыт за победу / ничью / поражение — 30 / 20 / 10. Повышение уровня приносит 25 золота. Вместе с уровнем растёт запас искр. Фактические награды подтверждает сервер."), symbol: "sparkles")
                guide(L10n.text("Вызовы друзьям"), text: L10n.text("Искры не расходуются, рейтинг не меняется. Серия и опыт учитываются. Офлайн-дуэль сохраняется только на устройстве и не приносит серверные награды."), symbol: "person.2.fill")
                guide(L10n.text("Поддерживай серию"), text: L10n.text("Защита на 7 дней стоит 240 золота; восстановление доступной серии — 120. Усилитель за 180 золота действует на 3 рейтинговые дуэли. Бонусы лиги и уровня входят в общую награду, а не прибавляются второй раз."), symbol: "flame.fill")
                guide(L10n.text("Больше способов учиться"), text: L10n.text("Ежедневный подарок — 15 золота и до одной искры. Награды также доступны за уроки, совет дня, аудирование и достижения. Доступность и дневные ограничения определяет сервер."), symbol: "gift.fill")
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Экономика DuelRush")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(L10n.text("Готово")) { dismiss() } } }
    }
    private func guide(_ title: String, text: String, symbol: String) -> some View {
        RushCard {
            VStack(alignment: .leading, spacing: 12) {
                Label(title, systemImage: symbol).font(.headline).foregroundStyle(RushTheme.teal)
                Text(text).font(.subheadline).foregroundStyle(.secondary).lineSpacing(4)
            }
        }
    }
}

import SwiftUI

struct StoreView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @State private var purchase: ShopItem?
    struct ShopItem: Identifiable {
        let id: String
        let title: String
        let price: Int
    }
    private let packs = [ShopItem(id: "rush-packs/POCKET", title: L10n.text("+1 Rush-искра"), price: 30),
                         ShopItem(id: "rush-packs/BOOST", title: L10n.text("+3 Rush-искры"), price: 70),
                         ShopItem(id: "rush-packs/VAULT", title: L10n.text("+6 Rush-искр"), price: 110)]
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 20) {
                BalanceBar()
                if AppConfig.applePurchasesEnabled { AppleShopView(purchases: state.purchases) }
                else if AppConfig.commercePreviewEnabled {
                    NavigationLink { CommercePreviewView() } label: {
                        FeatureTile(title: L10n.text("DuelRush Plus и золото"), detail: L10n.text("Попробуй покупки в демо · без списаний"), symbol: "crown.fill", color: RushTheme.gold)
                    }.buttonStyle(.plain)
                }
                VStack(spacing: 14) {
                    ZStack {
                        Circle().fill(RushTheme.gold.opacity(0.09)).frame(width: 150, height: 150)
                        JewelIcon(symbol: "bag.fill", color: RushTheme.gold, size: 90).rotationEffect(.degrees(-8))
                        JewelIcon(symbol: "bolt.fill", color: RushTheme.teal, size: 40).offset(x: 54, y: 30)
                        Image(systemName: "sparkle").font(.title).foregroundStyle(RushTheme.gold).offset(x: -60, y: -40)
                        Image(systemName: "sparkle").font(.caption).foregroundStyle(RushTheme.accent).offset(x: 58, y: -48)
                    }.accessibilityHidden(true)
                    Text(L10n.text("Больше искр. Больше побед.")).font(.system(.title, design: .rounded, weight: .heavy)).multilineTextAlignment(.center)
                    Text(L10n.text("Пополняй энергию, собирай подарки и усиливай награды.")).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity).padding(.vertical, 10)
                Button { state.perform { try await state.claimGift() } } label: {
                    RushCard {
                        HStack(spacing: 16) {
                            JewelIcon(symbol: "gift.fill", color: RushTheme.gold)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L10n.text("Ежедневный подарок")).font(.headline)
                                Text(state.economy?.dailyGiftAvailable == true ? L10n.text("+15 золота · до +1 искры") : L10n.text("Подарок уже получен сегодня")).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                    }
                }.buttonStyle(.plain).disabled(state.busy || state.economy?.dailyGiftAvailable != true)
                NavigationLink { DailyTipView() } label: {
                    FeatureTile(title: L10n.text("Совет дня"), detail: L10n.text("Полезная привычка с наградой"), symbol: "lightbulb.fill", color: RushTheme.gold)
                }.buttonStyle(.plain)
                NavigationLink { AvatarPickerView() } label: {
                    FeatureTile(title: L10n.text("Коллекция аватаров"), detail: L10n.text("Бесплатные образы, редкие аватары и своё фото"), symbol: "person.crop.circle.badge.plus", color: .purple)
                }.buttonStyle(.plain)
                reactions
                RushCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(L10n.text("Rush-искры")).font(.title2.bold())
                        Text(L10n.text("Энергия расходуется только в рейтинговых дуэлях. Обучение и вызовы друзей бесплатны.")).font(.footnote).foregroundStyle(.secondary)
                        ForEach(packs) { item in shopButton(item) }
                        if state.economy?.unlimitedEnergy == true {
                            Label(L10n.text("Безлимитная энергия активна"), systemImage: "infinity").foregroundStyle(.green)
                        }
                    }
                }
                NavigationLink { EconomyGuideView() } label: {
                    FeatureTile(title: L10n.text("Как работает экономика"), detail: L10n.text("Награды, опыт, серия и запас энергии"), symbol: "info.circle.fill", color: RushTheme.teal)
                }.buttonStyle(.plain)
                RushCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(L10n.text("Усиления")).font(.title2.bold())
                        shopButton(ShopItem(id: "reward-boost", title: L10n.text("Двойная награда · 3 дуэли"), price: 180))
                        shopButton(ShopItem(id: "streak-freeze", title: L10n.text("Защита серии · 7 дней"), price: 240))
                        if state.economy?.streakRepairAvailable == true {
                            shopButton(ShopItem(id: "streak-repair", title: L10n.text("Восстановить серию"), price: 120))
                        }
                        if let remaining = state.economy?.rewardBoostDuelsRemaining, remaining > 0 {
                            Text(L10n.text("Усиленных дуэлей осталось: \(remaining)")).font(.caption).foregroundStyle(.secondary)
                        }
                        if let until = state.economy?.duelStreakFreezeUntil, let date = parseDate(until), date > Date() {
                            Label(L10n.text("Серия защищена до \(date.formatted(date: .abbreviated, time: .omitted))"), systemImage: "shield.checkered")
                                .font(.caption).foregroundStyle(RushTheme.teal)
                        }
                    }
                }
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Магазин"))
            .task { await load() }.refreshable { await load() }
            .confirmationDialog(purchase.map { L10n.text("\($0.title) за \($0.price) золота?") } ?? L10n.text("Покупка"), isPresented: Binding(
                get: { purchase != nil }, set: { if !$0 { purchase = nil } }
            ), titleVisibility: .visible) {
                if let item = purchase {
                    Button(L10n.text("Купить за \(item.price) золота")) {
                        purchase = nil
                        guard state.requireGold(item.price) else { return }
                        state.perform { try await state.buyEconomy(item.id) }
                    }
                }
            }
    }
    private var reactions: some View {
        RushCard {
            VStack(alignment: .leading, spacing: 18) {
                Label(L10n.text("Реакции в чате"), systemImage: "face.smiling.fill").font(.title2.bold())
                Text(L10n.text("Открой за золото — используй в дуэлях на iOS и Android.")).font(.footnote).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(Array(ChatRules.premiumReactions.enumerated()), id: \.offset) { index, emoji in
                        let owned = ChatRules.freeReactions.contains(emoji) || ChatRules.unlocked(index, mask: state.economy?.chatReactionMask ?? 0)
                        let shortfall = max(0, ChatRules.reactionPrice - (state.economy?.gold ?? 0))
                        Button {
                            guard state.requireGold(ChatRules.reactionPrice) else { return }
                            purchase = ShopItem(id: "chat-reactions/\(index)", title: L10n.text("Реакция \(emoji)"), price: ChatRules.reactionPrice)
                        } label: {
                            VStack(spacing: 12) {
                                Text(emoji).font(.system(size: 48))
                                Label(owned ? L10n.text("Открыто") : shortfall > 0 ? L10n.text("Не хватает \(shortfall) золота") : L10n.text("150 золота"), systemImage: owned ? "checkmark.circle.fill" : "lock.fill").font(.caption.bold())
                                    .foregroundStyle(owned ? RushTheme.teal : shortfall > 0 ? RushTheme.accent : RushTheme.gold)
                            }.frame(maxWidth: .infinity).padding(18)
                                .background(RushTheme.gold.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
                        }.buttonStyle(.plain).disabled(owned || state.busy)
                    }
                }
            }
        }
    }
    private func shopButton(_ item: ShopItem) -> some View {
        let featured = item.id == "rush-packs/BOOST"
        let symbol = item.id.hasPrefix("rush-packs") ? "bolt.fill" : item.id == "reward-boost" ? "sparkles" : "flame.fill"
        let color = item.id.hasPrefix("rush-packs") ? RushTheme.teal : RushTheme.gold
        let block = shopBlock(item)
        return Button {
            if let block { state.error = block; return }
            purchase = item
        } label: {
            HStack(spacing: 14) {
                JewelIcon(symbol: symbol, color: color, size: 42)
                VStack(alignment: .leading, spacing: 5) {
                    if featured { Text(L10n.text("ВЫГОДНЫЙ ЗАПАС")).font(.caption2.bold()).tracking(1).foregroundStyle(RushTheme.teal) }
                    Text(item.title).font(.subheadline.bold()).foregroundStyle(.primary)
                    if let block {
                        Text(block).font(.caption).foregroundStyle(RushTheme.accent).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Label("\(item.price)", systemImage: "star.circle.fill").font(.subheadline.bold()).foregroundStyle(RushTheme.gold)
                    .padding(10).background(RushTheme.gold.opacity(0.1), in: Capsule())
            }.padding(14)
                .background(color.opacity(featured ? 0.10 : 0.035), in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(color.opacity(featured ? 0.45 : 0.1), lineWidth: featured ? 1.5 : 1))
        }.buttonStyle(.plain).disabled(state.busy)
            .opacity(block == nil ? 1 : 0.85)
    }
    private func shopBlock(_ item: ShopItem) -> String? {
        guard let economy = state.economy else {
            return L10n.text("Профиль ещё не загружен. Обновите экран и попробуйте снова.")
        }
        if item.id.hasPrefix("rush-packs") {
            if economy.unlimitedEnergy { return L10n.text("Безлимитная энергия уже активна. Искры покупать не нужно.") }
            if economy.rushCharges >= economy.maxRushCharges { return L10n.text("Запас искр уже полный.") }
        }
        if item.id == "reward-boost", (economy.rewardBoostDuelsRemaining ?? 0) > 6 {
            return L10n.text("Сейчас нельзя купить больше усиленных дуэлей.")
        }
        guard economy.gold >= item.price else {
            return L10n.text("Не хватает золота. Есть \(economy.gold), нужно \(item.price).")
        }
        return nil
    }
    private func load() async { do { try await state.loadProfile() } catch { state.error = error.localizedDescription } }
}

struct DailyTipView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @State private var tip = ""
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "lightbulb.fill").font(.system(size: 72)).foregroundStyle(RushTheme.gold)
                Text(L10n.text("Маленький шаг каждый день")).font(.title.bold())
                RushCard { Text(L10n.content(tip)).font(.title3).lineSpacing(8) }
                Button(state.economy?.dailyTipAvailable == true ? L10n.text("Прочитано · получить награду") : L10n.text("Совет сегодня уже прочитан")) {
                    state.perform {
                        let reward: LearningReward = try await state.api.call("users/economy/daily-tip", method: "POST")
                        state.notice = RewardNotice(title: L10n.text("Совет дня"), detail: L10n.text("+\(reward.goldAwarded) золота"))
                        try await state.loadProfile()
                    }
                }.buttonStyle(RushButtonStyle()).disabled(state.busy || state.economy?.dailyTipAvailable != true || tip.isEmpty)
            }.padding(24).frame(maxWidth: 600).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Совет дня"))
            .task {
                do {
                    guard let url = Bundle.main.url(forResource: "daily-tips", withExtension: "json") else { throw APIError.invalidResponse }
                    let tips = try JSONDecoder().decode([String].self, from: Data(contentsOf: url))
                    guard !tips.isEmpty else { throw APIError.invalidResponse }
                    let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
                    tip = tips[day % tips.count]
                } catch { state.error = error.localizedDescription }
            }
    }
}

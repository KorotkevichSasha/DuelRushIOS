import SwiftUI

struct StoreView: View {
    @EnvironmentObject private var state: AppState
    @State private var purchase: ShopItem?
    struct ShopItem: Identifiable {
        let id: String
        let title: String
        let price: Int
    }
    private let packs = [ShopItem(id: "rush-packs/POCKET", title: "+1 Rush-искра", price: 30),
                         ShopItem(id: "rush-packs/BOOST", title: "+3 Rush-искры", price: 70),
                         ShopItem(id: "rush-packs/VAULT", title: "+6 Rush-искр", price: 110)]
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                BalanceBar()
                if AppConfig.applePurchasesEnabled { AppleShopView(purchases: state.purchases) }
                else if AppConfig.commercePreviewEnabled {
                    NavigationLink { CommercePreviewView() } label: {
                        FeatureTile(title: "DuelRush Plus и золото", detail: "Попробуй покупки в демо · без списаний", symbol: "crown.fill", color: RushTheme.gold)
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
                    Text("Больше искр. Больше побед.").font(.system(.title, design: .rounded, weight: .heavy)).multilineTextAlignment(.center)
                    Text("Пополняй энергию, собирай подарки и усиливай награды.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity).padding(.vertical, 10)
                Button { state.perform { try await state.claimGift() } } label: {
                    RushCard {
                        HStack(spacing: 16) {
                            JewelIcon(symbol: "gift.fill", color: RushTheme.gold)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Ежедневный подарок").font(.headline)
                                Text(state.economy?.dailyGiftAvailable == true ? "+15 золота · до +1 искры" : "Подарок уже получен сегодня").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                    }
                }.buttonStyle(.plain).disabled(state.busy || state.economy?.dailyGiftAvailable != true)
                NavigationLink { DailyTipView() } label: {
                    FeatureTile(title: "Совет дня", detail: "Полезная привычка с наградой", symbol: "lightbulb.fill", color: RushTheme.gold)
                }.buttonStyle(.plain)
                NavigationLink { AvatarPickerView() } label: {
                    FeatureTile(title: "Коллекция аватаров", detail: "Бесплатные образы, редкие аватары и своё фото", symbol: "person.crop.circle.badge.plus", color: .purple)
                }.buttonStyle(.plain)
                reactions
                RushCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Rush-искры").font(.title2.bold())
                        Text("Энергия расходуется только в рейтинговых дуэлях. Обучение и вызовы друзей бесплатны.").font(.footnote).foregroundStyle(.secondary)
                        ForEach(packs) { item in shopButton(item) }
                        if state.economy?.unlimitedEnergy == true {
                            Label("Безлимитная энергия активна", systemImage: "infinity").foregroundStyle(.green)
                        }
                    }
                }
                NavigationLink { EconomyGuideView() } label: {
                    FeatureTile(title: "Как работает экономика", detail: "Награды, опыт, серия и запас энергии", symbol: "info.circle.fill", color: RushTheme.teal)
                }.buttonStyle(.plain)
                RushCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Усиления").font(.title2.bold())
                        shopButton(ShopItem(id: "reward-boost", title: "Двойная награда · 3 дуэли", price: 180))
                        shopButton(ShopItem(id: "streak-freeze", title: "Защита серии · 7 дней", price: 240))
                        if state.economy?.streakRepairAvailable == true {
                            shopButton(ShopItem(id: "streak-repair", title: "Восстановить серию", price: 120))
                        }
                        if let remaining = state.economy?.rewardBoostDuelsRemaining, remaining > 0 {
                            Text("Усиленных дуэлей осталось: \(remaining)").font(.caption).foregroundStyle(.secondary)
                        }
                        if let until = state.economy?.duelStreakFreezeUntil, let date = parseDate(until), date > Date() {
                            Label("Серия защищена до \(date.formatted(date: .abbreviated, time: .omitted))", systemImage: "shield.checkered")
                                .font(.caption).foregroundStyle(RushTheme.teal)
                        }
                    }
                }
            }.padding(20).frame(maxWidth: 760).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Магазин")
            .task { await load() }.refreshable { await load() }
            .confirmationDialog(purchase.map { "\($0.title) за \($0.price) золота?" } ?? "Покупка", isPresented: Binding(
                get: { purchase != nil }, set: { if !$0 { purchase = nil } }
            ), titleVisibility: .visible) {
                if let item = purchase {
                    Button("Купить за \(item.price) золота") {
                        purchase = nil
                        state.perform { try await state.buyEconomy(item.id) }
                    }
                }
            }
    }
    private var reactions: some View {
        RushCard {
            VStack(alignment: .leading, spacing: 18) {
                Label("Реакции в чате", systemImage: "face.smiling.fill").font(.title2.bold())
                Text("Открой за золото — используй в дуэлях на iOS и Android.").font(.footnote).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(Array(ChatRules.premiumReactions.enumerated()), id: \.offset) { index, emoji in
                        let owned = ChatRules.freeReactions.contains(emoji) || ChatRules.unlocked(index, mask: state.economy?.chatReactionMask ?? 0)
                        Button {
                            purchase = ShopItem(id: "chat-reactions/\(index)", title: "Реакция \(emoji)", price: ChatRules.reactionPrice)
                        } label: {
                            VStack(spacing: 12) {
                                Text(emoji).font(.system(size: 48))
                                Label(owned ? "Открыто" : "150 золота", systemImage: owned ? "checkmark.circle.fill" : "lock.fill").font(.caption.bold())
                                    .foregroundStyle(owned ? RushTheme.teal : RushTheme.gold)
                            }.frame(maxWidth: .infinity).padding(18)
                                .background(RushTheme.gold.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
                        }.buttonStyle(.plain).disabled(owned || state.busy || (state.economy?.gold ?? 0) < ChatRules.reactionPrice)
                    }
                }
            }
        }
    }
    private func shopButton(_ item: ShopItem) -> some View {
        let featured = item.id == "rush-packs/BOOST"
        let symbol = item.id.hasPrefix("rush-packs") ? "bolt.fill" : item.id == "reward-boost" ? "sparkles" : "flame.fill"
        let color = item.id.hasPrefix("rush-packs") ? RushTheme.teal : RushTheme.gold
        return Button { purchase = item } label: {
            HStack(spacing: 14) {
                JewelIcon(symbol: symbol, color: color, size: 42)
                VStack(alignment: .leading, spacing: 5) {
                    if featured { Text("ВЫГОДНЫЙ ЗАПАС").font(.caption2.bold()).tracking(1).foregroundStyle(RushTheme.teal) }
                    Text(item.title).font(.subheadline.bold()).foregroundStyle(.primary)
                }
                Spacer(minLength: 0)
                Label("\(item.price)", systemImage: "star.circle.fill").font(.subheadline.bold()).foregroundStyle(RushTheme.gold)
                    .padding(10).background(RushTheme.gold.opacity(0.1), in: Capsule())
            }.padding(14)
                .background(color.opacity(featured ? 0.10 : 0.035), in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(color.opacity(featured ? 0.45 : 0.1), lineWidth: featured ? 1.5 : 1))
        }.buttonStyle(.plain).disabled(state.busy || !canBuy(item))
            .opacity((state.economy?.gold ?? 0) < item.price ? 0.55 : 1)
    }
    private func canBuy(_ item: ShopItem) -> Bool {
        guard let economy = state.economy, economy.gold >= item.price else { return false }
        if item.id.hasPrefix("rush-packs") { return !economy.unlimitedEnergy && economy.rushCharges < economy.maxRushCharges }
        if item.id == "reward-boost" { return (economy.rewardBoostDuelsRemaining ?? 0) <= 6 }
        return true
    }
    private func load() async { do { try await state.loadProfile() } catch { state.error = error.localizedDescription } }
}

struct DailyTipView: View {
    @EnvironmentObject private var state: AppState
    @State private var tip = ""
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "lightbulb.fill").font(.system(size: 72)).foregroundStyle(RushTheme.gold)
                Text("Маленький шаг каждый день").font(.title.bold())
                RushCard { Text(tip).font(.title3).lineSpacing(8) }
                Button(state.economy?.dailyTipAvailable == true ? "Прочитано · получить награду" : "Совет сегодня уже прочитан") {
                    state.perform {
                        let reward: LearningReward = try await state.api.call("users/economy/daily-tip", method: "POST")
                        state.notice = RewardNotice(title: "Совет дня", detail: "+\(reward.goldAwarded) золота")
                        try await state.loadProfile()
                    }
                }.buttonStyle(RushButtonStyle()).disabled(state.busy || state.economy?.dailyTipAvailable != true || tip.isEmpty)
            }.padding(24).frame(maxWidth: 600).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle("Совет дня")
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

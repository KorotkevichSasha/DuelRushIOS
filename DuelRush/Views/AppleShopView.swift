import SwiftUI
import StoreKit

struct AppleShopView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @ObservedObject var purchases: ApplePurchases
    var body: some View {
        let _ = interfaceLanguage
        RushCard {
            VStack(alignment: .leading, spacing: 16) {
                Label(L10n.text("Золото и безлимитная энергия"), systemImage: "sparkles").font(.title2.bold())
                ForEach(purchases.products) { product in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(product.displayName).font(.headline)
                        Text(product.description).font(.footnote).foregroundStyle(.secondary)
                        Button("\(product.displayPrice)\(product.type == .autoRenewable ? L10n.text(" / месяц") : "")") {
                            Task { await purchases.purchase(product) }
                        }.buttonStyle(RushButtonStyle()).disabled(purchases.busy)
                    }.padding(.vertical, 6)
                }
                if purchases.products.isEmpty { Text(L10n.text("Предложения пока недоступны.")).foregroundStyle(.secondary) }
                Button(L10n.text("Восстановить покупки")) { Task { await purchases.restore() } }.buttonStyle(SoftButtonStyle()).disabled(purchases.busy)
                Link(L10n.text("Управлять подпиской Apple"), destination: AppConfig.subscriptionsURL)
                if purchases.busy { ProgressView(L10n.text("Проверяем покупку…")) }
                if let message = purchases.message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                Text(L10n.text("Месячная подписка продлевается автоматически. Управление и отмена доступны в настройках Apple Account.")).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Link(L10n.text("Условия"), destination: AppConfig.termsURL)
                    Spacer()
                    Link(L10n.text("Конфиденциальность"), destination: AppConfig.privacyURL)
                }.font(.caption)
            }
        }
    }
}

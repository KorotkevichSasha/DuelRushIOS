import SwiftUI
import StoreKit

struct AppleShopView: View {
    @ObservedObject var purchases: ApplePurchases
    var body: some View {
        RushCard {
            VStack(alignment: .leading, spacing: 16) {
                Label("Золото и безлимитная энергия", systemImage: "sparkles").font(.title2.bold())
                ForEach(purchases.products) { product in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(product.displayName).font(.headline)
                        Text(product.description).font(.footnote).foregroundStyle(.secondary)
                        Button("\(product.displayPrice)\(product.type == .autoRenewable ? " / месяц" : "")") {
                            Task { await purchases.purchase(product) }
                        }.buttonStyle(RushButtonStyle()).disabled(purchases.busy)
                    }.padding(.vertical, 6)
                }
                if purchases.products.isEmpty { Text("Предложения пока недоступны.").foregroundStyle(.secondary) }
                Button("Восстановить покупки") { Task { await purchases.restore() } }.buttonStyle(SoftButtonStyle()).disabled(purchases.busy)
                Link("Управлять подпиской Apple", destination: AppConfig.subscriptionsURL)
                if purchases.busy { ProgressView("Проверяем покупку…") }
                if let message = purchases.message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                Text("Месячная подписка продлевается автоматически. Управление и отмена доступны в настройках Apple Account.").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Link("Условия", destination: AppConfig.termsURL)
                    Spacer()
                    Link("Конфиденциальность", destination: AppConfig.privacyURL)
                }.font(.caption)
            }
        }
    }
}

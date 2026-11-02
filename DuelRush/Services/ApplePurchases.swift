import SwiftUI
import StoreKit

private struct AppleDelivery: Decodable {
    let transactionId: String
    let productId: String
    let economy: Economy
}

enum ApplePurchaseError: LocalizedError {
    case disabled, unverified, anotherAccount, unexpectedDelivery
    var errorDescription: String? {
        switch self {
        case .disabled: return L10n.text("Покупки Apple пока недоступны.")
        case .unverified: return L10n.text("Не удалось подтвердить подлинность покупки Apple.")
        case .anotherAccount: return L10n.text("Эта покупка связана с другим аккаунтом DuelRush. Войдите в него для восстановления.")
        case .unexpectedDelivery: return L10n.text("Сервер не подтвердил выдачу покупки. Она будет проверена повторно.")
        }
    }
}

@MainActor
final class ApplePurchases: ObservableObject {
    @Published private(set) var products: [Product] = []
    @Published private(set) var busy = false
    @Published var message: String?
    private let api: APIClient
    private let onEconomy: (Economy) -> Void
    private var account: UUID?
    private var listener: Task<Void, Never>?
    private var bootstrap: Task<Void, Never>?
    private var inFlight: Set<UInt64> = []

    init(api: APIClient, onEconomy: @escaping (Economy) -> Void) {
        self.api = api; self.onEconomy = onEconomy
    }

    func start(accountID: UUID) {
        guard AppConfig.applePurchasesEnabled else { return }
        guard account != accountID || listener == nil else { return }
        stop()
        account = accountID
        listener = Task { [weak self] in
            for await update in StoreKit.Transaction.updates {
                guard let self, !Task.isCancelled else { return }
                do { try await self.deliver(update) }
                catch { self.message = error.localizedDescription }
            }
        }
        bootstrap = Task { [weak self] in
            guard let self else { return }
            do {
                self.products = try await Product.products(for: AppConfig.appleProductIDs)
                    .sorted { $0.price < $1.price }
                for await transaction in StoreKit.Transaction.unfinished {
                    try Task.checkCancellation()
                    try await self.deliver(transaction)
                }
                for await entitlement in StoreKit.Transaction.currentEntitlements {
                    try Task.checkCancellation()
                    try await self.deliver(entitlement)
                }
            } catch is CancellationError { }
            catch { self.message = error.localizedDescription }
        }
    }

    func purchase(_ product: Product) async {
        guard !busy else { return }
        guard AppConfig.applePurchasesEnabled, let account else {
            message = ApplePurchaseError.disabled.localizedDescription; return
        }
        busy = true; message = nil
        defer { busy = false }
        do {
            let result = try await product.purchase(options: [.appAccountToken(account)])
            switch result {
            case .success(let verification):
                try await deliver(verification)
                message = L10n.text("Покупка подтверждена, баланс обновлён.")
            case .pending:
                message = L10n.text("Покупка ожидает подтверждения Apple. Награда появится после одобрения.")
            case .userCancelled: break
            @unknown default: throw ApplePurchaseError.unexpectedDelivery
            }
        } catch { message = error.localizedDescription }
    }

    func restore() async {
        guard !busy, AppConfig.applePurchasesEnabled else { return }
        busy = true; message = nil
        defer { busy = false }
        do {
            try await AppStore.sync()
            for await transaction in StoreKit.Transaction.unfinished { try await deliver(transaction) }
            for await entitlement in StoreKit.Transaction.currentEntitlements { try await deliver(entitlement) }
            message = L10n.text("Покупки проверены. Активные подписки восстановлены.")
        } catch { message = error.localizedDescription }
    }

    private func deliver(_ verification: VerificationResult<StoreKit.Transaction>) async throws {
        guard AppConfig.applePurchasesEnabled, let account else { throw ApplePurchaseError.disabled }
        guard case .verified(let transaction) = verification else { throw ApplePurchaseError.unverified }
        guard AppConfig.appleProductIDs.contains(transaction.productID) else { return }
        guard transaction.appAccountToken == account else { throw ApplePurchaseError.anotherAccount }
        guard !inFlight.contains(transaction.id) else { return }
        inFlight.insert(transaction.id)
        defer { inFlight.remove(transaction.id) }
        let delivery: AppleDelivery = try await api.call("users/economy/apple-transactions", method: "POST",
            body: ["signedTransactionInfo": verification.jwsRepresentation])
        guard self.account == account, delivery.transactionId == String(transaction.id),
              delivery.productId == transaction.productID else { throw ApplePurchaseError.unexpectedDelivery }
        onEconomy(delivery.economy)
        // Finish only AFTER the server commits an idempotent grant/revocation. Failed delivery stays unfinished.
        await transaction.finish()
    }

    func stop() {
        listener?.cancel(); listener = nil
        bootstrap?.cancel(); bootstrap = nil
        account = nil; products = []; busy = false; message = nil
    }
}

import Foundation

// A local test ledger. It never changes Economy, verifies a receipt, or grants server entitlements.
struct CommercePreview: Codable, Equatable {
    enum Product: String, CaseIterable, Codable, Identifiable {
        case gold100 = "gold_100", gold550 = "gold_550", gold1200 = "gold_1200"
        case monthly = "unlimited_energy_monthly"
        var id: String { rawValue }
        var gold: Int {
            switch self { case .gold100: return 100; case .gold550: return 550; case .gold1200: return 1200; case .monthly: return 0 }
        }
        var title: String { self == .monthly ? L10n.text("DuelRush Plus · месяц") : L10n.text("\(gold) золота") }
    }
    private(set) var gold = 300
    private(set) var reactionMask = 0
    private(set) var subscriptionUntil: Date?
    private(set) var transactions: [UUID] = []
    func subscribed(at now: Date = Date()) -> Bool { (subscriptionUntil ?? .distantPast) > now }
    mutating func purchase(_ product: Product, transactionID: UUID = UUID(), now: Date = Date()) {
        guard !transactions.contains(transactionID) else { return }
        transactions.append(transactionID)
        gold += product.gold
        if product == .monthly {
            subscriptionUntil = Calendar(identifier: .gregorian).date(byAdding: .month, value: 1, to: max(subscriptionUntil ?? now, now))
        }
    }
    @discardableResult
    mutating func unlockReaction(_ index: Int) -> Bool {
        guard ChatRules.premiumReactions.indices.contains(index) else { return false }
        if ChatRules.unlocked(index, mask: reactionMask) { return true }
        guard gold >= ChatRules.reactionPrice else { return false }
        gold -= ChatRules.reactionPrice; reactionMask |= 1 << index
        return true
    }
    mutating func expireSubscription() { subscriptionUntil = nil }
}

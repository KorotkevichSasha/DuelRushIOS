import SwiftUI

struct DuelChatView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var workout: Workout
    @ObservedObject var chat: DuelChatController
    @AppStorage("duelrush.chat.rules.v1") private var acceptedRules = false
    @State private var draft = ""
    @State private var blockConfirmation = false
    @State private var buyingReaction: Int?
    @State private var purchasing = false
    private var opponent: DuelPlayer? { workout.opponent(ownID: state.profile?.id) }
    private var isLocal: Bool { workout.offlineOpponent != nil || opponent?.virtualPlayer == true }
    private var canSend: Bool { !chat.blocked && !workout.settled && !workout.preparing && !purchasing }

    var body: some View {
        let _ = interfaceLanguage
        NavigationStack {
            VStack(spacing: 0) {
                if !acceptedRules { ChatRulesContent { acceptedRules = true } }
                else if chat.blocked {
                    ContentUnavailableView(L10n.text("Игрок заблокирован"), systemImage: "hand.raised.fill", description: Text(L10n.text("Чат с этим игроком недоступен.")))
                } else { conversation }
            }
            .background(RushTheme.background)
            .navigationTitle(opponent?.username ?? workout.offlineOpponent?.name ?? L10n.text("Чат дуэли"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(L10n.text("Закрыть")) { dismiss() } }
                if !isLocal, opponent != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(L10n.text("Заблокировать"), systemImage: "hand.raised") { blockConfirmation = true }
                    }
                }
            }
            .confirmationDialog(L10n.text("Заблокировать игрока?"), isPresented: $blockConfirmation, titleVisibility: .visible) {
                Button(L10n.text("Заблокировать"), role: .destructive) {
                    if let opponent { Task { await chat.block(opponentID: opponent.userId, api: state.api) } }
                }
            } message: { Text(L10n.text("Игрок не сможет писать тебе. Текущая дуэль продолжится.")) }
            .confirmationDialog(L10n.text("Открыть реакцию за \(ChatRules.reactionPrice) золота?"), isPresented: Binding(
                get: { buyingReaction != nil }, set: { if !$0 { buyingReaction = nil } }), titleVisibility: .visible) {
                if let index = buyingReaction {
                    Button(L10n.text("Купить за \(ChatRules.reactionPrice) золота")) {
                        buyingReaction = nil
                        guard state.requireGold(ChatRules.reactionPrice) else { return }
                        purchasing = true
                        Task {
                            defer { purchasing = false }
                            do { state.economy = try await state.api.call("users/economy/chat-reactions/\(index)", method: "POST") }
                            catch { chat.error = error.localizedDescription }
                        }
                    }.disabled(purchasing)
                }
            }
        }
        .onAppear { chat.setVisible(acceptedRules) }
        .onDisappear { chat.setVisible(false) }
        .onChange(of: acceptedRules) { _, value in chat.setVisible(value) }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
    }

    private var conversation: some View {
        VStack(spacing: 12) {
            Text(isLocal ? L10n.text("Это виртуальный соперник. Сообщения остаются здесь, ответов от человека не будет.") : L10n.text("Таймер дуэли продолжает идти, пока открыт чат."))
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 20).padding(.top, 8)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if chat.messages.isEmpty { Text(L10n.text("Пожелай сопернику удачи 👋")).foregroundStyle(.secondary).padding(.top, 40) }
                        ForEach(chat.messages) { message in bubble(message).id(message.id) }
                    }.padding(20)
                }
                .onChange(of: chat.messages.last?.id, initial: true) { _, value in
                    if let value { withAnimation { proxy.scrollTo(value, anchor: .bottom) } }
                }
            }
            if let error = chat.error { Text(error).font(.caption).foregroundStyle(RushTheme.accent).padding(.horizontal) }
            if workout.settled { Label(L10n.text("Дуэль завершена. Чат доступен для чтения."), systemImage: "checkmark.seal").font(.caption).padding() }
            else { composer }
        }
    }

    private func bubble(_ message: DuelChatMessage) -> some View {
        let mine = message.senderId == state.profile?.id
        return HStack {
            if mine { Spacer(minLength: 48) }
            Text(ChatRules.clean(message.text))
                .font(message.reaction ? .system(size: 38) : .body)
                .padding(14)
                .background(mine ? RushTheme.teal.opacity(0.13) : RushTheme.card, in: RoundedRectangle(cornerRadius: 20))
                .contextMenu {
                    if !mine && !isLocal {
                        Button(L10n.text("Пожаловаться"), systemImage: "flag") { Task { await chat.report(message, api: state.api) } }
                    }
                }
                .accessibilityLabel("\(mine ? L10n.text("Ты") : L10n.text("Соперник")): \(ChatRules.clean(message.text))")
            if !mine { Spacer(minLength: 48) }
        }
    }

    private var composer: some View {
        VStack(spacing: 12) {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(ChatRules.freeReactions, id: \.self) { reaction in
                        Button(reaction) { send(reaction, reaction: true) }.font(.title).padding(8)
                    }
                    ForEach(Array(ChatRules.premiumReactions.enumerated()), id: \.offset) { index, reaction in
                        let unlocked = ChatRules.freeReactions.contains(reaction) || ChatRules.unlocked(index, mask: state.economy?.chatReactionMask ?? 0)
                        Button {
                            if unlocked { send(reaction, reaction: true) }
                            else if state.requireGold(ChatRules.reactionPrice) { buyingReaction = index }
                        } label: {
                            VStack(spacing: 2) {
                                Text(reaction).font(.title)
                                if !unlocked { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(RushTheme.gold) }
                            }.padding(8).background(RushTheme.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                        }.accessibilityLabel(unlocked ? reaction : L10n.text("\(reaction), открыть за 150 золота"))
                    }
                }.padding(.horizontal, 20)
            }.disabled(!canSend || chat.sending || context.date < chat.nextSendAt)
            }
            HStack(alignment: .bottom, spacing: 12) {
                TextField(L10n.text("Сообщение"), text: $draft, axis: .vertical).lineLimit(1...4)
                    .padding(14).background(RushTheme.card, in: RoundedRectangle(cornerRadius: 18))
                    .onChange(of: draft) { _, value in
                        if value.utf16.count > 280 { draft = ChatRules.limit(value) }
                    }
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    Button { send(draft, reaction: false) } label: {
                        Image(systemName: chat.sending ? "ellipsis" : "arrow.up").font(.headline).padding(16)
                            .foregroundStyle(.white).background(RushTheme.teal, in: Circle())
                    }.disabled(!canSend || chat.sending || context.date < chat.nextSendAt || !ChatRules.valid(draft))
                        .accessibilityLabel(L10n.text("Отправить сообщение"))
                }
            }.padding(.horizontal, 20)
            HStack { Text("\(draft.utf16.count)/280"); Spacer(); Text(L10n.text("Без спама — пауза 2 секунды")) }
                .font(.caption2).foregroundStyle(.secondary).padding(.horizontal, 20)
        }.padding(.bottom, 12).disabled(!canSend)
    }

    private func send(_ text: String, reaction: Bool) {
        guard canSend else { return }
        Task {
            let sent = await chat.send(text, reaction: reaction, api: state.api)
            if sent, !reaction, draft == text { draft = "" }
        }
    }
}

@MainActor
final class ChatRulesCoordinator: ObservableObject {
    @Published var presented = false
    private var pending: (() -> Void)?
    private let key = "duelrush.chat.rules.v1"

    func run(_ action: @escaping () -> Void) {
        if UserDefaults.standard.bool(forKey: key) {
            action()
        } else {
            pending = action
            presented = true
        }
    }

    func accept() {
        UserDefaults.standard.set(true, forKey: key)
        let action = pending
        pending = nil
        presented = false
        action?()
    }

    func cancel() { pending = nil }
}

struct ChatRulesContent: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    let accept: () -> Void
    var body: some View {
        let _ = interfaceLanguage
        VStack(spacing: 22) {
            JewelIcon(symbol: "bubble.left.and.bubble.right.fill", color: RushTheme.teal, size: 90)
            Text(L10n.text("Хорошая игра начинается с уважения")).font(.title2.bold()).multilineTextAlignment(.center)
            Text(L10n.text("Без оскорблений, спама и личных данных. Сообщение можно отправить модератору долгим нажатием. Игрока можно заблокировать."))
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button(L10n.text("Понятно, продолжить"), action: accept).buttonStyle(RushButtonStyle())
        }.padding(28).frame(maxHeight: .infinity).background(RushTheme.background)
    }
}

struct ChatRulesSheet: View {
    let accept: () -> Void
    var body: some View {
        NavigationStack { ChatRulesContent(accept: accept) }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
    }
}

extension View {
    func chatRules(_ rules: ChatRulesCoordinator) -> some View {
        sheet(isPresented: Binding(get: { rules.presented }, set: { rules.presented = $0 }), onDismiss: { rules.cancel() }) {
            ChatRulesSheet { rules.accept() }
        }
    }
}

import SwiftUI

@MainActor
final class DuelChatController: ObservableObject {
    @Published private(set) var messages: [DuelChatMessage] = []
    @Published private(set) var unread = 0
    @Published private(set) var sending = false
    @Published private(set) var blocked = false
    @Published var error: String?
    @Published private(set) var nextSendAt = Date.distantPast
    private var poll: Task<Void, Never>?
    private var generation = UUID()
    private var ownID = ""
    private var duelID = ""
    private var local = false
    private var botReply: Task<Void, Never>?
    private var lastReadID: Int64 = 0
    private var visible = false
    private var readKey: String { "duelrush.chat.read.\(ownID).\(duelID)" }

    func configure(duelID: String, ownID: String, local: Bool) {
        guard self.duelID != duelID || self.ownID != ownID else { return }
        stop()
        self.duelID = duelID; self.ownID = ownID; self.local = local
        messages = []; unread = 0; blocked = false; error = nil
        lastReadID = Int64(UserDefaults.standard.integer(forKey: readKey))
    }

    func start(api: APIClient) {
        guard !local, !blocked, poll == nil, !duelID.isEmpty else { return }
        let currentGeneration = generation
        poll = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.generation == currentGeneration else { return }
                do {
                    let values: [DuelChatMessage] = try await api.call("duels/\(self.duelID)/chat")
                    guard self.generation == currentGeneration, !Task.isCancelled else { return }
                    self.messages = values.sorted { $0.id < $1.id }
                    self.updateUnread()
                } catch is CancellationError { return }
                catch { /* Polling cannot interrupt the duel or discard the last history. */ }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
    }

    func setVisible(_ value: Bool) {
        visible = value
        updateUnread()
    }

    private func updateUnread() {
        if visible {
            lastReadID = max(lastReadID, messages.map(\.id).max() ?? 0)
            UserDefaults.standard.set(Int(lastReadID), forKey: readKey)
        }
        unread = ChatRules.unread(messages, ownID: ownID, lastReadID: lastReadID)
    }

    @discardableResult
    func send(_ value: String, reaction: Bool, api: APIClient) async -> Bool {
        guard !sending, !blocked, Date() >= nextSendAt, ChatRules.valid(value) else { return false }
        let currentGeneration = generation
        let text = ChatRules.clean(value)
        sending = true; error = nil
        defer { sending = false }
        do {
            let message: DuelChatMessage
            if local {
                message = DuelChatMessage(id: (messages.map(\.id).max() ?? 0) + 1,
                    senderId: ownID, text: text, reaction: reaction, createdAt: ISO8601DateFormatter().string(from: Date()))
            } else {
                let payload = try JSONEncoder().encode(DuelChatRequest(text: text, reaction: reaction))
                message = try await api.postJSON("duels/\(duelID)/chat", data: payload)
            }
            guard generation == currentGeneration else { return false }
            if !messages.contains(where: { $0.id == message.id }) { messages.append(message) }
            messages.sort { $0.id < $1.id }
            nextSendAt = Date().addingTimeInterval(2)
            updateUnread()
            if local {
                botReply?.cancel()
                botReply = Task { [weak self] in
                    do { try await Task.sleep(for: .milliseconds(1400)) } catch { return }
                    guard let self, self.generation == currentGeneration, !Task.isCancelled else { return }
                    self.messages.append(DuelChatMessage(id: (self.messages.map(\.id).max() ?? 0) + 1,
                        senderId: "local-training-bot", text: reaction && ChatRules.freeReactions.contains(text) ? text : "👍",
                        reaction: true, createdAt: ISO8601DateFormatter().string(from: Date())))
                    self.updateUnread()
                }
            }
            return true
        } catch {
            if generation == currentGeneration { self.error = error.localizedDescription }
            return false
        }
    }

    func report(_ message: DuelChatMessage, api: APIClient) async {
        guard !local, message.senderId != ownID else { return }
        do { try await api.empty("duels/\(duelID)/chat/\(message.id)/report"); error = L10n.text("Жалоба отправлена модератору.") }
        catch { self.error = error.localizedDescription }
    }

    func block(opponentID: String, api: APIClient) async {
        guard !local else { return }
        do {
            try await api.empty("relationships/blocks", body: ["toUserId": opponentID])
            blocked = true; unread = 0; stop()
        } catch { self.error = error.localizedDescription }
    }

    func stop() {
        botReply?.cancel(); botReply = nil
        generation = UUID(); poll?.cancel(); poll = nil
    }
}

import SwiftUI

struct FriendsView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @StateObject private var rules = ChatRulesCoordinator()
    @Environment(\.scenePhase) private var scenePhase
    @State private var query = ""
    @State private var difficulty = "MEDIUM"
    @State private var reportUser: Friend?
    @State private var reportReason = ""
    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                NavigationLink { FriendInviteView() } label: {
                    FeatureTile(title: L10n.text("Пригласить по ссылке"), detail: L10n.text("Поделиться приглашением или принять ссылку друга"), symbol: "link", color: RushTheme.teal)
                }.buttonStyle(.plain)
                RushCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Label(L10n.text("Найти друга"), systemImage: "person.badge.plus").font(.title3.bold())
                        RushField(L10n.text("Никнейм игрока"), symbol: "magnifyingglass") {
                            TextField(L10n.text("Введите минимум 2 символа"), text: $query).textInputAutocapitalization(.never).autocorrectionDisabled()
                        }
                        Button(L10n.text("Найти игрока"), systemImage: "magnifyingglass") { state.perform { try await state.searchUsers(query.trimmingCharacters(in: .whitespacesAndNewlines)) } }
                            .buttonStyle(RushButtonStyle()).disabled(state.busy || query.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
                        ForEach(state.searchResults) { friend in
                            VStack(spacing: 12) {
                                player(friend.username, avatar: friend.avatarUrl, detail: L10n.text("\(friend.points) рейтинга"))
                                HStack {
                                    Button(state.friends.contains { $0.id == friend.id } ? L10n.text("Уже в друзьях") : state.outgoing.contains { $0.toUserId == friend.id } ? L10n.text("Заявка отправлена") : L10n.text("Добавить в друзья"), systemImage: "person.badge.plus") {
                                        state.perform {
                                            try await state.api.empty("relationships/friend-requests", body: ["toUserId": friend.id])
                                            try await state.loadFriends()
                                        }
                                    }.buttonStyle(SoftButtonStyle()).disabled(state.busy || state.friends.contains { $0.id == friend.id } || state.outgoing.contains { $0.toUserId == friend.id })
                                    Spacer(); userMenu(friend)
                                }
                            }.padding(.top, 8)
                        }
                    }
                }
                if !state.challenges.isEmpty {
                    sectionTitle(L10n.text("Вызовы на дуэль"), count: state.challenges.count, symbol: "bolt.shield.fill")
                    ForEach(state.challenges) { challenge in
                        RushCard {
                            VStack(alignment: .leading, spacing: 16) {
                                Label(challenge.challengerUsername, systemImage: "bolt.shield.fill").font(.headline)
                                Text(L10n.text("Приглашает сыграть · \(difficultyLabel(challenge.difficulty))")).font(.subheadline).foregroundStyle(.secondary)
                                HStack {
                                    Button(L10n.text("Играть"), systemImage: "play.fill") {
                                        rules.run { state.perform { try await state.respond(challenge, accept: true) } }
                                    }.buttonStyle(SoftButtonStyle())
                                    Button(L10n.text("Отклонить"), systemImage: "xmark") { state.perform { try await state.respond(challenge, accept: false) } }.buttonStyle(SoftButtonStyle(color: RushTheme.accent))
                                }.disabled(state.busy || state.searching || state.workout != nil || state.savedWorkout != nil)
                            }
                        }
                    }
                }
                if !state.incoming.isEmpty {
                    sectionTitle(L10n.text("Хотят дружить"), count: state.incoming.count, symbol: "person.badge.plus")
                    ForEach(state.incoming) { request in
                        RushCard {
                            VStack(spacing: 16) {
                                player(request.fromUsername, avatar: request.fromAvatarUrl, detail: L10n.text("Новая заявка в друзья"))
                                HStack {
                                    Button(L10n.text("Добавить"), systemImage: "checkmark") { respond(request, action: "ACCEPT") }.buttonStyle(SoftButtonStyle())
                                    Button(L10n.text("Отклонить"), systemImage: "xmark") { respond(request, action: "REJECT") }.buttonStyle(SoftButtonStyle(color: RushTheme.accent))
                                }.frame(maxWidth: .infinity, alignment: .leading).disabled(state.busy)
                            }
                        }
                    }
                }
                if !state.outgoing.isEmpty {
                    sectionTitle(L10n.text("Ожидают ответа"), count: state.outgoing.count, symbol: "paperplane.fill")
                    ForEach(state.outgoing) { request in
                        RushCard {
                            VStack(alignment: .leading, spacing: 14) {
                                player(request.toUsername, avatar: request.toAvatarUrl, detail: L10n.text("Ты отправил заявку в друзья"))
                                Button(L10n.text("Отменить заявку"), systemImage: "xmark") {
                                    state.perform { try await state.api.empty("relationships/friend-requests/\(request.id)", method: "DELETE"); try await state.loadFriends() }
                                }.buttonStyle(SoftButtonStyle(color: RushTheme.accent)).disabled(state.busy)
                            }
                        }
                    }
                }
                sectionTitle(L10n.text("Твои друзья"), count: state.friends.count, symbol: "person.2.fill")
                if !state.friends.isEmpty {
                    Text(L10n.text("Сложность дуэли с другом")).font(.caption.bold()).foregroundStyle(.secondary)
                    DifficultyPicker(difficulty: $difficulty)
                }
                ForEach(state.friends) { friend in
                    RushCard {
                        VStack(spacing: 16) {
                            player(friend.username, avatar: friend.avatarUrl, detail: L10n.text("\(friend.points) рейтинга"))
                            HStack {
                                Button(L10n.text("Вызвать на дуэль"), systemImage: "bolt.shield.fill") {
                                    rules.run { state.perform { try await state.challenge(friend, difficulty: difficulty) } }
                                }
                                    .buttonStyle(SoftButtonStyle()).disabled(state.busy || state.searching || state.hasActiveInvitation || state.workout != nil || state.savedWorkout != nil)
                                Spacer(); userMenu(friend)
                            }
                        }
                    }
                }
                if state.friends.isEmpty { EmptyMessage(title: L10n.text("Вместе интереснее"), symbol: "person.2.fill", detail: L10n.text("Найди друга по никнейму и отправь первую заявку.")) }
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.scrollDismissesKeyboard(.interactively).background(RushTheme.background).navigationTitle(L10n.text("Друзья"))
            .chatRules(rules)
            .task { await load() }.refreshable { await load() }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(5)) } catch { return }
                    guard state.signedIn else { return }
                    if state.busy || state.workout != nil { continue }
                    // Keep invitations current while this screen is visible, even without a socket.
                    do { try await state.refreshChallenges() }
                    catch is CancellationError { return }
                    catch { /* Preserve the last list during temporary connection failures. */ }
                }
            }
            .alert(L10n.text("Пожаловаться на игрока"), isPresented: Binding(get: { reportUser != nil }, set: { if !$0 { reportUser = nil } })) {
                TextField(L10n.text("Причина (до 80 символов)"), text: $reportReason)
                Button(L10n.text("Отправить")) {
                    guard let user = reportUser else { return }
                    let reason = reportReason.trimmingCharacters(in: .whitespacesAndNewlines)
                    reportUser = nil
                    state.perform {
                        try await state.api.empty("relationships/reports", body: ["reportedUserId": user.id, "reason": reason])
                        state.notice = RewardNotice(title: L10n.text("Жалоба отправлена"), detail: L10n.text("Спасибо. Обращение передано модератору."))
                    }
                }.disabled(reportReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || reportReason.count > 80)
                Button(L10n.text("Отмена"), role: .cancel) { reportUser = nil }
            } message: { Text(L10n.text("Опишите нарушение.")) }
    }
    private func player(_ name: String, avatar: String?, detail: String) -> some View {
        HStack(spacing: 14) {
            AvatarImage(path: avatar, size: 48)
            VStack(alignment: .leading, spacing: 6) { Text(name).font(.headline); Text(detail).font(.caption).foregroundStyle(.secondary) }
            Spacer()
        }
    }
    private func sectionTitle(_ title: String, count: Int, symbol: String) -> some View {
        HStack { Label(title, systemImage: symbol).font(.title3.bold()); Spacer(); Text("\(count)").font(.subheadline.bold()).foregroundStyle(.secondary) }
    }
    private func userMenu(_ user: Friend) -> some View {
        Menu {
            Button(L10n.text("Пожаловаться")) { reportReason = ""; reportUser = user }
            Button(L10n.text("Заблокировать"), role: .destructive) {
                state.perform {
                    try await state.api.empty("relationships/blocks", body: ["toUserId": user.id])
                    state.searchResults.removeAll { $0.id == user.id }
                    try await state.loadFriends()
                }
            }
            if state.friends.contains(where: { $0.id == user.id }) {
                Button(L10n.text("Удалить из друзей"), role: .destructive) {
                    state.perform { try await state.api.empty("relationships/friends/\(user.id)", method: "DELETE"); try await state.loadFriends() }
                }
            }
        } label: { Image(systemName: "ellipsis").font(.headline).padding(14).background(RushTheme.background, in: Circle()) }.disabled(state.busy)
    }
    private func respond(_ request: Relationship, action: String) {
        state.perform {
            try await state.api.empty("relationships/friend-requests/\(request.id)", method: "PATCH", query: ["action": action])
            try await state.loadFriends()
        }
    }
    private func load() async { do { try await state.loadFriends() } catch { state.error = error.localizedDescription } }
}

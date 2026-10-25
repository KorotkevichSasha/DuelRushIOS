import SwiftUI

struct FriendsView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.scenePhase) private var scenePhase
    @State private var query = ""
    @State private var difficulty = "MEDIUM"
    @State private var reportUser: Friend?
    @State private var reportReason = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                NavigationLink { FriendInviteView() } label: {
                    FeatureTile(title: "Пригласить по ссылке", detail: "Поделиться приглашением или принять ссылку друга", symbol: "link", color: RushTheme.teal)
                }.buttonStyle(.plain)
                RushCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Label("Найти друга", systemImage: "person.badge.plus").font(.title3.bold())
                        RushField("Никнейм игрока", symbol: "magnifyingglass") {
                            TextField("Введите минимум 2 символа", text: $query).textInputAutocapitalization(.never).autocorrectionDisabled()
                        }
                        Button("Найти игрока", systemImage: "magnifyingglass") { state.perform { try await state.searchUsers(query.trimmingCharacters(in: .whitespacesAndNewlines)) } }
                            .buttonStyle(RushButtonStyle()).disabled(state.busy || query.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
                        ForEach(state.searchResults) { friend in
                            VStack(spacing: 12) {
                                player(friend.username, avatar: friend.avatarUrl, detail: "\(friend.points) рейтинга")
                                HStack {
                                    Button(state.friends.contains { $0.id == friend.id } ? "Уже в друзьях" : state.outgoing.contains { $0.toUserId == friend.id } ? "Заявка отправлена" : "Добавить в друзья", systemImage: "person.badge.plus") {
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
                    sectionTitle("Вызовы на дуэль", count: state.challenges.count, symbol: "bolt.shield.fill")
                    ForEach(state.challenges) { challenge in
                        RushCard {
                            VStack(alignment: .leading, spacing: 16) {
                                Label(challenge.challengerUsername, systemImage: "bolt.shield.fill").font(.headline)
                                Text("Приглашает сыграть · \(difficultyLabel(challenge.difficulty))").font(.subheadline).foregroundStyle(.secondary)
                                HStack {
                                    Button("Играть", systemImage: "play.fill") { state.perform { try await state.respond(challenge, accept: true) } }.buttonStyle(SoftButtonStyle())
                                    Button("Отклонить", systemImage: "xmark") { state.perform { try await state.respond(challenge, accept: false) } }.buttonStyle(SoftButtonStyle(color: RushTheme.accent))
                                }.disabled(state.busy || state.searching || state.workout != nil || state.savedWorkout != nil)
                            }
                        }
                    }
                }
                if !state.incoming.isEmpty {
                    sectionTitle("Хотят дружить", count: state.incoming.count, symbol: "person.badge.plus")
                    ForEach(state.incoming) { request in
                        RushCard {
                            VStack(spacing: 16) {
                                player(request.fromUsername, avatar: request.fromAvatarUrl, detail: "Новая заявка в друзья")
                                HStack {
                                    Button("Добавить", systemImage: "checkmark") { respond(request, action: "ACCEPT") }.buttonStyle(SoftButtonStyle())
                                    Button("Отклонить", systemImage: "xmark") { respond(request, action: "REJECT") }.buttonStyle(SoftButtonStyle(color: RushTheme.accent))
                                }.frame(maxWidth: .infinity, alignment: .leading).disabled(state.busy)
                            }
                        }
                    }
                }
                if !state.outgoing.isEmpty {
                    sectionTitle("Ожидают ответа", count: state.outgoing.count, symbol: "paperplane.fill")
                    ForEach(state.outgoing) { request in
                        RushCard {
                            VStack(alignment: .leading, spacing: 14) {
                                player(request.toUsername, avatar: request.toAvatarUrl, detail: "Ты отправил заявку в друзья")
                                Button("Отменить заявку", systemImage: "xmark") {
                                    state.perform { try await state.api.empty("relationships/friend-requests/\(request.id)", method: "DELETE"); try await state.loadFriends() }
                                }.buttonStyle(SoftButtonStyle(color: RushTheme.accent)).disabled(state.busy)
                            }
                        }
                    }
                }
                sectionTitle("Твои друзья", count: state.friends.count, symbol: "person.2.fill")
                if !state.friends.isEmpty {
                    Text("Сложность дуэли с другом").font(.caption.bold()).foregroundStyle(.secondary)
                    DifficultyPicker(difficulty: $difficulty)
                }
                ForEach(state.friends) { friend in
                    RushCard {
                        VStack(spacing: 16) {
                            player(friend.username, avatar: friend.avatarUrl, detail: "\(friend.points) рейтинга")
                            HStack {
                                Button("Вызвать на дуэль", systemImage: "bolt.shield.fill") { state.perform { try await state.challenge(friend, difficulty: difficulty) } }
                                    .buttonStyle(SoftButtonStyle()).disabled(state.busy || state.searching || state.hasActiveInvitation || state.workout != nil || state.savedWorkout != nil)
                                Spacer(); userMenu(friend)
                            }
                        }
                    }
                }
                if state.friends.isEmpty { EmptyMessage(title: "Вместе интереснее", symbol: "person.2.fill", detail: "Найди друга по никнейму и отправь первую заявку.") }
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.scrollDismissesKeyboard(.interactively).background(RushTheme.background).navigationTitle("Друзья")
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
            .alert("Пожаловаться на игрока", isPresented: Binding(get: { reportUser != nil }, set: { if !$0 { reportUser = nil } })) {
                TextField("Причина (до 80 символов)", text: $reportReason)
                Button("Отправить") {
                    guard let user = reportUser else { return }
                    let reason = reportReason.trimmingCharacters(in: .whitespacesAndNewlines)
                    reportUser = nil
                    state.perform {
                        try await state.api.empty("relationships/reports", body: ["reportedUserId": user.id, "reason": reason])
                        state.notice = RewardNotice(title: "Жалоба отправлена", detail: "Спасибо. Обращение передано модератору.")
                    }
                }.disabled(reportReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || reportReason.count > 80)
                Button("Отмена", role: .cancel) { reportUser = nil }
            } message: { Text("Опишите нарушение.") }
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
            Button("Пожаловаться") { reportReason = ""; reportUser = user }
            Button("Заблокировать", role: .destructive) {
                state.perform {
                    try await state.api.empty("relationships/blocks", body: ["toUserId": user.id])
                    state.searchResults.removeAll { $0.id == user.id }
                    try await state.loadFriends()
                }
            }
            if state.friends.contains(where: { $0.id == user.id }) {
                Button("Удалить из друзей", role: .destructive) {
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

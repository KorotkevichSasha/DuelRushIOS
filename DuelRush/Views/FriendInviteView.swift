import SwiftUI

struct FriendInviteView: View {
    @AppStorage("duelrush.language") private var interfaceLanguage = "system"
    @EnvironmentObject private var state: AppState
    @State private var invitation: FriendInvite?
    @State private var pastedLink = ""
    @State private var inviter: Inviter?
    @State private var previewToken: String?
    @State private var loading = false
    @State private var error: String?
    @State private var added = false

    var body: some View {
        let _ = interfaceLanguage
        ScrollView {
            VStack(spacing: 22) {
                JewelIcon(symbol: "person.2.fill", color: RushTheme.teal, size: 90)
                Text(L10n.text("Друзья на любой платформе")).font(.title.bold()).multilineTextAlignment(.center)
                Text(L10n.text("Приглашения и общий список друзей работают между iOS и Android.")).foregroundStyle(.secondary).multilineTextAlignment(.center)
                RushCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(L10n.text("Пригласи друга")).font(.title3.bold())
                        if let invitation, let url = URL(string: invitation.url), FriendInviteLink.token(from: invitation.url) == invitation.token {
                            ShareLink(item: url) { Label(L10n.text("Поделиться приглашением"), systemImage: "square.and.arrow.up") }.buttonStyle(RushButtonStyle())
                            Text(L10n.text("Друг откроет ссылку на Android или вставит её здесь на iPhone.")).font(.footnote).foregroundStyle(.secondary)
                        } else {
                            Button(L10n.text("Создать мою ссылку")) { create() }.buttonStyle(RushButtonStyle()).disabled(loading)
                        }
                    }
                }
                RushCard {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(L10n.text("Тебя уже пригласили?")).font(.title3.bold())
                        TextField(L10n.text("Вставь ссылку приглашения"), text: $pastedLink, axis: .vertical)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .padding(14).background(RushTheme.background, in: RoundedRectangle(cornerRadius: 16))
                            .onChange(of: pastedLink) { _, _ in inviter = nil; previewToken = nil; added = false }
                        if added { Label(L10n.text("Друг добавлен!"), systemImage: "checkmark.circle.fill").foregroundStyle(RushTheme.teal) }
                        else if let inviter {
                            Text(L10n.text("Добавить \(inviter.username) в друзья?")).font(.headline)
                            Button(L10n.text("Добавить друга")) { accept() }.buttonStyle(RushButtonStyle()).disabled(loading)
                        } else {
                            Button(L10n.text("Проверить приглашение")) { preview() }.buttonStyle(SoftButtonStyle())
                                .disabled(loading || FriendInviteLink.token(from: pastedLink) == nil)
                        }
                    }
                }
                if loading { ProgressView() }
                if let error { Text(error).foregroundStyle(RushTheme.accent).font(.footnote) }
            }.padding(24).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(RushTheme.background).navigationTitle(L10n.text("Приглашение друга")).navigationBarTitleDisplayMode(.inline)
    }
    private func create() {
        loading = true; error = nil
        Task {
            defer { loading = false }
            do { invitation = try await state.api.call("relationships/invites", method: "POST") }
            catch { self.error = error.localizedDescription }
        }
    }
    private func preview() {
        guard let token = FriendInviteLink.token(from: pastedLink) else { return }
        loading = true; error = nil
        Task {
            defer { loading = false }
            do {
                let value: Inviter = try await state.api.call("relationships/invites/\(token)")
                guard FriendInviteLink.token(from: pastedLink) == token else { return }
                inviter = value; previewToken = token
            } catch { self.error = error.localizedDescription }
        }
    }
    private func accept() {
        guard let token = previewToken, FriendInviteLink.token(from: pastedLink) == token else { return }
        loading = true; error = nil
        Task {
            defer { loading = false }
            do {
                let _: Inviter = try await state.api.call("relationships/invites/\(token)/accept", method: "POST")
                added = true; try await state.loadFriends()
            } catch { self.error = error.localizedDescription }
        }
    }
}

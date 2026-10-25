#if DEBUG
import SwiftUI

struct FeaturePreviewView: View {
    enum Scenario: String, CaseIterable, Identifiable {
        case victory = "Победа", defeat = "Поражение", draw = "Ничья"
        case promotion = "Новый уровень и лига", waiting = "Ожидание соперника"
        var id: String { rawValue }
    }
    @State private var selected: Scenario?
    var body: some View {
        List {
            Section {
                Text("Эти экраны используют отдельные вымышленные данные. Они не отправляют ответы и не меняют аккаунт.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Экраны результата") {
                ForEach(Scenario.allCases) { scenario in Button(scenario.rawValue) { selected = scenario } }
            }
            Section("Коллекции и покупки") {
                NavigationLink("Все лиги") { LeagueCollectionView() }
                NavigationLink("Подписка и золото — демо") { CommercePreviewView() }
            }
        }.navigationTitle("Предпросмотр функций")
            .sheet(item: $selected) { ResultPreview(scenario: $0) }
    }
}

private struct ResultPreview: View {
    let scenario: FeaturePreviewView.Scenario
    @Environment(\.dismiss) private var dismiss
    @StateObject private var preview = AppState()
    @State private var session: Workout?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Label("ПРЕДПРОСМОТР · ДАННЫЕ ВЫМЫШЛЕННЫЕ", systemImage: "eye.fill").font(.caption2.bold()).foregroundStyle(.purple)
                    if let session { DuelOutcomeView(workout: session).environmentObject(preview).allowsHitTesting(false) }
                    if let error { Text(error) }
                }.padding(24)
            }.background(RushTheme.background).navigationTitle(scenario.rawValue).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { dismiss() } } }
        }.task {
            guard session == nil else { return }
            do { session = try await build() } catch { self.error = error.localizedDescription }
        }
    }

    @MainActor
    private func build() async throws -> Workout {
        let ownID = "00000000-0000-0000-0000-000000000001"
        let otherID = "00000000-0000-0000-0000-000000000002"
        let questions = (1...10).map { index in
            Question(id: "preview-\(index)", difficulty: "MEDIUM", type: "FILL_IN_CHOICE",
                questionText: "We ___ English every day.", options: ["practice", "practices", "practiced", "practicing"], correctAnswers: ["practice"], audioUrl: nil)
        }
        let encodedQuestions = try JSONSerialization.jsonObject(with: JSONEncoder().encode(questions))
        let payload: [String: Any] = [
            "duel": ["id": "preview-only", "player1": ["userId": ownID, "username": "Игрок", "points": 760, "avatarUrl": "default:1", "virtualPlayer": false],
                     "player2": ["userId": otherID, "username": "AlexNorth", "points": 750, "avatarUrl": "default:2", "virtualPlayer": false], "questions": encodedQuestions],
            "opponentId": otherID, "difficulty": "MEDIUM", "durationMillis": 120_000, "friendChallenge": false
        ]
        let found = try JSONDecoder().decode(DuelFound.self, from: JSONSerialization.data(withJSONObject: payload))
        preview.profile = try JSONDecoder().decode(Profile.self, from: JSONSerialization.data(withJSONObject: [
            "id": ownID, "username": "Игрок", "email": "preview@example.invalid", "points": 760, "avatarUrl": "default:1"
        ]))
        // Offline mode disables every server history request inside the result view.
        let workout = Workout(title: "Предпросмотр", mode: .offline, questions: questions, duelContext: found)
        let ownScore = scenario == .defeat ? 4 : scenario == .draw ? 7 : 8
        for index in questions.indices { workout.engine.check(index < ownScore ? "practice" : "practices"); workout.engine.advance() }
        workout.finishedAt = Date(); workout.submitted = true
        if scenario == .waiting {
            workout.opponentProgress = try JSONDecoder().decode(OpponentProgress.self, from: Data(#"{"answeredQuestions":6,"totalQuestions":10,"finished":false}"#.utf8))
            // A duel mode is needed only for the waiting layout; it has no monitor in this preview.
            let waiting = Workout(title: "Предпросмотр", mode: .duel("preview-only"), questions: questions, duelContext: found)
            waiting.engine = workout.engine; waiting.submitted = true; waiting.opponentProgress = workout.opponentProgress
            return waiting
        }
        let promoted = scenario == .promotion
        let result: [String: Any] = [
            "player1Score": ownScore, "player2Score": scenario == .draw ? 7 : scenario == .defeat ? 8 : 6,
            "winner": scenario == .draw ? "Draw" : scenario == .defeat ? "AlexNorth" : "Игрок",
            "goldAwarded": promoted ? 118 : scenario == .defeat ? 6 : scenario == .draw ? 10 : 18,
            "ratingDelta": scenario == .defeat ? -8 : scenario == .draw ? 0 : 12,
            "leagueId": promoted ? "GOLD" : "EMBER", "leaguePromoted": promoted,
            "previousLeagueId": promoted ? "SILVER" : "EMBER", "leagueBonusGold": promoted ? 75 : 0,
            "experienceAwarded": scenario == .defeat ? 10 : scenario == .draw ? 20 : 30,
            "newLevel": promoted ? 10 : 5, "previousLevel": promoted ? 9 : 5,
            "levelPromoted": promoted, "levelBonusGold": promoted ? 25 : 0,
            "previousMaxRushCharges": 5, "newMaxRushCharges": promoted ? 6 : 5,
            "duelStreakDays": 7, "rewardMultiplierApplied": false
        ]
        workout.result = try JSONDecoder().decode(DuelResult.self, from: JSONSerialization.data(withJSONObject: result))
        return workout
    }
}
#endif

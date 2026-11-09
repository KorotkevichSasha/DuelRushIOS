import SwiftUI

struct ListeningMiss: Identifiable, Equatable {
    let id: String
    let text: String
    let audioURL: String?
    var percent: Int
}

@MainActor
final class Workout: ObservableObject, Identifiable {
    let id: UUID
    let title: String
    let mode: WorkoutMode
    let started: Date
    let deadline: Date?
    @Published var engine: QuizEngine
    @Published var submitted = false
    @Published var submitting = false
    @Published var submissionError: String?
    @Published var reward: String?
    @Published var result: DuelResult?
    @Published var historyResult: DuelHistory?
    @Published var opponentProgress: OpponentProgress?
    @Published var rewardBoost: DuelRewardBoost?
    @Published var savingProgress = false
    let duelContext: DuelFound?
    let preparationUntil: Date?
    let chat = DuelChatController()
    let offlineOpponent: OfflineOpponent?
    var finishedAt: Date?

    init(title: String, mode: WorkoutMode, questions: [Question], durationMillis: Int? = nil, offlineOpponent: OfflineOpponent? = nil, duelContext: DuelFound? = nil) {
        id = UUID()
        self.title = title
        self.mode = mode
        self.duelContext = duelContext
        let preparation = duelContext.map { DuelPreparation.seconds(for: $0) } ?? 0
        let start = Date().addingTimeInterval(preparation)
        started = start
        preparationUntil = preparation > 0 ? start : nil
        self.offlineOpponent = offlineOpponent
        engine = QuizEngine(questions: questions)
        deadline = durationMillis.map { start.addingTimeInterval(Double(min(max($0, 60_000), 180_000)) / 1000) }
    }

    init(snapshot: WorkoutSnapshot) {
        id = snapshot.id
        title = snapshot.title; mode = snapshot.mode; started = snapshot.started; deadline = snapshot.deadline
        engine = snapshot.engine; submitted = snapshot.submitted; finishedAt = snapshot.finishedAt
        offlineOpponent = snapshot.offlineOpponent
        duelContext = snapshot.duelContext; preparationUntil = snapshot.preparationUntil
        result = snapshot.settledResult
    }
    var snapshot: WorkoutSnapshot {
        WorkoutSnapshot(id: id, version: 1, title: title, mode: mode, started: started, deadline: deadline,
            engine: engine, submitted: submitted, finishedAt: finishedAt, offlineOpponent: offlineOpponent,
            duelContext: duelContext, preparationUntil: preparationUntil, settledResult: result)
    }
    var preparing: Bool { DuelPreparation.remaining(until: preparationUntil) > 0 }
    var settled: Bool { result != nil || historyResult != nil }
    func opponent(ownID: String?) -> DuelPlayer? {
        guard let duel = duelContext?.duel else { return nil }
        return duel.player1.userId == ownID ? duel.player2 : duel.player1
    }
}

struct RewardNotice: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
}

@MainActor
final class AppState: ObservableObject {
    @Published var selectedTab = 2
    let api = APIClient(vault: KeychainVault())
    let socket = DuelSocket()
    lazy var purchases = ApplePurchases(api: api) { [weak self] value in self?.economy = value }
    private let journal = PracticeJournal()
    private var journalOwner: String { profile?.id ?? LocalAccountIdentity.accountID(accessToken: api.tokens?.accessToken) ?? "guest" }
    @Published var signedIn = false
    @Published var restoring = true
    @Published var busy = false
    @Published var error: String?
    @Published var notice: RewardNotice?
    @Published var profile: Profile?
    @Published var economy: Economy?
    @Published var lessons: [LessonSummary] = []
    @Published var words: [Word] = []
    @Published var dueWords: [Word] = []
    @Published var leaderboard: Leaderboard?
    @Published var nearbyPlayers: [RankedUser] = []
    @Published var friends: [Friend] = []
    @Published var incoming: [Relationship] = []
    @Published var outgoing: [Relationship] = []
    @Published var searchResults: [Friend] = []
    @Published var challenges: [Challenge] = []
    @Published var achievements: [Achievement] = []
    @Published var history: [DuelHistory] = []
    @Published var historyPage = 0
    @Published var historyHasMore = false
    @Published var searching = false
    @Published var searchDeadline: Date?
    @Published var startingFallback = false
    @Published var matchmakingEstimates: [String: MatchmakingEstimate] = [:]
    private var matchmakingTask: Task<Void, Never>?
    private var searchDifficulty = "MEDIUM"
    @Published var pendingFriendChallenge: Challenge?
    @Published var acceptingFriendChallenge: Challenge?
    var hasActiveInvitation: Bool { pendingFriendChallenge != nil || acceptingFriendChallenge != nil }
    @Published var workout: Workout?
    @Published var savedWorkout: WorkoutSnapshot?
    @Published var localHistory: [LocalPracticeResult] = []
    @Published var listeningMisses: [ListeningMiss] = []
    private var searchGeneration = UUID()
    private var searchReconnectTask: Task<Void, Never>?
    private var resumingSearch = false
    private var socialRefreshInFlight = false
    private var socialRefreshCount = 0
    private var recoveredChallengeID: String?

    init() {
        api.onSessionExpired = { [weak self] in self?.resetSession() }
        socket.onFound = { [weak self] found in self?.openDuel(found) }
        socket.onResult = { [weak self] result in
            guard let self, let session = self.workout, session.mode.isDuel else { return }
            if result.duelId == nil {
                // Legacy Android API cannot identify which duel produced this message. Confirm the current ID in history.
                Task { [weak self] in
                    for _ in 0..<5 {
                        guard let self, self.workout?.id == session.id, session.historyResult == nil else { return }
                        do {
                            try await self.recoverDuelResult(session)
                            if session.historyResult != nil { return }
                            try await Task.sleep(for: .seconds(1))
                        } catch is CancellationError { return }
                        catch { session.submissionError = error.localizedDescription; return }
                    }
                }
                return
            }
            if let resultID = result.duelId, case .duel(let currentID) = session.mode, resultID != currentID { return }
            self.applyResult(result, to: session)
            self.perform { try await self.loadProfile() }
        }
        socket.onFailure = { [weak self] message in
            guard let self else { return }
            if self.searching {
                self.handleSearchDisconnect()
                return
            }
            self.error = message
        }
        socket.onChallenge = { [weak self] challenge in
            guard self?.challenges.contains(where: { $0.id == challenge.id }) == false else { return }
            self?.challenges.append(challenge)
        }
    }

    func restore() async {
        defer { restoring = false }
        do {
            try api.restore()
            signedIn = api.tokens != nil
            try loadJournal()
            if signedIn { try await loadProfile() }
        } catch { self.error = error.localizedDescription }
    }

    func authenticate(_ tokens: Tokens) async throws {
        try api.setTokens(tokens)
        signedIn = true
        // Keep the session on temporary network failures; profile can be retried from the home screen.
        do { try await loadProfile() } catch { self.error = error.localizedDescription }
        try loadJournal()
    }

    func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do { try await action() }
            catch is CancellationError { }
            catch { self.error = error.localizedDescription }
        }
    }

    func loadProfile() async throws {
        let value: Profile = try await api.call("users/profile")
        let previousOwner = profile?.id
        profile = value
        economy = value.economy
        if previousOwner != value.id { try loadJournal() }
        if economy == nil { economy = try await api.call("users/economy") }
        if let list: [Achievement] = try? await api.call("achievements"), profile?.id == value.id {
            achievements = list
        }
        if AppConfig.applePurchasesEnabled, let accountID = UUID(uuidString: value.id) { purchases.start(accountID: accountID) }
    }
    func loadLessons() async throws { lessons = try await api.call("tests/all") }
    func loadWords() async throws {
        async let all: [Word] = api.call("words")
        async let due: [Word] = api.call("words/due")
        (words, dueWords) = try await (all, due)
    }
    func loadLeaderboard() async throws {
        let board: Leaderboard = try await api.call("leaderboard", query: ["size": "50"])
        guard signedIn else { return }
        leaderboard = board
        let ordered = board.top.content.sorted { $0.rank < $1.rank }
        let localIDs = LeaderboardWindow.aroundIDs(youID: board.currentUser.id, orderedIDs: ordered.map(\.id), radius: 2)
        if localIDs.contains(board.currentUser.id) {
            nearbyPlayers = localIDs.compactMap { id in ordered.first { $0.id == id } }
            return
        }
        let size = 11
        let page = LeaderboardWindow.page(for: board.currentUser.rank, size: size)
        guard let window: Leaderboard = try? await api.call("leaderboard", query: ["page": "\(page)", "size": "\(size)"]),
              LeaderboardWindow.covers(rank: board.currentUser.rank, playerRanks: window.top.content.map(\.rank)) else {
            nearbyPlayers = []
            return
        }
        var players = window.top.content
        if !players.contains(where: { $0.id == board.currentUser.id }) { players.append(board.currentUser) }
        let ids = LeaderboardWindow.aroundIDs(youID: board.currentUser.id, orderedIDs: players.sorted { $0.rank < $1.rank }.map(\.id), radius: 5)
        nearbyPlayers = ids.compactMap { id in players.first { $0.id == id } }
    }
    func loadAchievements() async throws { achievements = try await api.call("achievements") }
    func loadFriends() async throws {
        async let list: [Friend] = api.call("users/friends", query: ["size": "100"])
        async let requests: [Relationship] = api.call("relationships/friend-requests/incoming")
        async let sent: [Relationship] = api.call("relationships/friend-requests/outgoing")
        async let pending: [Challenge] = api.call("duels/challenges/pending")
        let owner = profile?.id
        let values = try await (list, requests, sent, pending)
        guard signedIn, profile?.id == owner else { return }
        (friends, incoming, outgoing, challenges) = values
    }
    func refreshChallenges() async throws {
        challenges = try await api.call("duels/challenges/pending")
    }

    // REST is authoritative: invitation acceptance must also work if its socket message was missed.
    func refreshSocial() async {
        guard signedIn, !socialRefreshInFlight, let owner = profile?.id else { return }
        socialRefreshInFlight = true
        defer { socialRefreshInFlight = false }
        do {
            restorePendingChallenge()
            let pending = acceptingFriendChallenge ?? pendingFriendChallenge
            // Recover the active invitation before refreshing optional badges.
            if let pending {
                let expiry = parseDate(pending.expiresAt) ?? .distantPast
                // A permanently unavailable endpoint must never block all future games forever.
                if expiry.addingTimeInterval(300) <= Date() {
                    pendingFriendChallenge = nil; acceptingFriendChallenge = nil; persistPendingChallenge()
                } else {
                    let found: DuelFound? = try await api.optional("duels/challenges/\(pending.id)/duel")
                    guard signedIn, profile?.id == owner,
                          pendingFriendChallenge?.id == pending.id || acceptingFriendChallenge?.id == pending.id else { return }
                    if let found { openDuel(found); return }
                    if expiry <= Date() {
                        pendingFriendChallenge = nil; acceptingFriendChallenge = nil; persistPendingChallenge()
                    }
                }
            }
            let incoming: [Challenge] = try await api.call("duels/challenges/pending")
            guard signedIn, profile?.id == owner else { return }
            challenges = incoming.filter { (parseDate($0.expiresAt) ?? .distantPast) > Date() }
            socialRefreshCount += 1
            if socialRefreshCount % 5 == 1 {
                let requests: [Relationship]? = try? await api.call("relationships/friend-requests/incoming")
                if let requests {
                    guard signedIn, profile?.id == owner else { return }
                    self.incoming = requests
                }
            }
        } catch is CancellationError { }
        catch { /* Background refresh never interrupts a question or erases a pending invitation. */ }
    }

    private var challengeStorageKey: String { "duelrush.pendingChallenge.\(journalOwner)" }
    private func persistPendingChallenge() {
        if let pendingFriendChallenge, let data = try? JSONEncoder().encode(pendingFriendChallenge) {
            UserDefaults.standard.set(data, forKey: challengeStorageKey)
        } else { UserDefaults.standard.removeObject(forKey: challengeStorageKey) }
        if let acceptingFriendChallenge, let data = try? JSONEncoder().encode(acceptingFriendChallenge) {
            UserDefaults.standard.set(data, forKey: challengeStorageKey + ".accepting")
        } else { UserDefaults.standard.removeObject(forKey: challengeStorageKey + ".accepting") }
    }
    private func restorePendingChallenge() {
        guard pendingFriendChallenge == nil, recoveredChallengeID != journalOwner else { return }
        recoveredChallengeID = journalOwner
        if let data = UserDefaults.standard.data(forKey: challengeStorageKey + ".accepting"),
           let challenge = try? JSONDecoder().decode(Challenge.self, from: data),
           let expiry = parseDate(challenge.expiresAt), expiry.addingTimeInterval(300) > Date() {
            acceptingFriendChallenge = challenge
        }
        guard let data = UserDefaults.standard.data(forKey: challengeStorageKey),
              let challenge = try? JSONDecoder().decode(Challenge.self, from: data),
              let expiry = parseDate(challenge.expiresAt), expiry.addingTimeInterval(300) > Date() else { return }
        pendingFriendChallenge = challenge
    }
    func loadHistory(more: Bool = false) async throws {
        let page = more ? historyPage + 1 : 0
        let response: Page<DuelHistory> = try await api.call("duels/history", query: ["page": "\(page)", "size": "10"])
        history = more ? history + response.content : response.content
        historyPage = response.currentPage
        historyHasMore = response.currentPage + 1 < response.totalPages
    }
    func searchUsers(_ query: String) async throws {
        let response: Page<Friend> = try await api.call("users/search", query: ["query": query, "size": "30"])
        searchResults = response.content
    }

    func startLesson(_ summary: LessonSummary) async throws {
        try ensureCanStart()
        let lesson: Lesson = try await api.call("tests/\(summary.id)")
        try openWorkout(title: lesson.topic, mode: .lesson(lesson.id), questions: lesson.questions)
    }
    func startPractice(difficulty: String, offline: Bool = false) async throws {
        try ensureCanStart(allowOffline: offline)
        let questions: [Question]
        if offline {
            guard let url = Bundle.main.url(forResource: "offline-questions", withExtension: "json") else {
                throw APIError.emptyQuestions
            }
            let bank = try JSONDecoder().decode([Question].self, from: Data(contentsOf: url))
            questions = Array(bank.filter { $0.difficulty == difficulty }.shuffled().prefix(difficulty == "EASY" ? 15 : 10))
        } else {
            questions = try await api.call("questions/random", query: ["questionDifficulty": difficulty, "size": "10"])
        }
        if offline {
            guard !questions.isEmpty else { throw APIError.emptyQuestions }
            let names = ["MiaSpark", "AlexNova", "WordPilot", "LunaPhrase", "MaxVerbal", "IvySyntax"]
            let opponent = OfflineDuelRules.opponent(name: names.randomElement()!, difficulty: difficulty,
                rolls: questions.map { _ in Double.random(in: 0..<1) }, timeRoll: Double.random(in: 0..<1))
            workout = Workout(title: L10n.text("Дуэль с \(opponent.name)"), mode: .offline, questions: questions,
                durationMillis: OfflineDuelRules.durationMillis(difficulty: difficulty), offlineOpponent: opponent)
            if let workout { persistWorkout(workout) }
        } else { try openWorkout(title: L10n.text("Быстрая практика"), mode: .practice, questions: questions) }
    }
    private func openWorkout(title: String, mode: WorkoutMode, questions: [Question]) throws {
        guard !questions.isEmpty, questions.allSatisfy({ !$0.correctAnswers.isEmpty }) else { throw APIError.emptyQuestions }
        workout = Workout(title: title, mode: mode, questions: questions)
        if let workout { persistWorkout(workout) }
    }

    func submitWorkout(_ session: Workout) async {
        guard workout?.id == session.id, session.engine.finished, !session.submitting else { return }
        session.submitting = true
        if session.finishedAt == nil { session.finishedAt = Date() }
        session.submissionError = nil
        defer { session.submitting = false }
        do {
            if session.submitted {
                try recordLocalResult(session)
                try journal.save(session.snapshot, owner: journalOwner)
                return
            }
            switch session.mode {
            case .lesson(let id) where session.engine.allCorrect:
                let reward: LearningReward = try await api.call("tests/\(id)/mark-as-passed", method: "POST")
                session.reward = reward.goldAwarded > 0 ? L10n.text("+\(reward.goldAwarded) золота") : L10n.text("Урок уже пройден")
            case .duel(let id):
                let elapsed = max(0, min(180_000, Int((session.finishedAt ?? Date()).timeIntervalSince(session.started) * 1000)))
                let request = DuelFinish(duelId: id, correctAnswers: session.engine.correctCount,
                    timeSpent: elapsed, answers: session.engine.answers)
                try await api.empty("duels/finish", data: JSONEncoder().encode(request))
                session.reward = L10n.text("Ответы отправлены. Ждём результат соперника.")
            case .lesson:
                session.reward = L10n.text("Для завершения урока ответьте верно на все вопросы.")
            case .practice, .offline:
                session.reward = L10n.text("Тренировка завершена")
            }
            session.submitted = true
            try recordLocalResult(session)
            persistWorkout(session)
            if signedIn {
                do { try await loadProfile() } catch { self.error = error.localizedDescription }
            }
        } catch { session.submissionError = error.localizedDescription }
    }

    func applyResult(_ result: DuelResult, to session: Workout) {
        session.result = result; session.submitted = true
        session.engine.finishOnTimeout()
        if session.finishedAt == nil { session.finishedAt = Date() }
        persistWorkout(session)
    }

    func saveDuelProgress(_ session: Workout) async {
        guard case .duel(let id) = session.mode, !session.settled, !session.submitted,
              !session.savingProgress, !session.preparing else { return }
        session.savingProgress = true
        defer { session.savingProgress = false }
        let payload = DuelFinish(duelId: id, correctAnswers: session.engine.correctCount,
            timeSpent: DuelPreparation.elapsed(since: session.started, now: Date()), answers: session.engine.answers)
        do { try await api.empty("duels/progress", data: JSONEncoder().encode(payload)) }
        catch { /* A missed progress update is retried; answers remain persisted on the device. */ }
    }

    func refreshOpponent(_ session: Workout) async {
        guard case .duel(let id) = session.mode, !session.settled else { return }
        do {
            let value: OpponentProgress = try await api.call("duels/\(id)/opponent-progress")
            guard workout?.id == session.id else { return }
            session.opponentProgress = value
        } catch { /* Keep the last known opponent progress during an outage. */ }
    }

    func startComputerDuel(difficulty: String) async throws {
        try ensureCanStart()
        let found: DuelFound = try await api.call("duels/computer", method: "POST", query: ["difficulty": difficulty])
        openDuel(found)
    }

    private func recordLocalResult(_ session: Workout) throws {
        guard !session.mode.isDuel else { return }
        try journal.append(LocalPracticeResult(id: session.id, date: session.finishedAt ?? Date(), title: session.title,
            correctCount: session.engine.correctCount, questionCount: session.engine.questions.count,
            timeSpent: max(0, Int((session.finishedAt ?? Date()).timeIntervalSince(session.started) * 1000)),
            opponent: session.offlineOpponent, questions: session.engine.questions, answers: session.engine.answers), owner: journalOwner)
        localHistory = try journal.results(owner: journalOwner)
    }

    func connectSocket() async throws {
        if socket.connected { return }
        let token = try await api.accessToken()
        if !socket.connected && !socket.connecting { socket.connect(token: token) }
        for _ in 0..<150 {
            if socket.connected { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw APIError.response(0, L10n.text("Не удалось подключиться к дуэлям."))
    }
    func startSearch(difficulty: String) async throws {
        try ensureCanStart()
        let generation = UUID()
        searchGeneration = generation
        searchDifficulty = difficulty
        searching = true
        startingFallback = false
        searchDeadline = nil
        do {
            try await connectSocket()
            guard searching, searchGeneration == generation else { return }
            try await socket.join(difficulty: difficulty)
            guard searching, searchGeneration == generation else { return }
            let delay = MatchmakingTiming.fallbackDelay(matchmakingEstimates[difficulty]?.botFallbackSeconds)
            searchDeadline = Date().addingTimeInterval(delay)
            matchmakingTask = Task { [weak self] in
                await self?.waitUntilSearchDeadline(generation: generation)
            }
        } catch {
            guard searching, searchGeneration == generation else { return }
            // REST can still start a server-hosted bot when WebSocket is unavailable.
            await startSearchFallback(generation: generation)
        }
    }
    func loadMatchmakingEstimate(difficulty: String) async {
        do {
            let value: MatchmakingEstimate = try await api.call("duels/matchmaking/estimate", query: ["difficulty": difficulty])
            guard value.difficulty == difficulty else { return }
            matchmakingEstimates[difficulty] = value
        } catch { /* The bounded default keeps matchmaking usable on older servers. */ }
    }
    private func scheduleFallbackNow() {
        guard searching, !startingFallback else { return }
        matchmakingTask?.cancel()
        searchReconnectTask?.cancel()
        searchReconnectTask = nil
        let generation = searchGeneration
        matchmakingTask = Task { [weak self] in await self?.startSearchFallback(generation: generation) }
    }
    private func waitUntilSearchDeadline(generation: UUID) async {
        while !Task.isCancelled {
            guard searching, searchGeneration == generation, !startingFallback, workout == nil else { return }
            if let deadline = searchDeadline, Date() >= deadline {
                await startSearchFallback(generation: generation)
                return
            }
            let remaining = searchDeadline?.timeIntervalSinceNow ?? 0.25
            do { try await Task.sleep(for: .seconds(min(1, max(0.25, remaining)))) } catch { return }
        }
    }
    /// A dropped socket before the deadline is not a reason to start the bot. Rejoin the same queue.
    private func handleSearchDisconnect() {
        guard searching, !startingFallback, searchDeadline != nil, !socket.connected, !resumingSearch else { return }
        if let deadline = searchDeadline, Date() >= deadline {
            scheduleFallbackNow()
            return
        }
        guard searchReconnectTask == nil else { return }
        let generation = searchGeneration
        searchReconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            await self?.resumeSearchIfNeeded()
            self?.searchReconnectTask = nil
            guard let self, self.searching, self.searchGeneration == generation, !self.socket.connected else { return }
            self.handleSearchDisconnect()
        }
    }
    func resumeSearchIfNeeded() async {
        guard searching, !startingFallback, workout == nil, !resumingSearch else { return }
        if let deadline = searchDeadline, Date() >= deadline {
            await startSearchFallback(generation: searchGeneration)
            return
        }
        guard !socket.connected else { return }
        let generation = searchGeneration
        resumingSearch = true
        defer { resumingSearch = false }
        do {
            try await connectSocket()
            guard searching, searchGeneration == generation, !startingFallback, workout == nil else { return }
            if let deadline = searchDeadline, Date() >= deadline {
                await startSearchFallback(generation: generation)
                return
            }
            try await socket.join(difficulty: searchDifficulty)
        } catch {
            guard searching, searchGeneration == generation, !startingFallback, workout == nil else { return }
            if searchDeadline.map({ Date() >= $0 }) == true {
                await startSearchFallback(generation: generation)
            }
        }
    }
    private func startSearchFallback(generation: UUID) async {
        guard searching, searchGeneration == generation, !startingFallback, workout == nil else { return }
        startingFallback = true
        searchDeadline = nil
        // POST /computer atomically leaves the queue and returns an existing active human
        // duel if matching won the race. Never invent a local rated result or charge twice.
        do {
            let found: DuelFound = try await api.call("duels/computer", method: "POST", query: ["difficulty": searchDifficulty])
            guard searching, searchGeneration == generation, workout == nil else { return }
            openDuel(found)
        } catch {
            guard searching, searchGeneration == generation else { return }
            searching = false; startingFallback = false; searchDeadline = nil
            self.error = error.localizedDescription
        }
    }
    func cancelSearch() {
        // Once REST creation begins, wait for its result rather than abandoning a paid duel.
        guard !startingFallback else { return }
        matchmakingTask?.cancel(); matchmakingTask = nil
        searchReconnectTask?.cancel(); searchReconnectTask = nil
        resumingSearch = false
        searchDeadline = nil
        searchGeneration = UUID()
        let generation = searchGeneration
        searching = false
        Task {
            guard searchGeneration == generation else { return }
            do { try await socket.cancelMatchmaking() }
            catch { self.error = error.localizedDescription }
            guard searchGeneration == generation else { return }
            socket.disconnect()
        }
    }
    func openDuel(_ found: DuelFound) {
        matchmakingTask?.cancel(); matchmakingTask = nil
        searchDeadline = nil; startingFallback = false
        searching = false
        if let current = workout, case .duel(let id) = current.mode, id == found.duel.id { return }
        guard signedIn, workout == nil else { return }
        guard !found.duel.questions.isEmpty else { error = L10n.text("В дуэли нет заданий."); return }
        pendingFriendChallenge = nil; acceptingFriendChallenge = nil
        persistPendingChallenge()
        workout = Workout(title: "\(found.duel.player1.username) × \(found.duel.player2.username)",
            mode: .duel(found.duel.id), questions: found.duel.questions, durationMillis: found.durationMillis, duelContext: found)
        notice = nil
        if let workout { persistWorkout(workout) }
    }
    func closeWorkout() async throws {
        if let session = workout, case .duel(let id) = session.mode, session.result == nil, session.historyResult == nil, !session.submitted {
            try await api.empty("duels/\(id)/forfeit")
        }
        workout?.chat.stop()
        if workout?.mode.isDuel == true { socket.disconnect() }
        try journal.clearActive(owner: journalOwner)
        savedWorkout = nil; workout = nil
    }
    func challenge(_ friend: Friend, difficulty: String) async throws {
        try ensureCanStart()
        try await connectSocket()
        let owner = profile?.id
        let pending: Challenge = try await api.call("duels/challenges", method: "POST", body: ["friendId": friend.id, "difficulty": difficulty])
        guard signedIn, profile?.id == owner, workout == nil else { return }
        pendingFriendChallenge = pending
        persistPendingChallenge()
        notice = RewardNotice(title: L10n.text("Вызов отправлен"), detail: L10n.text("Ждём \(friend.username). Оставайтесь в приложении."))
    }
    func respond(_ challenge: Challenge, accept: Bool) async throws {
        if accept {
            try ensureCanStart()
            try await connectSocket()
            acceptingFriendChallenge = challenge
            persistPendingChallenge()
            let found: DuelFound
            do {
                found = try await api.call("duels/challenges/\(challenge.id)/respond", method: "POST", query: ["accept": "true"])
            } catch APIError.response(let status, let message) where [400, 403, 404, 410].contains(status) {
                let recovered: DuelFound? = try? await api.optional("duels/challenges/\(challenge.id)/duel")
                if let recovered { openDuel(recovered); return }
                acceptingFriendChallenge = nil; persistPendingChallenge()
                throw APIError.response(status, message)
            }
            // Server also sends this event over STOMP. Avoid restarting an already opened duel.
            if let current = workout, case .duel(let id) = current.mode, id == found.duel.id { }
            else { openDuel(found) }
        } else {
            try await api.empty("duels/challenges/\(challenge.id)/respond", query: ["accept": "false"])
        }
        challenges.removeAll { $0.id == challenge.id }
    }

    func claimGift() async throws {
        let gift: DailyGift = try await api.call("users/economy/daily-gift", method: "POST")
        economy = gift.economy
        notice = RewardNotice(title: gift.awarded ? L10n.text("Ежедневный подарок") : L10n.text("Подарок уже получен"),
            detail: L10n.text("+\(gift.goldAwarded) золота · +\(gift.rushChargesAwarded) Rush-искр"))
    }
    @discardableResult
    func requireGold(_ price: Int) -> Bool {
        let gold = economy?.gold ?? 0
        guard gold >= price else {
            error = L10n.text("Не хватает золота. Есть \(gold), нужно \(price).")
            return false
        }
        return true
    }

    func buyEconomy(_ path: String) async throws {
        economy = try await api.call("users/economy/\(path)", method: "POST")
        notice = RewardNotice(title: L10n.text("Готово"), detail: L10n.text("Баланс обновлён"))
    }
    func claimAchievement(_ achievement: Achievement) async throws {
        let reward: AchievementReward = try await api.call("achievements/\(achievement.id)/claim", method: "POST")
        notice = RewardNotice(title: achievement.title, detail: L10n.text("+\(reward.claimedGold) золота"))
        try await loadAchievements()
        try await loadProfile()
    }
    func cancelFriendChallenge() async throws {
        guard let challenge = pendingFriendChallenge else { return }
        do {
            try await api.empty("duels/challenges/\(challenge.id)", method: "DELETE")
            if pendingFriendChallenge?.id == challenge.id { pendingFriendChallenge = nil }
            persistPendingChallenge()
        } catch APIError.response(let status, let message) where status == 404 &&
            (message == "Challenge expired" || message == "Challenge already resolved or expired") {
            let found: DuelFound? = try await api.optional("duels/challenges/\(challenge.id)/duel")
            if let found { openDuel(found); return }
            if pendingFriendChallenge?.id == challenge.id { pendingFriendChallenge = nil }
            persistPendingChallenge()
            notice = RewardNotice(title: L10n.text("Вызов уже завершён"), detail: L10n.text("Приглашение принято, отклонено или срок ожидания истёк. Если дуэль уже началась, отмена приглашения её не завершает."))
        } catch APIError.response(let status, _) where status == 404 || status == 405 {
            throw APIError.response(status, L10n.text("Не удалось отменить вызов: сервер не поддерживает этот запрос. Приглашение истечёт через две минуты."))
        }
    }

    func signOut() throws { try api.signOut(); GoogleLogin.signOut(); selectedTab = 2; resetSession() }

    private func ensureCanStart(allowOffline: Bool = false) throws {
        if signedIn && profile == nil && (!allowOffline || LocalAccountIdentity.accountID(accessToken: api.tokens?.accessToken) == nil) {
            throw APIError.response(0, L10n.text("Профиль ещё не загружен. Обновите экран и попробуйте снова."))
        }
        if let pendingFriendChallenge, let expiry = parseDate(pendingFriendChallenge.expiresAt), expiry.addingTimeInterval(300) <= Date() {
            self.pendingFriendChallenge = nil; persistPendingChallenge()
        }
        guard workout == nil, savedWorkout == nil, !searching, pendingFriendChallenge == nil, acceptingFriendChallenge == nil else {
            throw APIError.response(0, L10n.text("Сначала завершите текущее упражнение, поиск или вызов друга."))
        }
    }

    func loadJournal() throws {
        savedWorkout = try journal.active(owner: journalOwner)
        localHistory = try journal.results(owner: journalOwner)
    }
    func persistWorkout(_ session: Workout) {
        guard workout?.id == session.id else { return }
        do { try journal.save(session.snapshot, owner: journalOwner) }
        catch { session.submissionError = L10n.text("Не удалось сохранить упражнение на устройстве.") }
    }
    func resumeSavedWorkout() {
        guard let savedWorkout, !savedWorkout.engine.questions.isEmpty else { return }
        workout = Workout(snapshot: savedWorkout)
        self.savedWorkout = nil
    }
    func discardSavedWorkout() async throws {
        if let savedWorkout, case .duel(let id) = savedWorkout.mode, !savedWorkout.submitted { try await api.empty("duels/\(id)/forfeit") }
        try journal.clearActive(owner: journalOwner)
        savedWorkout = nil
    }
    func deleteLocalData() throws { try journal.deleteAll(owner: journalOwner) }
    func deleteAccount() async throws {
        try await api.empty("users/me", method: "DELETE")
        do { try deleteLocalData() } catch { self.error = L10n.text("Аккаунт удалён, но не удалось очистить локальную историю.") }
        try signOut()
    }
    func recoverDuelResult(_ session: Workout) async throws {
        guard case .duel(let id) = session.mode, session.result == nil, session.historyResult == nil else { return }
        // Exact duel ID restores the complete reward breakdown, not just a history score.
        do {
            let result: DuelResult? = try await api.optional("duels/\(id)/result")
            if let result {
                guard workout?.id == session.id else { return }
                applyResult(result, to: session)
                try await loadProfile()
                return
            }
        } catch APIError.response(let status, _) where status == 404 || status == 405 { }
        guard session.engine.finished else { return }
        let history: Page<DuelHistory> = try await api.call("duels/history", query: ["size": "20"])
        guard workout?.id == session.id else { return }
        if let completed = history.content.first(where: { $0.id == id }) {
            session.historyResult = completed
            session.submitted = true
            session.engine.finishOnTimeout()
            session.reward = L10n.text("Результат восстановлен с сервера")
            persistWorkout(session)
            try await loadProfile()
        }
    }
    private func resetSession() {
        matchmakingTask?.cancel(); matchmakingTask = nil
        searchGeneration = UUID(); searchDeadline = nil; startingFallback = false
        purchases.stop()
        StudyReminder.cancel()
        workout?.chat.stop()
        socket.disconnect()
        signedIn = false
        searching = false
        pendingFriendChallenge = nil
        acceptingFriendChallenge = nil
        recoveredChallengeID = nil
        socialRefreshCount = 0
        workout = nil
        profile = nil
        economy = nil
        lessons = []; words = []; dueWords = []; friends = []; incoming = []; outgoing = []
        searchResults = []; challenges = []; achievements = []; history = []; leaderboard = nil; nearbyPlayers = []
        notice = nil
        savedWorkout = nil; localHistory = []
    }
}

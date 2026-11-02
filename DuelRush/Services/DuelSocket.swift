import Foundation

@MainActor
final class DuelSocket {
    var onFound: ((DuelFound) -> Void)?
    var onResult: ((DuelResult) -> Void)?
    var onFailure: ((String) -> Void)?
    var onChallenge: ((Challenge) -> Void)?
    var onConnected: (() -> Void)?
    private var socket: URLSessionWebSocketTask?
    private var receiver: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private let session = URLSession(configuration: .ephemeral)
    private var decoder = STOMPStreamDecoder()
    private(set) var connected = false
    private(set) var connecting = false
    private var generation = UUID()

    func connect(token: String) {
        disconnect()
        let currentGeneration = generation
        connecting = true
        let url = URL(string: "wss://duelrush-api-2026.onrender.com/ws/websocket")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let task = session.webSocketTask(with: request)
        socket = task
        task.resume()
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            guard let self, self.generation == currentGeneration, !self.connected else { return }
            self.disconnect()
            self.onFailure?(L10n.text("Не удалось подключиться к дуэлям. Попробуйте снова."))
        }
        receiver = Task { [weak self] in
            guard let self else { return }
            do {
                try await task.send(.string(STOMPFrame(command: "CONNECT", headers: [
                    "accept-version": "1.2", "host": url.host!, "heart-beat": "0,0", "Authorization": "Bearer \(token)"
                ]).encoded))
                while !Task.isCancelled {
                    let message = try await task.receive()
                    guard self.generation == currentGeneration else { return }
                    switch message {
                    case .string(let raw): try await self.consume(Data(raw.utf8), generation: currentGeneration)
                    case .data(let data): try await self.consume(data, generation: currentGeneration)
                    @unknown default: break
                    }
                }
            } catch {
                if !Task.isCancelled && self.generation == currentGeneration {
                    self.disconnect()
                    self.onFailure?(L10n.text("Связь с дуэлью потеряна. Результат можно проверить в истории."))
                }
            }
        }
    }

    private func consume(_ raw: Data, generation currentGeneration: UUID) async throws {
        let frames = try decoder.append(raw)
        for frame in frames {
            guard generation == currentGeneration else { return }
            if frame.command == "CONNECTED" {
                timeout?.cancel()
                let destinations = ["duel-found", "duel-result", "matchmaking-failed", "duel-challenge"]
                for (index, destination) in destinations.enumerated() {
                    guard generation == currentGeneration else { return }
                    try await send(STOMPFrame(command: "SUBSCRIBE", headers: [
                        "id": "ios-\(index)", "destination": "/user/queue/\(destination)", "ack": "auto"
                    ]))
                }
                guard generation == currentGeneration else { return }
                connected = true
                connecting = false
                onConnected?()
            } else if frame.command == "ERROR" {
                disconnect()
                onFailure?(L10n.text("Сервер отклонил подключение. Попробуйте войти заново."))
                return
            } else if frame.command == "MESSAGE" {
                let data = Data(frame.body.utf8)
                let decoder = JSONDecoder()
                switch frame.headers["destination"]?.split(separator: "/").last {
                case "duel-found": onFound?(try decoder.decode(DuelFound.self, from: data))
                case "duel-result": onResult?(try decoder.decode(DuelResult.self, from: data))
                case "duel-challenge": onChallenge?(try decoder.decode(Challenge.self, from: data))
                case "matchmaking-failed":
                    let value = try decoder.decode([String: String].self, from: data)
                    onFailure?(value["reason"] ?? L10n.text("Соперник пока не найден."))
                default: break
                }
            }
        }
    }

    func join(difficulty: String) async throws {
        guard connected else { throw APIError.invalidResponse }
        let body = String(decoding: try JSONEncoder().encode(["difficulty": difficulty]), as: UTF8.self)
        try await send(STOMPFrame(command: "SEND", headers: [
            "destination": "/app/matchmaking/join", "content-type": "application/json"
        ], body: body))
    }

    func cancelMatchmaking() async throws {
        guard connected else { return }
        try await send(STOMPFrame(command: "SEND", headers: ["destination": "/app/matchmaking/cancel"]))
    }

    private func send(_ frame: STOMPFrame) async throws {
        guard let socket else { throw APIError.invalidResponse }
        try await socket.send(.string(frame.encoded))
    }

    func disconnect() {
        generation = UUID()
        timeout?.cancel()
        timeout = nil
        receiver?.cancel()
        receiver = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        connected = false
        connecting = false
        decoder = STOMPStreamDecoder()
    }
}

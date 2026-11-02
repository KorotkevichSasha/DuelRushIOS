import SwiftUI
import AVFoundation
import Speech

@MainActor
final class SpeechController: ObservableObject {
    @Published var recognized = ""
    @Published var recording = false
    @Published var error: String?
    private let engine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVPlayer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var recordingLimit: Task<Void, Never>?
    private var hasTap = false
    private var generation = UUID()

    func speak(_ text: String, audioURL: String? = nil, speed: Double = 1) {
        stopRecording()
        synthesizer.stopSpeaking(at: .immediate)
        player?.pause()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
            if let url = AppConfig.mediaURL(audioURL) {
                player = AVPlayer(url: url)
                player?.playImmediately(atRate: Float(speed))
            } else {
                let utterance = AVSpeechUtterance(string: text)
                utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
                utterance.rate = AVSpeechUtteranceDefaultSpeechRate * Float(speed)
                synthesizer.speak(utterance)
            }
        } catch { self.error = error.localizedDescription }
    }

    func startRecording() async {
        stop()
        let currentGeneration = generation
        error = nil
        let speechPermission: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        let microphone: Bool = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
        }
        guard generation == currentGeneration, !Task.isCancelled else { return }
        guard speechPermission == .authorized, microphone else {
            error = L10n.text("Разрешите микрофон и распознавание речи в настройках iPhone.")
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            error = L10n.text("Распознавание английской речи сейчас недоступно. Ответ можно ввести вручную.")
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: [.duckOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
            self.request = request
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else { throw APIError.response(0, L10n.text("Микрофон недоступен.")) }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
            hasTap = true
            recognized = ""
            recording = true
            recognition = recognizer.recognitionTask(with: request) { [weak self] result, failure in
                let text = result?.bestTranscription.formattedString
                let final = result?.isFinal == true
                let failureMessage = failure?.localizedDescription
                Task { @MainActor [weak self] in
                    guard let self, self.recording, self.generation == currentGeneration else { return }
                    if let text { self.recognized = text }
                    if final || failureMessage != nil {
                        self.stopRecording()
                        if let failureMessage, self.recognized.isEmpty { self.error = failureMessage }
                    }
                }
            }
            engine.prepare()
            try engine.start()
            recordingLimit = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                self?.stopRecording()
            }
        } catch { stopRecording(); self.error = error.localizedDescription }
    }

    func stopRecording() {
        generation = UUID()
        recording = false
        recordingLimit?.cancel(); recordingLimit = nil
        engine.stop()
        if hasTap { engine.inputNode.removeTap(onBus: 0); hasTap = false }
        request?.endAudio()
        recognition?.cancel(); recognition = nil; request = nil
    }
    func stop() {
        stopRecording()
        synthesizer.stopSpeaking(at: .immediate)
        player?.pause(); player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

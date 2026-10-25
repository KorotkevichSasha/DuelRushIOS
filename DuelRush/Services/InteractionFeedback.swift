import SwiftUI
import AVFoundation

@MainActor
enum InteractionFeedback {
    enum Cue: String { case tap = "ui_tap", correct = "ui_correct", incorrect = "ui_incorrect", reward = "ui_reward" }
    private static var player: AVAudioPlayer?
    static func play(_ cue: Cue) {
        let preferences = UserDefaults.standard
        if preferences.object(forKey: "duelrush.haptics") as? Bool != false {
            if cue == .correct || cue == .reward { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            else if cue == .incorrect { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
            else { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        }
        guard preferences.object(forKey: "duelrush.sounds") as? Bool != false,
              let url = Bundle.main.url(forResource: cue.rawValue, withExtension: "wav") else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            player = try AVAudioPlayer(contentsOf: url)
            player?.volume = cue == .tap ? 0.3 : 0.45
            player?.play()
        } catch { /* Optional effects never block gameplay. */ }
    }
}

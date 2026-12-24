import AVFoundation
import AudioToolbox

@MainActor
final class AlarmSoundPlayer {
    static let shared = AlarmSoundPlayer()
    private var player: AVAudioPlayer?
    private var fallback: Timer?

    func play(_ sound: AlarmSound, repeating: Bool = false) {
        stop()
        if let url = sound.url, let audio = try? AVAudioPlayer(contentsOf: url) {
            try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
            audio.numberOfLoops = repeating ? -1 : 0
            player = audio
            if audio.play() { return }
        }
        AudioServicesPlayAlertSound(1304)
        if repeating {
            fallback = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
                AudioServicesPlayAlertSound(1304)
            }
        }
    }

    func stop() {
        fallback?.invalidate()
        fallback = nil
        player?.stop()
        player = nil
    }
}

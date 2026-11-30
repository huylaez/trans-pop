import AVFoundation

/// Reads a word aloud: Google's voice first, the macOS system voice when Google can't be reached.
/// The audio is kept in memory only while it plays; nothing is cached or written to disk.
final class SpeechPlayer: NSObject, AVAudioPlayerDelegate {
    private let google: GoogleSpeech
    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var fetchTask: Task<Void, Never>?

    init(google: GoogleSpeech = GoogleSpeech()) {
        self.google = google
        super.init()
    }

    private var isBusy: Bool {
        fetchTask != nil || player?.isPlaying == true || synthesizer.isSpeaking
    }

    /// Speaks `text`; if it is already loading or speaking, stops instead (a second click stops).
    /// - Parameter language: Google code of the text's language ("en", "zh-CN", …), if known.
    func toggle(_ text: String, language: String?) {
        if isBusy {
            stop()
            return
        }
        fetchTask = Task { [weak self, google] in
            let audio = try? await google.audio(for: text, language: language ?? "en")
            guard let self, !Task.isCancelled else { return }
            self.fetchTask = nil
            if let audio, self.play(audio) { return }
            self.speakWithSystemVoice(text, language: language)
        }
    }

    func stop() {
        fetchTask?.cancel()
        fetchTask = nil
        player?.stop()
        player = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    // MARK: - Private

    private func play(_ audio: Data) -> Bool {
        guard let player = try? AVAudioPlayer(data: audio) else { return false }
        player.delegate = self
        self.player = player
        return player.play()
    }

    private func speakWithSystemVoice(_ text: String, language: String?) {
        let utterance = AVSpeechUtterance(string: text)
        // Voices use Apple identifiers ("he", "zh-Hans"), not Google codes ("iw", "zh-CN").
        let identifier = language.flatMap(Language.init(code:))?.appleIdentifier ?? language
        if let identifier, let voice = AVSpeechSynthesisVoice(language: identifier) {
            utterance.voice = voice
        }
        synthesizer.speak(utterance)
    }

    // MARK: - AVAudioPlayerDelegate

    /// Release the audio as soon as it has played.
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        MainActor.assumeIsolated {
            if let current = self.player, ObjectIdentifier(current) == finished {
                self.player = nil
            }
        }
    }
}

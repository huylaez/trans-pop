import AVFoundation

/// Reads a word aloud with the system's offline voices.
final class SpeechPlayer {
    private let synthesizer = AVSpeechSynthesizer()

    /// Speaks `text`; if something is already being spoken, stops instead (a second click stops).
    /// - Parameter language: BCP-47 code such as "en" or "vi"; falls back to the system voice.
    func toggle(_ text: String, language: String?) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        if let language, let voice = AVSpeechSynthesisVoice(language: language) {
            utterance.voice = voice
        }
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }
}

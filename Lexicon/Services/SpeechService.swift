import AVFoundation
import Foundation
import Observation

public struct VoiceOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let locale: String
    public let qualityLabel: String
    public let score: Int

    public var displayTitle: String {
        qualityLabel.isEmpty ? name : "\(name) (\(qualityLabel))"
    }
}

/// Offline on-device speech pronunciation service powered by AVSpeechSynthesizer.
/// Strictly excludes robotic legacy Eloquence and novelty voices, and ranks
/// neural / premium / enhanced voices highest automatically.
/// Never streams audio or contacts external servers.
@MainActor
@Observable
public final class SpeechService: NSObject, AVSpeechSynthesizerDelegate {
    public private(set) var isSpeaking: Bool = false
    public private(set) var activeWord: String?

    private let synthesizer = AVSpeechSynthesizer()
    private var audioSessionConfigured = false

    private static let preferredNaturalNames: Set<String> = [
        "Ava", "Zoe", "Nicky", "Samantha", "Allison", "Susan", "Evan", "Aaron",
        "Daniel", "Serena", "Arthur", "Martha", "Kate", "Oliver", "Stephanie", "Simone"
    ]

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    public func isVoiceAvailable(for accent: PronunciationAccent) -> Bool {
        resolvedVoice(for: accent, preferredID: "") != nil
    }

    public func activeVoiceSummary(for accent: PronunciationAccent, preferredID: String) -> String {
        guard let voice = resolvedVoice(for: accent, preferredID: preferredID) else {
            return "Unavailable"
        }
        let label = Self.qualityLabel(for: voice)
        return label.isEmpty ? voice.name : "\(voice.name) · \(label)"
    }

    /// Clean, human-sounding voices available on this device for the selected accent.
    public func availableVoices(for accent: PronunciationAccent) -> [VoiceOption] {
        let locale = accent.speechLocale
        let ranked = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == locale && Self.isNaturalVoice($0) }
            .map { voice in
                VoiceOption(
                    id: voice.identifier,
                    name: voice.name,
                    locale: voice.language,
                    qualityLabel: Self.qualityLabel(for: voice),
                    score: Self.voiceScore(voice)
                )
            }
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.name < rhs.name
            }

        // Deduplicate identical display names keeping only the highest-scoring build (e.g. compact over super-compact)
        var seen = Set<String>()
        return ranked.filter { seen.insert($0.name).inserted }
    }

    public func speak(
        _ word: String,
        accent: PronunciationAccent,
        preferredVoiceID: String = "",
        rate: SpeechRatePreset = .normal
    ) {
        let cleaned = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            if activeWord == cleaned {
                isSpeaking = false
                activeWord = nil
                return
            }
        }

        configureAudioSessionIfNeeded()

        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.voice = resolvedVoice(for: accent, preferredID: preferredVoiceID)
        utterance.rate = rate.avRate
        utterance.pitchMultiplier = 1.0
        utterance.preUtteranceDelay = 0.02
        utterance.postUtteranceDelay = 0.06
        utterance.volume = 1.0

        activeWord = cleaned
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    public func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
        activeWord = nil
    }

    // MARK: - Voice Selection & Filtering

    private func configureAudioSessionIfNeeded() {
        guard !audioSessionConfigured else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true, options: [])
        audioSessionConfigured = true
    }

    private func resolvedVoice(for accent: PronunciationAccent, preferredID: String) -> AVSpeechSynthesisVoice? {
        // Respect explicit user choice if it is still installed on-device
        if !preferredID.isEmpty,
           let explicit = AVSpeechSynthesisVoice(identifier: preferredID),
           explicit.language == accent.speechLocale {
            return explicit
        }

        let candidates = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == accent.speechLocale && Self.isNaturalVoice($0) }
            .sorted { Self.voiceScore($0) > Self.voiceScore($1) }

        if let best = candidates.first {
            return best
        }
        return AVSpeechSynthesisVoice(language: accent.speechLocale)
            ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    /// Filters out Apple novelty voices (Albert, Bad News, Zarvox, Whisper…)
    /// and legacy robotic synthesizers (Eloquence, classic Speech Manager voices).
    private static func isNaturalVoice(_ voice: AVSpeechSynthesisVoice) -> Bool {
        if voice.voiceTraits.contains(.isNoveltyVoice) { return false }
        let id = voice.identifier.lowercased()
        if id.contains("com.apple.eloquence.") { return false }
        if id.contains("com.apple.speech.synthesis.voice.") { return false }
        return true
    }

    private static func voiceScore(_ voice: AVSpeechSynthesisVoice) -> Int {
        var score = 0
        let id = voice.identifier.lowercased()

        // Tier 1: Neural / Premium
        if voice.quality == .premium || id.contains("gryphon-neural") || id.contains("neural") {
            score += 1000
        }
        // Tier 2: Enhanced
        else if voice.quality == .enhanced {
            score += 500
        }

        // Tier 3: Full compact over super-compact
        if id.contains(".voice.compact.") {
            score += 200
        } else if id.contains(".voice.super-compact.") {
            score += 100
        }

        // Prefer clear, natural reference voices on tie
        if preferredNaturalNames.contains(voice.name) {
            score += 50
        }
        return score
    }

    private static func qualityLabel(for voice: AVSpeechSynthesisVoice) -> String {
        let id = voice.identifier.lowercased()
        if voice.quality == .premium || id.contains("gryphon-neural") || id.contains("neural") {
            return "Neural"
        }
        if voice.quality == .enhanced {
            return "Enhanced"
        }
        return ""
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.activeWord = nil
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.activeWord = nil
        }
    }
}

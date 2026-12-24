import Foundation
import Observation
import SwiftUI

public enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    public var id: String { rawValue }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

@MainActor
@Observable
public final class AppSettings {
    private let defaults: UserDefaults

    public var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) }
    }

    public var accent: PronunciationAccent {
        didSet { defaults.set(accent.rawValue, forKey: Keys.accent) }
    }

    public var useSerifHeadwords: Bool {
        didSet { defaults.set(useSerifHeadwords, forKey: Keys.serifHeadwords) }
    }

    public var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.haptics) }
    }

    public var dailyGoal: Int {
        didSet { defaults.set(dailyGoal, forKey: Keys.dailyGoal) }
    }

    public var showExamplesExpanded: Bool {
        didSet { defaults.set(showExamplesExpanded, forKey: Keys.showExamples) }
    }

    public var saveSearchHistory: Bool {
        didSet { defaults.set(saveSearchHistory, forKey: Keys.saveHistory) }
    }

    /// Optional explicit AVSpeechSynthesisVoice identifier chosen by the user.
    /// Empty string means automatically pick the highest-quality natural voice.
    public var preferredVoiceID: String {
        didSet { defaults.set(preferredVoiceID, forKey: Keys.preferredVoiceID) }
    }

    /// Speech rate preset for pronunciation playback.
    public var speechRatePreset: SpeechRatePreset {
        didSet { defaults.set(speechRatePreset.rawValue, forKey: Keys.speechRatePreset) }
    }

    private enum Keys {
        static let appearance = "lexicon.appearance"
        static let accent = "lexicon.accent"
        static let serifHeadwords = "lexicon.serifHeadwords"
        static let haptics = "lexicon.haptics"
        static let dailyGoal = "lexicon.dailyGoal"
        static let showExamples = "lexicon.showExamples"
        static let saveHistory = "lexicon.saveHistory"
        static let preferredVoiceID = "lexicon.preferredVoiceID"
        static let speechRatePreset = "lexicon.speechRatePreset"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let appRaw = defaults.string(forKey: Keys.appearance) ?? AppAppearance.system.rawValue
        self.appearance = AppAppearance(rawValue: appRaw) ?? .system

        let accentRaw = defaults.string(forKey: Keys.accent) ?? PronunciationAccent.us.rawValue
        self.accent = PronunciationAccent(rawValue: accentRaw) ?? .us

        self.useSerifHeadwords = defaults.object(forKey: Keys.serifHeadwords) as? Bool ?? true
        self.hapticsEnabled = defaults.object(forKey: Keys.haptics) as? Bool ?? true
        let goal = defaults.integer(forKey: Keys.dailyGoal)
        self.dailyGoal = goal > 0 ? goal : 10
        self.showExamplesExpanded = defaults.object(forKey: Keys.showExamples) as? Bool ?? true
        self.saveSearchHistory = defaults.object(forKey: Keys.saveHistory) as? Bool ?? true
        self.preferredVoiceID = defaults.string(forKey: Keys.preferredVoiceID) ?? ""
        let rateRaw = defaults.string(forKey: Keys.speechRatePreset) ?? SpeechRatePreset.normal.rawValue
        self.speechRatePreset = SpeechRatePreset(rawValue: rateRaw) ?? .normal
    }
}

public enum SpeechRatePreset: String, CaseIterable, Identifiable, Sendable {
    case slow = "Slow"
    case clear = "Clear"
    case normal = "Natural"

    public var id: String { rawValue }

    public var avRate: Float {
        switch self {
        case .slow: 0.36
        case .clear: 0.44
        case .normal: 0.50
        }
    }
}

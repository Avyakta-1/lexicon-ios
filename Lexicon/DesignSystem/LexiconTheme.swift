import SwiftUI
import UIKit

public enum LexiconTheme {
    /// Refined slate-indigo ink accent (matches app icon & AccentColor asset).
    public static let accent = Color("AccentColor")

    /// Warm editorial brass highlight reserved sparingly for Word of the Day & mastered badges.
    public static let gold = Color(red: 0.72, green: 0.54, blue: 0.28)

    /// Subtle semantic colors for parts of speech.
    public static func posColor(_ pos: PartOfSpeech) -> Color {
        switch pos {
        case .noun: Color(red: 0.20, green: 0.36, blue: 0.55)
        case .verb: Color(red: 0.19, green: 0.48, blue: 0.39)
        case .adjective: Color(red: 0.56, green: 0.33, blue: 0.45)
        case .adverb: Color(red: 0.58, green: 0.42, blue: 0.22)
        }
    }

    public static func headwordFont(size: CGFloat = 38, weight: Font.Weight = .regular, useSerif: Bool = true) -> Font {
        .system(size: size, weight: weight, design: useSerif ? .serif : .default)
    }

    public static func headwordTitleFont(useSerif: Bool = true) -> Font {
        .system(.title3, design: useSerif ? .serif : .default).weight(.medium)
    }

    public static let cardCornerRadius: CGFloat = 14
    public static let sectionSpacing: CGFloat = 24
    public static let horizontalPadding: CGFloat = 20
}

@MainActor
public enum Haptics {
    public static func light(enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    public static func medium(enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    public static func selection(enabled: Bool) {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    public static func success(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    public static func warning(enabled: Bool) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

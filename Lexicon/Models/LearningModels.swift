import Foundation

/// Persisted SM-2 spaced repetition state for a single vocabulary word.
public struct FlashcardProgress: Identifiable, Hashable, Sendable, Codable {
    public let wordID: Int
    public var id: Int { wordID }
    public var repetitions: Int
    public var intervalDays: Int
    public var easeFactor: Double
    public var nextReviewDate: Date
    public var lastReviewedAt: Date?
    public var totalCorrect: Int
    public var totalAttempts: Int

    public static func initial(wordID: Int, now: Date = .now) -> FlashcardProgress {
        FlashcardProgress(
            wordID: wordID,
            repetitions: 0,
            intervalDays: 0,
            easeFactor: 2.5,
            nextReviewDate: now,
            lastReviewedAt: nil,
            totalCorrect: 0,
            totalAttempts: 0
        )
    }

    public var isDue: Bool {
        nextReviewDate <= .now
    }

    public var isMastered: Bool {
        repetitions >= 3 && intervalDays >= 6
    }

    public var accuracy: Double {
        guard totalAttempts > 0 else { return 0 }
        return Double(totalCorrect) / Double(totalAttempts)
    }
}

public enum ReviewRating: Int, CaseIterable, Identifiable, Sendable {
    case again = 1
    case hard = 2
    case good = 3
    case easy = 4

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .again: "Again"
        case .hard: "Hard"
        case .good: "Good"
        case .easy: "Easy"
        }
    }

    public var subtitle: String {
        switch self {
        case .again: "Review now"
        case .hard: "Shorter"
        case .good: "Normal"
        case .easy: "Longer"
        }
    }
}

public enum StudyMode: String, CaseIterable, Identifiable, Sendable {
    case flashcards = "Flashcards"
    case definitionRecall = "Active Recall"
    case wordToMeaning = "Word → Meaning"
    case meaningToWord = "Meaning → Word"

    public var id: String { rawValue }

    public var subtitle: String {
        switch self {
        case .flashcards: "Spaced repetition flip cards"
        case .definitionRecall: "Type the word from its meaning"
        case .wordToMeaning: "Quiz: pick the right definition"
        case .meaningToWord: "Quiz: pick the matching word"
        }
    }

    public var systemImage: String {
        switch self {
        case .flashcards: "rectangle.stack"
        case .definitionRecall: "keyboard"
        case .wordToMeaning: "text.alignleft"
        case .meaningToWord: "character.cursor.ibeam"
        }
    }
}

public enum QuizQuestionKind: Sendable {
    case wordToMeaning
    case meaningToWord
}

public struct QuizOption: Identifiable, Hashable, Sendable {
    public let id: Int
    public let label: String
    public let sublabel: String?
    public let isCorrect: Bool
}

public struct QuizQuestion: Identifiable, Sendable {
    public let id: UUID
    public let target: WordSummary
    public let kind: QuizQuestionKind
    public let promptTitle: String
    public let promptDetail: String?
    public let options: [QuizOption]
}

public struct LearningStats: Sendable {
    public let totalReviewedToday: Int
    public let dailyGoal: Int
    public let currentStreak: Int
    public let dueCount: Int
    public let masteredCount: Int
    public let trackedCount: Int

    public static let empty = LearningStats(
        totalReviewedToday: 0,
        dailyGoal: 10,
        currentStreak: 0,
        dueCount: 0,
        masteredCount: 0,
        trackedCount: 0
    )

    public var dailyProgress: Double {
        guard dailyGoal > 0 else { return 0 }
        return min(1.0, Double(totalReviewedToday) / Double(dailyGoal))
    }
}

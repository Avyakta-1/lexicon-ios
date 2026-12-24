import Foundation

/// Pure, testable SM-2 spaced repetition scheduler & offline quiz builder.
public enum LearningEngine {
    /// Updates a word's SM-2 spaced repetition state based on user recall rating.
    public static func applyReview(
        _ rating: ReviewRating,
        to current: FlashcardProgress,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> FlashcardProgress {
        var next = current
        next.totalAttempts += 1
        next.lastReviewedAt = now

        let quality: Double
        switch rating {
        case .again: quality = 1
        case .hard: quality = 3
        case .good: quality = 4
        case .easy: quality = 5
        }

        if rating == .again {
            next.repetitions = 0
            next.intervalDays = 0
            next.nextReviewDate = now
        } else {
            next.totalCorrect += 1
            if next.repetitions == 0 {
                next.intervalDays = rating == .easy ? 3 : 1
            } else if next.repetitions == 1 {
                next.intervalDays = rating == .hard ? 3 : (rating == .easy ? 8 : 6)
            } else {
                let multiplier: Double = switch rating {
                case .hard: 1.2
                case .good: next.easeFactor
                case .easy: next.easeFactor * 1.3
                case .again: 1.0
                }
                next.intervalDays = max(1, Int((Double(next.intervalDays) * multiplier).rounded()))
            }
            next.repetitions += 1
            next.nextReviewDate = calendar.date(byAdding: .day, value: next.intervalDays, to: now) ?? now.addingTimeInterval(Double(next.intervalDays) * 86_400)
        }

        let delta = 0.1 - (5.0 - quality) * (0.08 + (5.0 - quality) * 0.02)
        next.easeFactor = max(1.3, next.easeFactor + delta)
        return next
    }

    public static func intervalPreview(for rating: ReviewRating, current: FlashcardProgress) -> String {
        let preview = applyReview(rating, to: current)
        if preview.intervalDays == 0 { return "Now" }
        if preview.intervalDays == 1 { return "1 day" }
        return "\(preview.intervalDays) days"
    }

    /// Generates offline multiple-choice quiz questions using saved words (or discovery words)
    /// and same-POS distractors drawn directly from the bundled dictionary database.
    public static func buildQuiz(
        targets: [WordSummary],
        mode: StudyMode,
        database: DictionaryDatabase
    ) async -> [QuizQuestion] {
        var questions: [QuizQuestion] = []
        let allTargetIDs = Set(targets.map(\.id))

        for (index, target) in targets.enumerated() {
            let kind: QuizQuestionKind
            switch mode {
            case .wordToMeaning:
                kind = .wordToMeaning
            case .meaningToWord:
                kind = .meaningToWord
            default:
                kind = index.isMultiple(of: 2) ? .wordToMeaning : .meaningToWord
            }

            let distractors = await database.quizDistractors(
                pos: target.primaryPOS,
                excluding: allTargetIDs,
                count: 3
            )
            guard distractors.count >= 3 else { continue }

            let options: [QuizOption]
            let promptTitle: String
            let promptDetail: String?

            switch kind {
            case .wordToMeaning:
                promptTitle = target.word
                promptDetail = target.ipaUS ?? target.primaryPOS.displayName
                var opts = [QuizOption(id: target.id, label: target.primaryDefinition, sublabel: nil, isCorrect: true)]
                opts.append(contentsOf: distractors.map {
                    QuizOption(id: $0.id, label: $0.primaryDefinition, sublabel: nil, isCorrect: false)
                })
                options = opts.shuffled()

            case .meaningToWord:
                promptTitle = target.primaryDefinition
                promptDetail = target.primaryPOS.displayName
                var opts = [QuizOption(id: target.id, label: target.word, sublabel: target.ipaUS, isCorrect: true)]
                opts.append(contentsOf: distractors.map {
                    QuizOption(id: $0.id, label: $0.word, sublabel: $0.ipaUS, isCorrect: false)
                })
                options = opts.shuffled()
            }

            questions.append(
                QuizQuestion(
                    id: UUID(),
                    target: target,
                    kind: kind,
                    promptTitle: promptTitle,
                    promptDetail: promptDetail,
                    options: options
                )
            )
        }
        return questions
    }
}

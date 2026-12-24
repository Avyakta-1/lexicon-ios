import SwiftUI

struct LearnHomeView: View {
    let database: DictionaryDatabase
    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(AppSettings.self) private var settings

    @State private var activeMode: StudyMode?
    @State private var sessionWords: [WordSummary] = []
    @State private var isPreparing = false

    private var stats: LearningStats {
        vocabulary.stats(dailyGoal: settings.dailyGoal)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    progressHeader

                    // Study Modes
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeaderView("Practice Modes")

                        ForEach(StudyMode.allCases) { mode in
                            Button {
                                Haptics.light(enabled: settings.hapticsEnabled)
                                startSession(mode: mode)
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: mode.systemImage)
                                        .font(.title3)
                                        .foregroundStyle(LexiconTheme.accent)
                                        .frame(width: 40, height: 40)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(LexiconTheme.accent.opacity(0.10))
                                        )

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(mode.rawValue)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(mode.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(14)
                                .background(
                                    RoundedRectangle(cornerRadius: LexiconTheme.cardCornerRadius, style: .continuous)
                                        .fill(Color(.secondarySystemGroupedBackground))
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(isPreparing)
                        }
                    }

                    // Source note
                    Text(vocabulary.savedWords.count >= 4
                         ? "Sessions prioritise your \(vocabulary.savedWords.count) saved words due for spaced repetition."
                         : "Save words to study your own deck. Until then, sessions draw curated vocabulary directly from the offline dictionary.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                }
                .padding(.horizontal, LexiconTheme.horizontalPadding)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Learn")
            .fullScreenCover(item: $activeMode) { mode in
                switch mode {
                case .flashcards:
                    FlashcardSessionView(
                        words: sessionWords,
                        database: database
                    )
                case .definitionRecall:
                    ActiveRecallSessionView(
                        words: sessionWords,
                        database: database
                    )
                case .wordToMeaning, .meaningToWord:
                    QuizSessionView(
                        words: sessionWords,
                        mode: mode,
                        database: database
                    )
                }
            }
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 16) {
            HStack(spacing: 18) {
                ZStack {
                    Circle()
                        .stroke(Color(.tertiarySystemFill), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: stats.dailyProgress)
                        .stroke(LexiconTheme.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.4), value: stats.dailyProgress)
                    VStack(spacing: 1) {
                        Text("\(stats.totalReviewedToday)")
                            .font(.title2.weight(.semibold).monospacedDigit())
                        Text("of \(stats.dailyGoal)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 84, height: 84)

                VStack(alignment: .leading, spacing: 6) {
                    Text(stats.totalReviewedToday >= stats.dailyGoal ? "Daily goal reached" : "Daily review goal")
                        .font(.headline)
                    Text("Keep practicing a few minutes a day — everything stays offline and private.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            HStack {
                statMetric(value: "\(stats.dueCount)", label: "Due")
                Spacer()
                statMetric(value: "\(stats.masteredCount)", label: "Mastered")
                Spacer()
                statMetric(value: "\(stats.currentStreak)", label: "Day Streak")
                Spacer()
                statMetric(value: "\(vocabulary.savedWords.count)", label: "Saved")
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func statMetric(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 54)
    }

    private func startSession(mode: StudyMode) {
        isPreparing = true
        Task {
            let saved = vocabulary.savedWords
            if saved.count >= 4 {
                let sorted = saved.sorted { lhs, rhs in
                    let p1 = vocabulary.progressByWordID[lhs.id]?.nextReviewDate ?? .distantPast
                    let p2 = vocabulary.progressByWordID[rhs.id]?.nextReviewDate ?? .distantPast
                    return p1 < p2
                }
                sessionWords = Array(sorted.prefix(10)).map(\.summary)
            } else {
                var pool = saved.map(\.summary)
                let needed = max(0, 8 - pool.count)
                if needed > 0 {
                    let discovered = await database.exploreWords(limit: needed)
                    let existingIDs = Set(pool.map(\.id))
                    pool.append(contentsOf: discovered.filter { !existingIDs.contains($0.id) })
                }
                sessionWords = pool
            }
            isPreparing = false
            activeMode = mode
        }
    }
}

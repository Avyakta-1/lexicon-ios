import SwiftUI

struct FlashcardSessionView: View {
    let words: [WordSummary]
    let database: DictionaryDatabase

    @Environment(\.dismiss) private var dismiss
    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(AppSettings.self) private var settings

    @State private var queue: [WordSummary] = []
    @State private var currentIndex = 0
    @State private var isRevealed = false
    @State private var completedCount = 0
    @State private var currentExample: String?

    private var isComplete: Bool {
        currentIndex >= queue.count
    }

    private var currentWord: WordSummary? {
        guard !isComplete else { return nil }
        return queue[currentIndex]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if !queue.isEmpty && !isComplete {
                    ProgressView(value: Double(currentIndex), total: Double(queue.count))
                        .tint(LexiconTheme.accent)
                        .padding(.horizontal, 20)
                }

                Spacer()

                if let word = currentWord {
                    flashcard(word)
                        .padding(.horizontal, 20)
                        .onTapGesture {
                            withAnimation(.spring(duration: 0.28)) {
                                isRevealed.toggle()
                            }
                            Haptics.light(enabled: settings.hapticsEnabled)
                        }
                } else {
                    completionView
                }

                Spacer()

                if let word = currentWord {
                    if isRevealed {
                        ratingBar(for: word)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 16)
                    } else {
                        Button {
                            withAnimation(.spring(duration: 0.28)) {
                                isRevealed = true
                            }
                            Haptics.light(enabled: settings.hapticsEnabled)
                        } label: {
                            Text("Show Answer")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Flashcards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if !isComplete && !queue.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Text("\(currentIndex + 1)/\(queue.count)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onAppear {
                queue = words
            }
            .task(id: currentWord?.id) {
                currentExample = nil
                guard let id = currentWord?.id else { return }
                let full = await database.entry(id: id)
                currentExample = full?.senses.first?.examples.first
            }
        }
    }

    private func flashcard(_ word: WordSummary) -> some View {
        VStack(spacing: 16) {
            HStack {
                POSBadge(word.primaryPOS, compact: true)
                Spacer()
                AudioPronunciationButton(word: word.word, accent: settings.accent, compact: true)
            }

            Spacer(minLength: 16)

            Text(word.word)
                .font(LexiconTheme.headwordFont(size: 38, weight: .regular, useSerif: settings.useSerifHeadwords))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)

            if let ipa = word.preferredIPA(for: settings.accent) {
                Text(ipa)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            if isRevealed {
                Divider()
                    .padding(.vertical, 8)

                Text(word.primaryDefinition)
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)

                if let example = currentExample {
                    Text("“\(example)”")
                        .font(.subheadline.italic())
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
            } else {
                Text("Tap to reveal definition")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 12)
            }

            Spacer(minLength: 16)
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 340)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.25), lineWidth: 0.75)
        )
    }

    private func ratingBar(for word: WordSummary) -> some View {
        let currentProgress = vocabulary.progressByWordID[word.id] ?? .initial(wordID: word.id)
        return VStack(spacing: 8) {
            Text("How well did you recall it?")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ForEach(ReviewRating.allCases) { rating in
                    Button {
                        grade(word: word, rating: rating)
                    } label: {
                        VStack(spacing: 3) {
                            Text(rating.title)
                                .font(.subheadline.weight(.semibold))
                            Text(LearningEngine.intervalPreview(for: rating, current: currentProgress))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(ratingColor(rating).opacity(0.14))
                        )
                        .foregroundStyle(ratingColor(rating))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func ratingColor(_ rating: ReviewRating) -> Color {
        switch rating {
        case .again: .red
        case .hard: .orange
        case .good: LexiconTheme.accent
        case .easy: .green
        }
    }

    private func grade(word: WordSummary, rating: ReviewRating) {
        vocabulary.recordReview(wordID: word.id, rating: rating)
        completedCount += 1
        if rating == .again {
            Haptics.warning(enabled: settings.hapticsEnabled)
            // Re-queue card at end for immediate reinforcement
            queue.append(word)
        } else {
            Haptics.success(enabled: settings.hapticsEnabled)
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            isRevealed = false
            currentIndex += 1
        }
    }

    private var completionView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 56))
                .foregroundStyle(LexiconTheme.accent)
            Text("Session Complete")
                .font(.title2.weight(.semibold))
            Text("You reviewed \(completedCount) cards offline. Spaced repetition schedules are saved on-device.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Button("Done") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 8)
        }
    }
}

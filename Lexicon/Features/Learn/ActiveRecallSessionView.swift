import SwiftUI

/// Dedicated Active Recall mode: displays the definition & part of speech,
/// asks the user to type the matching word from memory, offers a progressive hint,
/// and grades directly into the SM-2 spaced repetition schedule.
struct ActiveRecallSessionView: View {
    let words: [WordSummary]
    let database: DictionaryDatabase

    @Environment(\.dismiss) private var dismiss
    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(AppSettings.self) private var settings
    @FocusState private var isInputFocused: Bool

    @State private var currentIndex = 0
    @State private var typedAnswer = ""
    @State private var hintLevel = 0
    @State private var result: RecallResult?
    @State private var correctCount = 0
    @State private var currentExample: String?

    private enum RecallResult {
        case correct
        case incorrect
        case revealed
    }

    private var isComplete: Bool {
        currentIndex >= words.count
    }

    private var currentWord: WordSummary? {
        guard !isComplete else { return nil }
        return words[currentIndex]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if !words.isEmpty && !isComplete {
                    ProgressView(value: Double(currentIndex), total: Double(words.count))
                        .tint(LexiconTheme.accent)
                        .padding(.horizontal, 20)
                }

                if let word = currentWord {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            promptCard(word)
                            answerSection(word)
                            if let result {
                                feedbackCard(word, result: result)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    }
                    .scrollDismissesKeyboard(.interactively)

                    bottomBar(word)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                } else {
                    Spacer()
                    completionView
                    Spacer()
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Active Recall")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if !isComplete && !words.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Text("\(currentIndex + 1)/\(words.count)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onAppear {
                isInputFocused = true
            }
            .task(id: currentWord?.id) {
                currentExample = nil
                guard let id = currentWord?.id else { return }
                let full = await database.entry(id: id)
                if let ex = full?.senses.first?.examples.first {
                    // Mask the target word inside the example sentence so it doesn't give the answer away
                    currentExample = Self.maskWord(full?.word ?? "", in: ex)
                }
            }
        }
    }

    private func promptCard(_ word: WordSummary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                POSBadge(word.primaryPOS)
                Spacer()
                if hintLevel > 0 {
                    Text(hintText(for: word.word))
                        .font(.subheadline.monospaced().weight(.semibold))
                        .foregroundStyle(LexiconTheme.gold)
                }
            }

            Text(word.primaryDefinition)
                .font(.title3.weight(.medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if let example = currentExample {
                Text("“\(example)”")
                    .font(.subheadline.italic())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func answerSection(_ word: WordSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Type the word…", text: $typedAnswer)
                .font(.title3)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($isInputFocused)
                .disabled(result != nil)
                .onSubmit {
                    if result == nil {
                        checkAnswer(for: word)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: result == nil ? 0.75 : 1.5)
                )

            if result == nil {
                HStack(spacing: 16) {
                    Button {
                        Haptics.light(enabled: settings.hapticsEnabled)
                        hintLevel = min(2, hintLevel + 1)
                    } label: {
                        Label(hintLevel == 0 ? "Show Hint" : (hintLevel == 1 ? "More Hint" : "Hint Shown"), systemImage: "lightbulb")
                            .font(.subheadline.weight(.medium))
                    }
                    .disabled(hintLevel >= 2)

                    Spacer()

                    Button("Reveal Answer") {
                        revealAnswer(for: word)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 2)
            }
        }
    }

    private var borderColor: Color {
        switch result {
        case nil: Color(.separator).opacity(0.35)
        case .correct: .green
        case .incorrect, .revealed: .red
        }
    }

    private func feedbackCard(_ word: WordSummary, result: RecallResult) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: result == .correct ? "checkmark.circle.fill" : "info.circle.fill")
                .font(.title2)
                .foregroundStyle(result == .correct ? .green : .orange)

            VStack(alignment: .leading, spacing: 4) {
                Text(result == .correct ? "Exact match" : (result == .revealed ? "Answer revealed" : "Not quite"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(result == .correct ? .green : .primary)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(word.word)
                        .font(LexiconTheme.headwordTitleFont(useSerif: settings.useSerifHeadwords))
                    if let ipa = word.preferredIPA(for: settings.accent) {
                        Text(ipa)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            AudioPronunciationButton(word: word.word, accent: settings.accent, compact: true)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill((result == .correct ? Color.green : Color.orange).opacity(0.10))
        )
    }

    private func bottomBar(_ word: WordSummary) -> some View {
        Group {
            if result == nil {
                Button {
                    checkAnswer(for: word)
                } label: {
                    Text("Check Answer")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(typedAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else {
                Button {
                    advance()
                } label: {
                    Text(currentIndex == words.count - 1 ? "Finish Session" : "Next Word")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func hintText(for word: String) -> String {
        let letters = Array(word)
        guard !letters.isEmpty else { return "" }
        let revealCount = hintLevel == 1 ? 1 : max(1, min(3, letters.count / 2))
        return letters.enumerated().map { idx, ch in
            if idx < revealCount || ch == " " || ch == "-" {
                return String(ch)
            }
            return "_"
        }.joined(separator: " ")
    }

    private func checkAnswer(for word: WordSummary) {
        let cleaned = typedAnswer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleaned.isEmpty else { return }
        isInputFocused = false
        if cleaned == word.word.lowercased() {
            result = .correct
            correctCount += 1
            vocabulary.recordReview(wordID: word.id, rating: hintLevel == 0 ? .good : .hard)
            Haptics.success(enabled: settings.hapticsEnabled)
        } else {
            result = .incorrect
            vocabulary.recordReview(wordID: word.id, rating: .again)
            Haptics.warning(enabled: settings.hapticsEnabled)
        }
    }

    private func revealAnswer(for word: WordSummary) {
        isInputFocused = false
        result = .revealed
        vocabulary.recordReview(wordID: word.id, rating: .again)
        Haptics.light(enabled: settings.hapticsEnabled)
    }

    private func advance() {
        typedAnswer = ""
        hintLevel = 0
        result = nil
        currentIndex += 1
        if !isComplete {
            isInputFocused = true
        }
    }

    private static func maskWord(_ target: String, in example: String) -> String {
        guard !target.isEmpty else { return example }
        let pattern = "(?i)\\b\(NSRegularExpression.escapedPattern(for: target))\\w*\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return example }
        let range = NSRange(example.startIndex..., in: example)
        return regex.stringByReplacingMatches(in: example, range: range, withTemplate: "_____")
    }

    private var completionView: some View {
        VStack(spacing: 16) {
            Image(systemName: correctCount == words.count && !words.isEmpty ? "star.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(LexiconTheme.accent)
            Text("Recalled \(correctCount) / \(words.count)")
                .font(.title.weight(.semibold).monospacedDigit())
            Text("Your spaced repetition schedule has been updated locally on this device.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)
        }
    }
}

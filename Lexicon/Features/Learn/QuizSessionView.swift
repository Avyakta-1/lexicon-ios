import SwiftUI

struct QuizSessionView: View {
    let words: [WordSummary]
    let mode: StudyMode
    let database: DictionaryDatabase

    @Environment(\.dismiss) private var dismiss
    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(AppSettings.self) private var settings

    @State private var questions: [QuizQuestion] = []
    @State private var currentIndex = 0
    @State private var selectedOptionID: Int?
    @State private var score = 0
    @State private var isLoading = true

    private var isComplete: Bool {
        !isLoading && currentIndex >= questions.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if isLoading {
                    Spacer()
                    ProgressView("Preparing offline quiz…")
                    Spacer()
                } else if isComplete {
                    Spacer()
                    completionView
                    Spacer()
                } else {
                    let question = questions[currentIndex]
                    ProgressView(value: Double(currentIndex), total: Double(questions.count))
                        .tint(LexiconTheme.accent)
                        .padding(.horizontal, 20)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            // Prompt card
                            VStack(alignment: .leading, spacing: 10) {
                                Text(question.kind == .wordToMeaning ? "Choose the best definition" : "Choose the matching word")
                                    .font(.caption.weight(.semibold))
                                    .textCase(.uppercase)
                                    .tracking(0.6)
                                    .foregroundStyle(LexiconTheme.accent)

                                Text(question.promptTitle)
                                    .font(question.kind == .wordToMeaning
                                          ? LexiconTheme.headwordFont(size: 34, useSerif: settings.useSerifHeadwords)
                                          : .title3.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .fixedSize(horizontal: false, vertical: true)

                                if let detail = question.promptDetail {
                                    Text(detail)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(20)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color(.secondarySystemGroupedBackground))
                            )

                            // Options
                            VStack(spacing: 10) {
                                ForEach(question.options) { option in
                                    optionButton(option, question: question)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                    }

                    if selectedOptionID != nil {
                        Button {
                            withAnimation {
                                selectedOptionID = nil
                                currentIndex += 1
                            }
                        } label: {
                            Text(currentIndex == questions.count - 1 ? "Finish Quiz" : "Next Question")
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
            .navigationTitle(mode.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if !isLoading && !isComplete {
                    ToolbarItem(placement: .topBarTrailing) {
                        Text("\(currentIndex + 1)/\(questions.count)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .task {
                questions = await LearningEngine.buildQuiz(targets: words, mode: mode, database: database)
                isLoading = false
            }
        }
    }

    private func optionButton(_ option: QuizOption, question: QuizQuestion) -> some View {
        let answered = selectedOptionID != nil
        let isPicked = selectedOptionID == option.id
        let borderColor: Color = {
            guard answered else { return Color(.separator).opacity(0.28) }
            if option.isCorrect { return .green }
            if isPicked { return .red }
            return Color(.separator).opacity(0.2)
        }()
        let fillColor: Color = {
            guard answered else { return Color(.secondarySystemGroupedBackground) }
            if option.isCorrect { return Color.green.opacity(0.12) }
            if isPicked { return Color.red.opacity(0.12) }
            return Color(.secondarySystemGroupedBackground)
        }()

        return Button {
            guard !answered else { return }
            selectedOptionID = option.id
            if option.isCorrect {
                score += 1
                vocabulary.recordReview(wordID: question.target.id, rating: .good)
                Haptics.success(enabled: settings.hapticsEnabled)
            } else {
                vocabulary.recordReview(wordID: question.target.id, rating: .again)
                Haptics.warning(enabled: settings.hapticsEnabled)
            }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(option.label)
                        .font(question.kind == .meaningToWord
                              ? LexiconTheme.headwordTitleFont(useSerif: settings.useSerifHeadwords)
                              : .subheadline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    if let sub = option.sublabel {
                        Text(sub)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if answered {
                    if option.isCorrect {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else if isPicked {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(fillColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: answered && (option.isCorrect || isPicked) ? 1.5 : 0.75)
            )
        }
        .buttonStyle(.plain)
        .disabled(answered)
    }

    private var completionView: some View {
        VStack(spacing: 16) {
            Image(systemName: score == questions.count && !questions.isEmpty ? "star.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(LexiconTheme.accent)
            Text("Score: \(score) / \(questions.count)")
                .font(.title.weight(.semibold).monospacedDigit())
            Text(questions.isEmpty
                 ? "Not enough words available for this quiz right now."
                 : "Progress updated locally in your spaced repetition deck.")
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

import SwiftUI

struct HomeView: View {
    let database: DictionaryDatabase
    let onJumpToSearch: () -> Void
    let onJumpToLearn: () -> Void

    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(AppSettings.self) private var settings

    @State private var wordOfTheDay: WordEntry?
    @State private var exploreWords: [WordSummary] = []
    @State private var selectedTopic: ExploreTopic?
    @State private var randomEntry: WordEntry?
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    // Prominent Search Entry Trigger
                    searchBarButton

                    // Word of the Day
                    if let wotd = wordOfTheDay {
                        wordOfTheDaySection(wotd)
                    }

                    // Continue Learning
                    continueLearningSection

                    // Recently Viewed Words
                    if !vocabulary.viewedHistory.isEmpty {
                        recentlyViewedSection
                    }

                    // Explore Vocabulary
                    exploreSection
                }
                .padding(.horizontal, LexiconTheme.horizontalPadding)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Lexicon")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    OfflineBadge(inToolbar: true)
                }
            }
            .navigationDestination(for: Int.self) { wordID in
                WordDetailView(wordID: wordID, database: database)
            }
            .navigationDestination(for: ExploreTopic.self) { topic in
                TopicExploreListView(topic: topic, database: database)
            }
            .sheet(item: $randomEntry) { entry in
                NavigationStack {
                    WordDetailView(wordID: entry.id, database: database)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { randomEntry = nil }
                            }
                            ToolbarItem(placement: .topBarTrailing) {
                                Button {
                                    Haptics.light(enabled: settings.hapticsEnabled)
                                    Task {
                                        randomEntry = await database.randomWord()
                                    }
                                } label: {
                                    Label("Another", systemImage: "shuffle")
                                }
                            }
                        }
                }
            }
            .task {
                if wordOfTheDay == nil {
                    wordOfTheDay = await database.wordOfTheDay()
                }
                if exploreWords.isEmpty {
                    exploreWords = await database.exploreWords(limit: 6)
                }
            }
        }
    }

    // MARK: - Sections

    private var searchBarButton: some View {
        Button {
            Haptics.light(enabled: settings.hapticsEnabled)
            onJumpToSearch()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.body.weight(.medium))
                Text("Search 128,000+ English words")
                    .foregroundStyle(.secondary)
                    .font(.body)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color(.separator).opacity(0.28), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search dictionary")
        .accessibilityHint("Opens offline word and definition search")
    }

    private func wordOfTheDaySection(_ entry: WordEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeaderView("Word of the Day")

            Button {
                Haptics.light(enabled: settings.hapticsEnabled)
                path.append(entry.id)
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                            .font(.caption.weight(.semibold))
                            .textCase(.uppercase)
                            .tracking(0.8)
                            .foregroundStyle(LexiconTheme.gold)

                        Spacer()

                        AudioPronunciationButton(word: entry.word, accent: settings.accent, compact: true)
                    }

                    let featuredSense = entry.senses.first(where: { !$0.examples.isEmpty }) ?? entry.senses.first

                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.word)
                            .font(LexiconTheme.headwordFont(size: 36, weight: .regular, useSerif: settings.useSerifHeadwords))
                            .foregroundStyle(.primary)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)

                        HStack(spacing: 8) {
                            if let pos = featuredSense?.pos {
                                POSBadge(pos, compact: true)
                            }
                            if let ipa = entry.preferredIPA(for: settings.accent) {
                                Text(ipa)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    if let first = featuredSense {
                        Text(first.definition)
                            .font(.body)
                            .foregroundStyle(.primary.opacity(0.9))
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        if let example = first.examples.first {
                            Text("“\(example)”")
                                .font(.subheadline.italic())
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }

                    HStack {
                        Text("Read full entry")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(LexiconTheme.accent)
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LexiconTheme.accent)
                        Spacer()
                        let isSaved = vocabulary.isSaved(wordID: entry.id)
                        Button {
                            Haptics.selection(enabled: settings.hapticsEnabled)
                            vocabulary.toggleSave(entry)
                        } label: {
                            Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                                .font(.body)
                                .foregroundStyle(isSaved ? LexiconTheme.accent : .secondary)
                                .frame(width: 34, height: 34)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(isSaved ? "Remove from favourites" : "Save to favourites")
                    }
                    .padding(.top, 2)
                }
                .padding(20)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(LexiconTheme.gold.opacity(0.28), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var continueLearningSection: some View {
        let stats = vocabulary.stats(dailyGoal: settings.dailyGoal)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeaderView("Continue Learning", actionTitle: "Open") {
                onJumpToLearn()
            }

            Button {
                Haptics.light(enabled: settings.hapticsEnabled)
                onJumpToLearn()
            } label: {
                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .stroke(Color(.tertiarySystemFill), lineWidth: 6)
                        Circle()
                            .trim(from: 0, to: stats.dailyProgress)
                            .stroke(LexiconTheme.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text("\(stats.totalReviewedToday)")
                                .font(.headline.monospacedDigit())
                            Text("/\(stats.dailyGoal)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 58, height: 58)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(stats.dueCount > 0 ? "\(stats.dueCount) words due for review" : "Practice vocabulary offline")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text(stats.currentStreak > 0
                             ? "\(stats.currentStreak)-day streak · \(stats.masteredCount) mastered"
                             : "Flashcards, recall & quick quizzes")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: LexiconTheme.cardCornerRadius, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                )
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }

    private var recentlyViewedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeaderView("Recently Viewed")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(vocabulary.viewedHistory.prefix(12)) { item in
                        if let wid = item.wordID {
                            Button {
                                Haptics.light(enabled: settings.hapticsEnabled)
                                path.append(wid)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.query)
                                        .font(.system(.subheadline, design: settings.useSerifHeadwords ? .serif : .default).weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if let pos = item.primaryPOS {
                                        Text(pos.shortLabel)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(LexiconTheme.posColor(pos))
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color(.secondarySystemGroupedBackground))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var exploreSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeaderView("Explore Vocabulary", actionTitle: "Random Word") {
                Haptics.light(enabled: settings.hapticsEnabled)
                Task {
                    randomEntry = await database.randomWord()
                }
            }

            // Topics grid (vertical cards prevent truncation at all screen sizes)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(ExploreTopic.curated) { topic in
                    NavigationLink(value: topic) {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: topic.systemImage)
                                .font(.title3)
                                .foregroundStyle(LexiconTheme.accent)
                            Text(topic.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(topic.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(.secondarySystemGroupedBackground))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // Discover New Words list
            if !exploreWords.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Discover New Words")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            Haptics.light(enabled: settings.hapticsEnabled)
                            Task {
                                exploreWords = await database.exploreWords(limit: 6)
                            }
                        } label: {
                            Label("Refresh", systemImage: "arrow.clockwise")
                                .font(.caption.weight(.medium))
                        }
                    }
                    .padding(.bottom, 8)
                    .padding(.top, 4)

                    VStack(spacing: 0) {
                        ForEach(Array(exploreWords.enumerated()), id: \.element.id) { idx, word in
                            NavigationLink(value: word.id) {
                                WordRowView(summary: word)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if idx < exploreWords.count - 1 {
                                Divider().padding(.leading, 14)
                            }
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: LexiconTheme.cardCornerRadius, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )
                }
            }
        }
    }
}

struct TopicExploreListView: View {
    let topic: ExploreTopic
    let database: DictionaryDatabase
    @State private var words: [WordSummary] = []

    var body: some View {
        List {
            ForEach(words) { word in
                NavigationLink(value: word.id) {
                    WordRowView(summary: word)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { words = await database.exploreWords(topic: topic, limit: 30) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("Shuffle words")
            }
        }
        .task {
            if words.isEmpty {
                words = await database.exploreWords(topic: topic, limit: 30)
            }
        }
    }
}

import SwiftUI

struct WordDetailView: View {
    let wordID: Int
    let database: DictionaryDatabase

    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(AppSettings.self) private var settings
    @Environment(SpeechService.self) private var speech

    @State private var entry: WordEntry?
    @State private var isLoading = true
    @State private var showCollectionsSheet = false
    @State private var showNoteSheet = false
    @State private var selectedAccent: PronunciationAccent?
    @State private var missingWordAlert: String?

    private var activeAccent: PronunciationAccent {
        selectedAccent ?? settings.accent
    }

    var body: some View {
        Group {
            if let entry {
                entryScroll(entry)
            } else if isLoading {
                ProgressView("Loading entry…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView(
                    "Entry Not Found",
                    systemImage: "book.closed",
                    description: Text("This word could not be loaded from the local dictionary.")
                )
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let entry {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    let isSaved = vocabulary.isSaved(wordID: entry.id)
                    Button {
                        Haptics.selection(enabled: settings.hapticsEnabled)
                        vocabulary.toggleSave(entry)
                    } label: {
                        Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                    }
                    .accessibilityLabel(isSaved ? "Remove favourite" : "Save favourite")

                    Menu {
                        Button {
                            showCollectionsSheet = true
                        } label: {
                            Label("Add to Collection…", systemImage: "folder.badge.plus")
                        }

                        Button {
                            if !vocabulary.isSaved(wordID: entry.id) {
                                vocabulary.saveWord(entry.summary)
                            }
                            showNoteSheet = true
                        } label: {
                            Label("Edit Personal Note", systemImage: "note.text")
                        }

                        ShareLink(item: shareText(for: entry)) {
                            Label("Share Entry", systemImage: "square.and.arrow.up")
                        }

                        Divider()

                        Button {
                            UIPasteboard.general.string = entry.word
                            Haptics.success(enabled: settings.hapticsEnabled)
                        } label: {
                            Label("Copy Word", systemImage: "doc.on.doc")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("More actions")
                }
            }
        }
        .sheet(isPresented: $showCollectionsSheet) {
            if let entry {
                AssignCollectionsSheet(word: entry.summary)
            }
        }
        .sheet(isPresented: $showNoteSheet) {
            if let entry {
                NoteEditorSheet(wordID: entry.id, word: entry.word)
            }
        }
        .alert("Not in Dictionary", isPresented: .init(
            get: { missingWordAlert != nil },
            set: { if !$0 { missingWordAlert = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("“\(missingWordAlert ?? "")” does not have a standalone entry in this dictionary.")
        }
        .task(id: wordID) {
            isLoading = true
            let loaded = await database.entry(id: wordID)
            entry = loaded
            isLoading = false
            if let loaded {
                vocabulary.recordView(loaded)
            }
        }
    }

    private func entryScroll(_ entry: WordEntry) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header: Word + Pronunciation + Audio
                headerSection(entry)

                // Personal note preview if present
                if let saved = vocabulary.savedWord(id: entry.id), !saved.note.isEmpty {
                    personalNoteCard(saved.note)
                }

                // Inflected / alternate forms
                if !entry.forms.isEmpty {
                    formsSection(entry.forms)
                }

                // Definitions grouped by part of speech
                ForEach(entry.groupedSenses) { group in
                    senseGroupSection(group)
                }

                // Synonyms & Antonyms summary
                if !entry.allSynonyms.isEmpty {
                    linkedWordsSection(title: "Synonyms", words: entry.allSynonyms, icon: "equal.circle")
                }
                if !entry.allAntonyms.isEmpty {
                    linkedWordsSection(title: "Antonyms", words: entry.allAntonyms, icon: "arrow.left.arrow.right.circle")
                }

                // Related words
                if !entry.allRelated.isEmpty {
                    relatedWordsSection(entry.allRelated)
                }

                // Etymology
                if !entry.etymologies.isEmpty {
                    etymologySection(entry.etymologies)
                }
            }
            .padding(.horizontal, LexiconTheme.horizontalPadding)
            .padding(.top, 16)
            .padding(.bottom, 40)
        }
    }

    private func headerSection(_ entry: WordEntry) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(entry.word)
                .font(LexiconTheme.headwordFont(size: 42, weight: .regular, useSerif: settings.useSerifHeadwords))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            // Pronunciation row
            HStack(spacing: 12) {
                AudioPronunciationButton(word: entry.word, accent: activeAccent)

                if let ipa = entry.preferredIPA(for: activeAccent) {
                    Text(ipa)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .accessibilityLabel("Phonetic pronunciation \(ipa)")
                } else {
                    Text("IPA unavailable")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                }

                Spacer()
            }

            // Show accent toggle only if both US and UK pronunciations exist, or offer speech switching
            if entry.ipaUS != nil || entry.ipaUK != nil {
                HStack(spacing: 10) {
                    if let us = entry.ipaUS {
                        accentChip(.us, ipa: us)
                    }
                    if let uk = entry.ipaUK {
                        accentChip(.uk, ipa: uk)
                    }
                }
            }

            Divider()
                .padding(.top, 4)
        }
    }

    private func accentChip(_ accent: PronunciationAccent, ipa: String) -> some View {
        let isActive = activeAccent == accent
        return Button {
            Haptics.selection(enabled: settings.hapticsEnabled)
            selectedAccent = accent
        } label: {
            HStack(spacing: 5) {
                Text(accent.rawValue)
                    .font(.caption2.weight(.bold))
                Text(ipa)
                    .font(.caption)
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? LexiconTheme.accent : .secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(isActive ? LexiconTheme.accent.opacity(0.12) : Color(.tertiarySystemFill))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(accent.label) pronunciation \(ipa)")
    }

    private func personalNoteCard(_ note: String) -> some View {
        Button {
            showNoteSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label("Your Note", systemImage: "note.text")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LexiconTheme.accent)
                Text(note)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LexiconTheme.accent.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
    }

    private func formsSection(_ forms: [String]) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text("Forms:")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(forms.joined(separator: ", "))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func senseGroupSection(_ group: SenseGroup) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                POSBadge(group.pos)
                Text("\(group.senses.count) \(group.senses.count == 1 ? "sense" : "senses")")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(group.senses.enumerated()), id: \.element.id) { index, sense in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1).")
                            .font(.body.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.tertiary)
                            .frame(minWidth: 20, alignment: .trailing)

                        VStack(alignment: .leading, spacing: 8) {
                            Text(sense.definition)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .lineSpacing(2)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)

                            if settings.showExamplesExpanded && !sense.examples.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(sense.examples.prefix(3), id: \.self) { ex in
                                        Text("“\(ex)”")
                                            .font(.subheadline.italic())
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(.leading, 10)
                                .overlay(alignment: .leading) {
                                    Rectangle()
                                        .fill(LexiconTheme.posColor(group.pos).opacity(0.35))
                                        .frame(width: 2)
                                }
                            }

                            if !sense.synonyms.isEmpty {
                                HStack(alignment: .top, spacing: 6) {
                                    Text("SYN")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.tertiary)
                                        .padding(.top, 2)
                                    Text(sense.synonyms.prefix(6).joined(separator: ", "))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: LexiconTheme.cardCornerRadius, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
        }
    }

    private func linkedWordsSection(title: String, words: [String], icon: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.headline)

            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(words.prefix(20), id: \.self) { term in
                    LinkedWordChip(term: term, database: database) { missing in
                        missingWordAlert = missing
                    }
                }
            }
        }
    }

    private func relatedWordsSection(_ items: [RelatedWord]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Related Words", systemImage: "point.3.connected.trianglepath.dotted")
                .font(.headline)

            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(items.prefix(18)) { rel in
                    LinkedWordChip(term: rel.word, subtitle: rel.relation, database: database) { missing in
                        missingWordAlert = missing
                    }
                }
            }
        }
    }

    private func etymologySection(_ origins: [EtymologyOrigin]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Etymology & Origin", systemImage: "clock.arrow.circlepath")
                .font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(origins) { origin in
                    HStack(alignment: .top, spacing: 8) {
                        Text("←")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(LexiconTheme.gold)
                        Text(origin.formattedLineage)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Text("Source: Etymological WordNet (CC BY-SA 3.0)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 2)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: LexiconTheme.cardCornerRadius, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
        }
    }

    private func shareText(for entry: WordEntry) -> String {
        var lines = [entry.word]
        if let ipa = entry.preferredIPA(for: activeAccent) {
            lines[0] += " \(ipa)"
        }
        for group in entry.groupedSenses {
            lines.append("\n\(group.pos.displayName)")
            for (i, sense) in group.senses.prefix(3).enumerated() {
                lines.append("\(i + 1). \(sense.definition)")
            }
        }
        lines.append("\n— Shared from Lexicon (Offline Dictionary)")
        return lines.joined(separator: "\n")
    }
}

private struct LinkedWordChip: View {
    let term: String
    var subtitle: String? = nil
    let database: DictionaryDatabase
    let onMissing: (String) -> Void

    @Environment(AppSettings.self) private var settings
    @State private var resolvedID: Int?
    @State private var navigate = false

    var body: some View {
        Button {
            Haptics.light(enabled: settings.hapticsEnabled)
            Task {
                if let entry = await database.entry(word: term) {
                    resolvedID = entry.id
                    navigate = true
                } else {
                    onMissing(term)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(term)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(LexiconTheme.accent)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color(.separator).opacity(0.35), lineWidth: 0.6)
            )
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $navigate) {
            if let resolvedID {
                WordDetailView(wordID: resolvedID, database: database)
            }
        }
    }
}

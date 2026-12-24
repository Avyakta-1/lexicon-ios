import SwiftUI

private enum FavouritesSegment: String, CaseIterable, Identifiable {
    case saved = "Saved"
    case collections = "Collections"
    case history = "History"

    var id: String { rawValue }
}

struct FavouritesView: View {
    let database: DictionaryDatabase
    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(AppSettings.self) private var settings

    @State private var segment: FavouritesSegment = .saved
    @State private var filterText = ""
    @State private var showCreateCollection = false
    @State private var showExportSheet = false
    @State private var noteTarget: SavedWord?

    private var filteredSavedWords: [SavedWord] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return vocabulary.savedWords }
        return vocabulary.savedWords.filter {
            $0.word.lowercased().contains(q)
                || $0.primaryDefinition.lowercased().contains(q)
                || $0.note.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("View", selection: $segment) {
                    ForEach(FavouritesSegment.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color(.systemGroupedBackground))

                switch segment {
                case .saved:
                    savedList
                case .collections:
                    collectionsList
                case .history:
                    historyList
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Favourites")
            .searchable(text: $filterText, prompt: "Filter saved words…")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if segment == .collections {
                        Button {
                            showCreateCollection = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("New collection")
                    }
                    if !vocabulary.savedWords.isEmpty {
                        Button {
                            showExportSheet = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Export vocabulary")
                    }
                }
            }
            .navigationDestination(for: Int.self) { wordID in
                WordDetailView(wordID: wordID, database: database)
            }
            .navigationDestination(for: UUID.self) { collectionID in
                CollectionDetailView(collectionID: collectionID, database: database)
            }
            .sheet(isPresented: $showCreateCollection) {
                CreateCollectionSheet()
            }
            .sheet(isPresented: $showExportSheet) {
                ExportVocabularySheet()
            }
            .sheet(item: $noteTarget) { saved in
                NoteEditorSheet(wordID: saved.id, word: saved.word)
            }
        }
    }

    @ViewBuilder
    private var savedList: some View {
        if vocabulary.savedWords.isEmpty {
            ContentUnavailableView(
                "No Saved Words",
                systemImage: "bookmark",
                description: Text("Tap the bookmark icon on any dictionary entry to build your personal offline vocabulary.")
            )
        } else if filteredSavedWords.isEmpty {
            ContentUnavailableView.search(text: filterText)
        } else {
            List {
                ForEach(filteredSavedWords) { saved in
                    NavigationLink(value: saved.id) {
                        VStack(alignment: .leading, spacing: 4) {
                            WordRowView(summary: saved.summary)
                            if !saved.note.isEmpty {
                                Label(saved.note, systemImage: "note.text")
                                    .font(.caption)
                                    .foregroundStyle(LexiconTheme.accent)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            Haptics.warning(enabled: settings.hapticsEnabled)
                            vocabulary.removeSavedWord(id: saved.id)
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            noteTarget = saved
                        } label: {
                            Label("Note", systemImage: "note.text")
                        }
                        .tint(LexiconTheme.accent)
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }

    @ViewBuilder
    private var collectionsList: some View {
        List {
            if vocabulary.collections.isEmpty {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "folder.badge.plus")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("Create Custom Collections")
                            .font(.headline)
                        Text("Organise vocabulary by topic, book, exam, or writing project.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button("New Collection") {
                            showCreateCollection = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
            } else {
                ForEach(vocabulary.collections) { col in
                    NavigationLink(value: col.id) {
                        HStack(spacing: 14) {
                            Image(systemName: col.symbolName)
                                .font(.title3)
                                .foregroundStyle(LexiconTheme.accent)
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(col.name)
                                    .font(.body.weight(.medium))
                                Text("\(col.wordCount) \(col.wordCount == 1 ? "word" : "words")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 3)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            vocabulary.deleteCollection(id: col.id)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    @ViewBuilder
    private var historyList: some View {
        if vocabulary.viewedHistory.isEmpty && vocabulary.searchHistory.isEmpty {
            ContentUnavailableView(
                "No History Yet",
                systemImage: "clock",
                description: Text("Words you look up and searches you run are kept strictly on-device.")
            )
        } else {
            List {
                if !vocabulary.viewedHistory.isEmpty {
                    Section {
                        ForEach(vocabulary.viewedHistory) { item in
                            if let wid = item.wordID {
                                NavigationLink(value: wid) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 8) {
                                                Text(item.query)
                                                    .font(.system(.body, design: settings.useSerifHeadwords ? .serif : .default).weight(.medium))
                                                if let pos = item.primaryPOS {
                                                    POSBadge(pos, compact: true)
                                                }
                                            }
                                            if let def = item.primaryDefinition {
                                                Text(def)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer()
                                        Text(item.timestamp, style: .relative)
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Text("Viewed Words")
                            Spacer()
                            Button("Clear") { vocabulary.clearViewedHistory() }
                                .font(.caption)
                                .textCase(.none)
                        }
                    }
                }

                if !vocabulary.searchHistory.isEmpty {
                    Section {
                        ForEach(vocabulary.searchHistory) { item in
                            HStack {
                                Image(systemName: "magnifyingglass")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(item.query)
                                Spacer()
                                Text(item.timestamp, style: .relative)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    } header: {
                        HStack {
                            Text("Search Queries")
                            Spacer()
                            Button("Clear") { vocabulary.clearSearchHistory() }
                                .font(.caption)
                                .textCase(.none)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }
}

struct CollectionDetailView: View {
    let collectionID: UUID
    let database: DictionaryDatabase
    @Environment(UserVocabularyStore.self) private var vocabulary

    private var collection: WordCollection? {
        vocabulary.collections.first { $0.id == collectionID }
    }

    private var members: [SavedWord] {
        vocabulary.savedWords.filter { $0.collectionIDs.contains(collectionID) }
    }

    var body: some View {
        Group {
            if members.isEmpty {
                ContentUnavailableView(
                    "Empty Collection",
                    systemImage: collection?.symbolName ?? "folder",
                    description: Text("Open any word entry, tap the menu button (⋯), and select Add to Collection.")
                )
            } else {
                List {
                    ForEach(members) { saved in
                        NavigationLink(value: saved.id) {
                            WordRowView(summary: saved.summary)
                        }
                        .swipeActions(edge: .trailing) {
                            Button("Remove from Collection", role: .destructive) {
                                vocabulary.setMembership(word: saved.summary, in: collectionID, isMember: false)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle(collection?.name ?? "Collection")
    }
}

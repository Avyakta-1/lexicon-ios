import SwiftUI

struct SearchView: View {
    let database: DictionaryDatabase
    @Binding var shouldFocusSearch: Bool

    @Environment(UserVocabularyStore.self) private var vocabulary
    @Environment(AppSettings.self) private var settings

    @State private var query = ""
    @State private var scope: SearchScope = .all
    @State private var response: SearchResponse = .empty
    @State private var isSearching = false
    @State private var isSearchFieldPresented = false
    @State private var searchTask: Task<Void, Never>?
    @State private var path: [Int] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Picker("Search scope", selection: $scope) {
                        ForEach(SearchScope.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color(.systemGroupedBackground))
                }

                contentList
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Search")
            .searchable(
                text: $query,
                isPresented: $isSearchFieldPresented,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: scope == .definitions ? "Search inside definitions…" : "Word, partial, or meaning…"
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .onSubmit(of: .search) {
                let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                if settings.saveSearchHistory && trimmed.count >= 2 {
                    vocabulary.recordSearch(query: trimmed)
                }
                if let first = response.results.first, first.word.lowercased() == trimmed.lowercased() {
                    path.append(first.id)
                } else if let suggested = response.suggestions.first, response.results.isEmpty {
                    path.append(suggested.id)
                }
            }
            .onChange(of: query) { _, _ in scheduleSearch() }
            .onChange(of: scope) { _, _ in scheduleSearch() }
            .onChange(of: shouldFocusSearch) { _, newValue in
                if newValue {
                    isSearchFieldPresented = true
                    shouldFocusSearch = false
                }
            }
            .onAppear {
                if shouldFocusSearch {
                    isSearchFieldPresented = true
                    shouldFocusSearch = false
                }
            }
            .navigationDestination(for: Int.self) { wordID in
                WordDetailView(wordID: wordID, database: database)
            }
        }
    }

    @ViewBuilder
    private var contentList: some View {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            emptyQueryView
        } else if response.results.isEmpty && response.suggestions.isEmpty && !isSearching {
            ContentUnavailableView.search(text: trimmed)
        } else {
            List {
                // Typo-tolerant suggestions banner
                if !response.suggestions.isEmpty {
                    Section {
                        ForEach(response.suggestions) { suggestion in
                            Button {
                                Haptics.selection(enabled: settings.hapticsEnabled)
                                if settings.saveSearchHistory {
                                    vocabulary.recordSearch(query: suggestion.word)
                                }
                                path.append(suggestion.id)
                            } label: {
                                WordRowView(summary: suggestion)
                            }
                            .tint(.primary)
                        }
                    } header: {
                        Label("Did you mean…", systemImage: "text.badge.checkmark")
                            .foregroundStyle(LexiconTheme.accent)
                    }
                }

                // Exact, inflection, prefix, substring, or definition matches
                if !response.results.isEmpty {
                    Section {
                        ForEach(response.results) { item in
                            Button {
                                Haptics.light(enabled: settings.hapticsEnabled)
                                if settings.saveSearchHistory {
                                    vocabulary.recordSearch(query: item.word)
                                }
                                path.append(item.id)
                            } label: {
                                WordRowView(summary: item, showMatchBadge: true)
                            }
                            .tint(.primary)
                        }
                    } header: {
                        HStack {
                            Text(response.results.count == 1 ? "1 Result" : "\(response.results.count) Results")
                            Spacer()
                            Text(String(format: "%.1f ms", response.elapsedMilliseconds))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }

    private var emptyQueryView: some View {
        List {
            if !vocabulary.searchHistory.isEmpty {
                Section {
                    ForEach(vocabulary.searchHistory.prefix(15)) { item in
                        Button {
                            query = item.query
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundStyle(.secondary)
                                    .font(.subheadline)
                                Text(item.query)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "arrow.up.left")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                vocabulary.removeSearchHistoryItem(query: item.query)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Recent Searches")
                        Spacer()
                        Button("Clear") {
                            vocabulary.clearSearchHistory()
                        }
                        .font(.caption)
                        .textCase(.none)
                    }
                }
            }

            if !vocabulary.viewedHistory.isEmpty {
                Section("Recently Viewed") {
                    ForEach(vocabulary.viewedHistory.prefix(6)) { item in
                        if let wid = item.wordID {
                            NavigationLink(value: wid) {
                                HStack(spacing: 10) {
                                    Text(item.query)
                                        .font(.system(.body, design: settings.useSerifHeadwords ? .serif : .default))
                                    if let pos = item.primaryPOS {
                                        POSBadge(pos, compact: true)
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                }
            }

            Section {
                tipRow(icon: "text.magnifyingglass", title: "Instant Prefix Search", detail: "Type a few letters like “eloq” for immediate matches.")
                tipRow(icon: "wand.and.stars", title: "Typo Tolerance", detail: "Try “beautifull”, “recieve”, or “definately”.")
                tipRow(icon: "doc.text.magnifyingglass", title: "Definition Search", detail: "Switch to Definitions and search “unexpected fortune”.")
                tipRow(icon: "character.textbox", title: "Partial Word Match", detail: "Switch to Contains and try “graph” or “chron”.")
            } header: {
                Text("Search Tips")
            }
        }
        .listStyle(.insetGrouped)
    }

    private func tipRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(LexiconTheme.accent)
                .frame(width: 24)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func scheduleSearch() {
        searchTask?.cancel()
        let currentQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !currentQuery.isEmpty else {
            response = .empty
            isSearching = false
            return
        }
        isSearching = true
        let currentScope = scope
        searchTask = Task {
            // Very brief debounce keeps typing silky smooth while staying effectively instant
            try? await Task.sleep(for: .milliseconds(45))
            guard !Task.isCancelled else { return }
            let result = await database.search(query: currentQuery, scope: currentScope, limit: 50)
            guard !Task.isCancelled else { return }
            response = result
            isSearching = false
        }
    }
}

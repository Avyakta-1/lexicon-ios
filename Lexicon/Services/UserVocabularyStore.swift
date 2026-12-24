import Foundation
import Observation

/// Persistent local store backed by SQLite in Application Support.
/// Holds favourites, custom collections, notes, search/viewed history, and SM-2 learning progress.
@MainActor
@Observable
public final class UserVocabularyStore {
    public private(set) var savedWords: [SavedWord] = []
    public private(set) var collections: [WordCollection] = []
    public private(set) var searchHistory: [HistoryItem] = []
    public private(set) var viewedHistory: [HistoryItem] = []
    public private(set) var progressByWordID: [Int: FlashcardProgress] = [:]
    public private(set) var reviewedToday: Int = 0
    public private(set) var currentStreak: Int = 0

    private let db: SQLiteConnection
    private let calendar: Calendar

    public init(databaseURL: URL? = nil, calendar: Calendar = .current) throws {
        self.calendar = calendar
        let url: URL
        if let databaseURL {
            url = databaseURL
        } else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let folder = support.appendingPathComponent("Lexicon", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            url = folder.appendingPathComponent("user_data.sqlite")
        }
        self.db = try SQLiteConnection(path: url.path, readOnly: false)
        try createSchema()
        reloadAll()
    }

    private func createSchema() throws {
        try db.execute("""
            CREATE TABLE IF NOT EXISTS saved_words (
                word_id INTEGER PRIMARY KEY,
                word TEXT NOT NULL,
                ipa_us TEXT,
                ipa_uk TEXT,
                primary_pos TEXT NOT NULL,
                primary_def TEXT NOT NULL,
                note TEXT NOT NULL DEFAULT '',
                saved_at REAL NOT NULL
            );

            CREATE TABLE IF NOT EXISTS collections (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                symbol_name TEXT NOT NULL,
                created_at REAL NOT NULL
            );

            CREATE TABLE IF NOT EXISTS collection_words (
                collection_id TEXT NOT NULL,
                word_id INTEGER NOT NULL,
                PRIMARY KEY (collection_id, word_id),
                FOREIGN KEY (collection_id) REFERENCES collections(id) ON DELETE CASCADE,
                FOREIGN KEY (word_id) REFERENCES saved_words(word_id) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS search_history (
                query TEXT PRIMARY KEY,
                timestamp REAL NOT NULL
            );

            CREATE TABLE IF NOT EXISTS viewed_history (
                word_id INTEGER PRIMARY KEY,
                word TEXT NOT NULL,
                primary_pos TEXT NOT NULL,
                primary_def TEXT NOT NULL,
                timestamp REAL NOT NULL
            );

            CREATE TABLE IF NOT EXISTS learning_progress (
                word_id INTEGER PRIMARY KEY,
                repetitions INTEGER NOT NULL,
                interval_days INTEGER NOT NULL,
                ease_factor REAL NOT NULL,
                next_review_at REAL NOT NULL,
                last_reviewed_at REAL,
                total_correct INTEGER NOT NULL,
                total_attempts INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS review_days (
                day_key TEXT PRIMARY KEY,
                count INTEGER NOT NULL
            );
        """)
    }

    public func reloadAll() {
        loadCollections()
        loadSavedWords()
        loadSearchHistory()
        loadViewedHistory()
        loadLearningProgress()
        loadStreakAndToday()
    }

    // MARK: - Favourites

    public func isSaved(wordID: Int) -> Bool {
        savedWords.contains { $0.id == wordID }
    }

    public func savedWord(id: Int) -> SavedWord? {
        savedWords.first { $0.id == id }
    }

    public func toggleSave(_ entry: WordEntry) {
        if isSaved(wordID: entry.id) {
            removeSavedWord(id: entry.id)
        } else {
            saveWord(entry.summary)
        }
    }

    public func saveWord(_ summary: WordSummary, note: String = "") {
        let sql = """
            INSERT INTO saved_words (word_id, word, ipa_us, ipa_uk, primary_pos, primary_def, note, saved_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(word_id) DO UPDATE SET
                word = excluded.word,
                ipa_us = excluded.ipa_us,
                ipa_uk = excluded.ipa_uk,
                primary_pos = excluded.primary_pos,
                primary_def = excluded.primary_def
        """
        try? db.withStatement(sql) { stmt in
            stmt.bind(summary.id, at: 1)
            stmt.bind(summary.word, at: 2)
            stmt.bind(summary.ipaUS, at: 3)
            stmt.bind(summary.ipaUK, at: 4)
            stmt.bind(summary.primaryPOS.rawValue, at: 5)
            stmt.bind(summary.primaryDefinition, at: 6)
            stmt.bind(note, at: 7)
            stmt.bind(Date.now.timeIntervalSince1970, at: 8)
            _ = try stmt.step()
        }
        // Ensure saved words automatically enter the learning queue if not yet tracked
        if progressByWordID[summary.id] == nil {
            upsertProgress(.initial(wordID: summary.id))
        }
        loadSavedWords()
        loadCollections()
        loadLearningProgress()
    }

    public func removeSavedWord(id: Int) {
        try? db.withStatement("DELETE FROM saved_words WHERE word_id = ?") { stmt in
            stmt.bind(id, at: 1)
            _ = try stmt.step()
        }
        loadSavedWords()
        loadCollections()
    }

    public func updateNote(for wordID: Int, note: String) {
        try? db.withStatement("UPDATE saved_words SET note = ? WHERE word_id = ?") { stmt in
            stmt.bind(note, at: 1)
            stmt.bind(wordID, at: 2)
            _ = try stmt.step()
        }
        loadSavedWords()
    }

    // MARK: - Collections

    @discardableResult
    public func createCollection(name: String, symbolName: String = "folder") -> WordCollection? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let id = UUID()
        let now = Date.now
        let sql = "INSERT INTO collections (id, name, symbol_name, created_at) VALUES (?, ?, ?, ?)"
        do {
            try db.withStatement(sql) { stmt in
                stmt.bind(id.uuidString, at: 1)
                stmt.bind(trimmed, at: 2)
                stmt.bind(symbolName, at: 3)
                stmt.bind(now.timeIntervalSince1970, at: 4)
                _ = try stmt.step()
            }
            loadCollections()
            return WordCollection(id: id, name: trimmed, symbolName: symbolName, createdAt: now, wordCount: 0)
        } catch {
            return nil
        }
    }

    public func deleteCollection(id: UUID) {
        try? db.withStatement("DELETE FROM collections WHERE id = ?") { stmt in
            stmt.bind(id.uuidString, at: 1)
            _ = try stmt.step()
        }
        loadCollections()
        loadSavedWords()
    }

    public func renameCollection(id: UUID, name: String, symbolName: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try? db.withStatement("UPDATE collections SET name = ?, symbol_name = ? WHERE id = ?") { stmt in
            stmt.bind(trimmed, at: 1)
            stmt.bind(symbolName, at: 2)
            stmt.bind(id.uuidString, at: 3)
            _ = try stmt.step()
        }
        loadCollections()
    }

    public func setMembership(word: WordSummary, in collectionID: UUID, isMember: Bool) {
        if isMember {
            if !isSaved(wordID: word.id) {
                saveWord(word)
            }
            let sql = "INSERT OR IGNORE INTO collection_words (collection_id, word_id) VALUES (?, ?)"
            try? db.withStatement(sql) { stmt in
                stmt.bind(collectionID.uuidString, at: 1)
                stmt.bind(word.id, at: 2)
                _ = try stmt.step()
            }
        } else {
            let sql = "DELETE FROM collection_words WHERE collection_id = ? AND word_id = ?"
            try? db.withStatement(sql) { stmt in
                stmt.bind(collectionID.uuidString, at: 1)
                stmt.bind(word.id, at: 2)
                _ = try stmt.step()
            }
        }
        loadSavedWords()
        loadCollections()
    }

    // MARK: - History

    public func recordSearch(query rawQuery: String) {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return }
        let sql = """
            INSERT INTO search_history (query, timestamp) VALUES (?, ?)
            ON CONFLICT(query) DO UPDATE SET timestamp = excluded.timestamp
        """
        try? db.withStatement(sql) { stmt in
            stmt.bind(trimmed, at: 1)
            stmt.bind(Date.now.timeIntervalSince1970, at: 2)
            _ = try stmt.step()
        }
        try? db.execute("""
            DELETE FROM search_history WHERE query NOT IN (
                SELECT query FROM search_history ORDER BY timestamp DESC LIMIT 50
            )
        """)
        loadSearchHistory()
    }

    public func recordView(_ entry: WordEntry) {
        let s = entry.summary
        let sql = """
            INSERT INTO viewed_history (word_id, word, primary_pos, primary_def, timestamp)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(word_id) DO UPDATE SET
                word = excluded.word,
                primary_pos = excluded.primary_pos,
                primary_def = excluded.primary_def,
                timestamp = excluded.timestamp
        """
        try? db.withStatement(sql) { stmt in
            stmt.bind(s.id, at: 1)
            stmt.bind(s.word, at: 2)
            stmt.bind(s.primaryPOS.rawValue, at: 3)
            stmt.bind(s.primaryDefinition, at: 4)
            stmt.bind(Date.now.timeIntervalSince1970, at: 5)
            _ = try stmt.step()
        }
        try? db.execute("""
            DELETE FROM viewed_history WHERE word_id NOT IN (
                SELECT word_id FROM viewed_history ORDER BY timestamp DESC LIMIT 100
            )
        """)
        loadViewedHistory()
    }

    public func clearSearchHistory() {
        try? db.execute("DELETE FROM search_history;")
        loadSearchHistory()
    }

    public func clearViewedHistory() {
        try? db.execute("DELETE FROM viewed_history;")
        loadViewedHistory()
    }

    public func removeSearchHistoryItem(query: String) {
        try? db.withStatement("DELETE FROM search_history WHERE query = ?") { stmt in
            stmt.bind(query, at: 1)
            _ = try stmt.step()
        }
        loadSearchHistory()
    }

    // MARK: - Learning Progress

    public func recordReview(wordID: Int, rating: ReviewRating, now: Date = .now) {
        let current = progressByWordID[wordID] ?? .initial(wordID: wordID, now: now)
        let updated = LearningEngine.applyReview(rating, to: current, now: now)
        upsertProgress(updated)
        incrementReviewDay(for: now)
        loadLearningProgress()
        loadStreakAndToday()
    }

    public func stats(dailyGoal: Int) -> LearningStats {
        let savedIDs = Set(savedWords.map(\.id))
        let tracked = progressByWordID.values.filter { savedIDs.isEmpty || savedIDs.contains($0.wordID) }
        let due = tracked.filter(\.isDue).count
        let mastered = tracked.filter(\.isMastered).count
        return LearningStats(
            totalReviewedToday: reviewedToday,
            dailyGoal: dailyGoal,
            currentStreak: currentStreak,
            dueCount: due,
            masteredCount: mastered,
            trackedCount: tracked.count
        )
    }

    public func resetLearningProgress() {
        try? db.execute("DELETE FROM learning_progress; DELETE FROM review_days;")
        loadLearningProgress()
        loadStreakAndToday()
    }

    private func upsertProgress(_ p: FlashcardProgress) {
        let sql = """
            INSERT INTO learning_progress (
                word_id, repetitions, interval_days, ease_factor, next_review_at, last_reviewed_at, total_correct, total_attempts
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(word_id) DO UPDATE SET
                repetitions = excluded.repetitions,
                interval_days = excluded.interval_days,
                ease_factor = excluded.ease_factor,
                next_review_at = excluded.next_review_at,
                last_reviewed_at = excluded.last_reviewed_at,
                total_correct = excluded.total_correct,
                total_attempts = excluded.total_attempts
        """
        try? db.withStatement(sql) { stmt in
            stmt.bind(p.wordID, at: 1)
            stmt.bind(p.repetitions, at: 2)
            stmt.bind(p.intervalDays, at: 3)
            stmt.bind(p.easeFactor, at: 4)
            stmt.bind(p.nextReviewDate.timeIntervalSince1970, at: 5)
            stmt.bind(p.lastReviewedAt?.timeIntervalSince1970, at: 6)
            stmt.bind(p.totalCorrect, at: 7)
            stmt.bind(p.totalAttempts, at: 8)
            _ = try stmt.step()
        }
    }

    private func incrementReviewDay(for date: Date) {
        let key = dayKey(for: date)
        let sql = """
            INSERT INTO review_days (day_key, count) VALUES (?, 1)
            ON CONFLICT(day_key) DO UPDATE SET count = count + 1
        """
        try? db.withStatement(sql) { stmt in
            stmt.bind(key, at: 1)
            _ = try stmt.step()
        }
    }

    // MARK: - Export

    public func exportVocabulary(format: VocabularyExportFormat, collectionID: UUID? = nil) -> String {
        let items: [SavedWord]
        if let collectionID {
            items = savedWords.filter { $0.collectionIDs.contains(collectionID) }
        } else {
            items = savedWords
        }
        let colMap = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0.name) })

        switch format {
        case .csv:
            var lines = ["Word,Part of Speech,IPA (US),IPA (UK),Definition,Note,Collections,Saved At"]
            let formatter = ISO8601DateFormatter()
            for item in items {
                let colNames = item.collectionIDs.compactMap { colMap[$0] }.joined(separator: "; ")
                let fields = [
                    item.word,
                    item.primaryPOS.displayName,
                    item.ipaUS ?? "",
                    item.ipaUK ?? "",
                    item.primaryDefinition,
                    item.note,
                    colNames,
                    formatter.string(from: item.savedAt)
                ].map(Self.csvEscape)
                lines.append(fields.joined(separator: ","))
            }
            return lines.joined(separator: "\n")

        case .json:
            let records = items.map { item in
                VocabularyExportRecord(
                    word: item.word,
                    partOfSpeech: item.primaryPOS.displayName,
                    ipaUS: item.ipaUS,
                    ipaUK: item.ipaUK,
                    definition: item.primaryDefinition,
                    note: item.note,
                    collections: item.collectionIDs.compactMap { colMap[$0] },
                    savedAt: item.savedAt
                )
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = (try? encoder.encode(records)) ?? Data()
            return String(data: data, encoding: .utf8) ?? "[]"

        case .text:
            if items.isEmpty { return "Lexicon — No saved words." }
            return items.map { item in
                var block = "\(item.word)"
                if let ipa = item.ipaUS ?? item.ipaUK {
                    block += "  \(ipa)"
                }
                block += "  (\(item.primaryPOS.shortLabel))\n\(item.primaryDefinition)"
                if !item.note.isEmpty {
                    block += "\nNote: \(item.note)"
                }
                return block
            }.joined(separator: "\n\n---\n\n")
        }
    }

    private static func csvEscape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    // MARK: - Loaders

    private func loadCollections() {
        var result: [WordCollection] = []
        let sql = """
            SELECT c.id, c.name, c.symbol_name, c.created_at, COUNT(cw.word_id)
            FROM collections c
            LEFT JOIN collection_words cw ON cw.collection_id = c.id
            GROUP BY c.id
            ORDER BY c.created_at ASC
        """
        try? db.withStatement(sql) { stmt in
            while try stmt.step() {
                guard let uuid = UUID(uuidString: stmt.string(at: 0)) else { continue }
                result.append(
                    WordCollection(
                        id: uuid,
                        name: stmt.string(at: 1),
                        symbolName: stmt.string(at: 2),
                        createdAt: Date(timeIntervalSince1970: stmt.double(at: 3)),
                        wordCount: stmt.int(at: 4)
                    )
                )
            }
        }
        self.collections = result
    }

    private func loadSavedWords() {
        var memberships: [Int: [UUID]] = [:]
        try? db.withStatement("SELECT collection_id, word_id FROM collection_words") { stmt in
            while try stmt.step() {
                guard let uuid = UUID(uuidString: stmt.string(at: 0)) else { continue }
                memberships[stmt.int(at: 1), default: []].append(uuid)
            }
        }

        var result: [SavedWord] = []
        let sql = """
            SELECT word_id, word, ipa_us, ipa_uk, primary_pos, primary_def, note, saved_at
            FROM saved_words
            ORDER BY saved_at DESC
        """
        try? db.withStatement(sql) { stmt in
            while try stmt.step() {
                let wordID = stmt.int(at: 0)
                result.append(
                    SavedWord(
                        id: wordID,
                        word: stmt.string(at: 1),
                        ipaUS: stmt.optionalString(at: 2),
                        ipaUK: stmt.optionalString(at: 3),
                        primaryPOS: PartOfSpeech.from(code: stmt.string(at: 4)),
                        primaryDefinition: stmt.string(at: 5),
                        note: stmt.string(at: 6),
                        savedAt: Date(timeIntervalSince1970: stmt.double(at: 7)),
                        collectionIDs: memberships[wordID] ?? []
                    )
                )
            }
        }
        self.savedWords = result
    }

    private func loadSearchHistory() {
        var result: [HistoryItem] = []
        try? db.withStatement("SELECT query, timestamp FROM search_history ORDER BY timestamp DESC LIMIT 50") { stmt in
            while try stmt.step() {
                let q = stmt.string(at: 0)
                result.append(
                    HistoryItem(
                        id: "q-\(q)",
                        wordID: nil,
                        query: q,
                        primaryPOS: nil,
                        primaryDefinition: nil,
                        timestamp: Date(timeIntervalSince1970: stmt.double(at: 1))
                    )
                )
            }
        }
        self.searchHistory = result
    }

    private func loadViewedHistory() {
        var result: [HistoryItem] = []
        let sql = "SELECT word_id, word, primary_pos, primary_def, timestamp FROM viewed_history ORDER BY timestamp DESC LIMIT 100"
        try? db.withStatement(sql) { stmt in
            while try stmt.step() {
                let wid = stmt.int(at: 0)
                result.append(
                    HistoryItem(
                        id: "w-\(wid)",
                        wordID: wid,
                        query: stmt.string(at: 1),
                        primaryPOS: PartOfSpeech.from(code: stmt.string(at: 2)),
                        primaryDefinition: stmt.string(at: 3),
                        timestamp: Date(timeIntervalSince1970: stmt.double(at: 4))
                    )
                )
            }
        }
        self.viewedHistory = result
    }

    private func loadLearningProgress() {
        var map: [Int: FlashcardProgress] = [:]
        let sql = """
            SELECT word_id, repetitions, interval_days, ease_factor, next_review_at, last_reviewed_at, total_correct, total_attempts
            FROM learning_progress
        """
        try? db.withStatement(sql) { stmt in
            while try stmt.step() {
                let wid = stmt.int(at: 0)
                let lastReviewed = stmt.optionalInt(at: 5).map { Date(timeIntervalSince1970: Double($0)) }
                map[wid] = FlashcardProgress(
                    wordID: wid,
                    repetitions: stmt.int(at: 1),
                    intervalDays: stmt.int(at: 2),
                    easeFactor: stmt.double(at: 3),
                    nextReviewDate: Date(timeIntervalSince1970: stmt.double(at: 4)),
                    lastReviewedAt: lastReviewed,
                    totalCorrect: stmt.int(at: 6),
                    totalAttempts: stmt.int(at: 7)
                )
            }
        }
        self.progressByWordID = map
    }

    private func loadStreakAndToday() {
        let todayKey = dayKey(for: .now)
        var dayCounts: [String: Int] = [:]
        try? db.withStatement("SELECT day_key, count FROM review_days ORDER BY day_key DESC LIMIT 365") { stmt in
            while try stmt.step() {
                dayCounts[stmt.string(at: 0)] = stmt.int(at: 1)
            }
        }
        self.reviewedToday = dayCounts[todayKey] ?? 0

        var streak = 0
        var cursor = calendar.startOfDay(for: .now)
        // If nothing reviewed yet today, allow streak from yesterday to stay visible
        if dayCounts[todayKey] == nil {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) else {
                self.currentStreak = 0
                return
            }
            cursor = yesterday
        }
        while let count = dayCounts[dayKey(for: cursor)], count > 0 {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        self.currentStreak = streak
    }

    private func dayKey(for date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }
}

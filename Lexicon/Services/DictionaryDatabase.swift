import Foundation
import UIKit

/// Actor-isolated, read-only offline dictionary repository backed by bundled SQLite + FTS5.
public actor DictionaryDatabase {
    private let connection: SQLiteConnection
    private let filePath: String
    private let decoder = JSONDecoder()

    public init(databaseURL: URL? = nil) throws {
        let resolvedURL: URL
        if let databaseURL {
            resolvedURL = databaseURL
        } else if let bundled = Bundle.main.url(forResource: "lexicon", withExtension: "sqlite") {
            resolvedURL = bundled
        } else {
            throw SQLiteError.databaseNotFound
        }
        self.filePath = resolvedURL.path
        self.connection = try SQLiteConnection(path: resolvedURL.path, readOnly: true)
    }

    // MARK: - Metadata

    public func metadata() -> DatabaseMetadata {
        var map: [String: String] = [:]
        try? connection.withStatement("SELECT key, value FROM meta") { stmt in
            while try stmt.step() {
                map[stmt.string(at: 0)] = stmt.string(at: 1)
            }
        }
        let attrs = try? FileManager.default.attributesOfItem(atPath: filePath)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        return DatabaseMetadata(
            wordCount: Int(map["word_count"] ?? "") ?? 0,
            senseCount: Int(map["sense_count"] ?? "") ?? 0,
            ipaUSCount: Int(map["ipa_us_count"] ?? "") ?? 0,
            ipaUKCount: Int(map["ipa_uk_count"] ?? "") ?? 0,
            etymologyCount: Int(map["etymology_count"] ?? "") ?? 0,
            exampleWordCount: Int(map["example_word_count"] ?? "") ?? 0,
            wotdPoolCount: Int(map["wotd_pool_count"] ?? "") ?? 0,
            builtAt: map["built_at"] ?? "",
            fileSizeBytes: size
        )
    }

    // MARK: - Entry Lookup

    public func entry(id: Int) -> WordEntry? {
        guard let row = fetchWordRow(byID: id) else { return nil }
        return buildEntry(from: row)
    }

    public func entry(word: String) -> WordEntry? {
        let normalized = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return nil }
        if let row = fetchWordRow(normalized: normalized, preferredExact: word) {
            return buildEntry(from: row)
        }
        // Check inflected forms (e.g., "aardwolves" -> "aardwolf")
        if let id = lookupFormWordID(normalized: normalized) {
            return entry(id: id)
        }
        return nil
    }

    public func summary(id: Int) -> WordSummary? {
        let sql = """
            SELECT id, word, ipa_us, ipa_uk, primary_pos, primary_def, sense_count, freq_rank
            FROM words WHERE id = ? LIMIT 1
        """
        return try? connection.withStatement(sql) { stmt in
            stmt.bind(id, at: 1)
            guard try stmt.step() else { return nil }
            return readSummary(from: stmt, reason: nil)
        }
    }

    // MARK: - Search Engine

    public func search(query rawQuery: String, scope: SearchScope = .all, limit: Int = 50) async -> SearchResponse {
        let start = CFAbsoluteTimeGetCurrent()
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        let normalized = trimmed.lowercased()

        var results: [WordSummary] = []
        var seenIDs = Set<Int>()
        var suggestions: [WordSummary] = []

        func appendUnique(_ items: [WordSummary]) {
            for item in items where results.count < limit && seenIDs.insert(item.id).inserted {
                results.append(item)
            }
        }

        switch scope {
        case .all:
            // 1. Exact matches
            appendUnique(exactMatches(normalized: normalized))
            // 2. Inflection / alternate spelling matches
            appendUnique(inflectionMatches(normalized: normalized))
            // 3. Fast B-tree prefix matches (ordered by frequency rank)
            if results.count < limit {
                appendUnique(prefixMatches(normalized: normalized, limit: limit - results.count + 10))
            }
            // 4. Substring matches via FTS5 trigram when query >= 3 chars and we want more hits
            if normalized.count >= 3 && results.count < 12 {
                appendUnique(substringMatches(normalized: normalized, limit: 20))
            }
            // 5. Definition search fallback if very few headword matches
            if results.count < 5 && normalized.count >= 3 {
                appendUnique(definitionMatches(query: normalized, limit: 15))
            }
            // 6. Typo-tolerant suggestions when no exact match exists
            let hasExact = results.contains { $0.word.lowercased() == normalized }
            if !hasExact && normalized.count >= 2 {
                suggestions = await typoSuggestions(for: normalized, excluding: seenIDs, limit: 6)
            }

        case .definitions:
            appendUnique(definitionMatches(query: normalized, limit: limit))

        case .contains:
            if normalized.count >= 3 {
                appendUnique(substringMatches(normalized: normalized, limit: limit))
            } else {
                appendUnique(prefixMatches(normalized: normalized, limit: limit))
            }
        }

        let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000.0
        return SearchResponse(query: trimmed, results: results, suggestions: suggestions, elapsedMilliseconds: elapsedMs)
    }

    // MARK: - Discovery

    /// Deterministic offline Word of the Day that stays consistent throughout a calendar day.
    public func wordOfTheDay(date: Date = .now, calendar: Calendar = .current) -> WordEntry? {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let dayKey = (comps.year ?? 2026) * 10000 + (comps.month ?? 1) * 100 + (comps.day ?? 1)
        // Deterministic integer hash for wide daily spread
        let hash = abs((dayKey &* 2654435761) &+ 1013904223)

        var count = 0
        try? connection.withStatement("SELECT COUNT(*) FROM words WHERE is_wotd_eligible = 1") { stmt in
            if try stmt.step() { count = stmt.int(at: 0) }
        }
        guard count > 0 else { return nil }
        let offset = hash % count

        var wordID: Int?
        try? connection.withStatement("SELECT id FROM words WHERE is_wotd_eligible = 1 ORDER BY id LIMIT 1 OFFSET ?") { stmt in
            stmt.bind(offset, at: 1)
            if try stmt.step() { wordID = stmt.int(at: 0) }
        }
        return wordID.flatMap { entry(id: $0) }
    }

    public func randomWord() -> WordEntry? {
        let sql = """
            SELECT id FROM words
            WHERE is_wotd_eligible = 1
            ORDER BY RANDOM()
            LIMIT 1
        """
        var wordID: Int?
        try? connection.withStatement(sql) { stmt in
            if try stmt.step() { wordID = stmt.int(at: 0) }
        }
        return wordID.flatMap { entry(id: $0) }
    }

    public func exploreWords(topic: ExploreTopic? = nil, limit: Int = 20) -> [WordSummary] {
        if let topic, !topic.dbTopics.isEmpty {
            let placeholders = topic.dbTopics.map { _ in "?" }.joined(separator: ",")
            let sql = """
                SELECT DISTINCT w.id, w.word, w.ipa_us, w.ipa_uk, w.primary_pos, w.primary_def, w.sense_count, w.freq_rank
                FROM senses s
                JOIN words w ON w.id = s.word_id
                WHERE s.topic IN (\(placeholders))
                  AND w.freq_rank IS NOT NULL
                  AND w.freq_rank BETWEEN 800 AND 35000
                  AND w.has_example = 1
                ORDER BY RANDOM()
                LIMIT ?
            """
            var out: [WordSummary] = []
            try? connection.withStatement(sql) { stmt in
                for (i, t) in topic.dbTopics.enumerated() {
                    stmt.bind(t, at: Int32(i + 1))
                }
                stmt.bind(limit, at: Int32(topic.dbTopics.count + 1))
                while try stmt.step() {
                    out.append(readSummary(from: stmt, reason: nil))
                }
            }
            if !out.isEmpty { return out }
        }

        let sql = """
            SELECT id, word, ipa_us, ipa_uk, primary_pos, primary_def, sense_count, freq_rank
            FROM words
            WHERE is_wotd_eligible = 1
            ORDER BY RANDOM()
            LIMIT ?
        """
        var out: [WordSummary] = []
        try? connection.withStatement(sql) { stmt in
            stmt.bind(limit, at: 1)
            while try stmt.step() {
                out.append(readSummary(from: stmt, reason: nil))
            }
        }
        return out
    }

    /// Returns random high-quality distractor words for quizzes, excluding specified IDs.
    public func quizDistractors(pos: PartOfSpeech?, excluding excludedIDs: Set<Int>, count: Int) -> [WordSummary] {
        let excludedList = Array(excludedIDs)
        let notInClause = excludedList.isEmpty
            ? ""
            : "AND id NOT IN (\(excludedList.map { _ in "?" }.joined(separator: ",")))"
        let posClause = pos != nil ? "AND primary_pos = ?" : ""
        let sql = """
            SELECT id, word, ipa_us, ipa_uk, primary_pos, primary_def, sense_count, freq_rank
            FROM words
            WHERE is_wotd_eligible = 1 \(posClause) \(notInClause)
            ORDER BY RANDOM()
            LIMIT ?
        """
        var out: [WordSummary] = []
        try? connection.withStatement(sql) { stmt in
            var idx: Int32 = 1
            if let pos {
                stmt.bind(pos.rawValue, at: idx)
                idx += 1
            }
            for id in excludedList {
                stmt.bind(id, at: idx)
                idx += 1
            }
            stmt.bind(count, at: idx)
            while try stmt.step() {
                out.append(readSummary(from: stmt, reason: nil))
            }
        }
        return out
    }

    // MARK: - Private Query Helpers

    private func exactMatches(normalized: String) -> [WordSummary] {
        let sql = """
            SELECT id, word, ipa_us, ipa_uk, primary_pos, primary_def, sense_count, freq_rank
            FROM words
            WHERE normalized = ?
            ORDER BY COALESCE(freq_rank, 999999), word
            LIMIT 5
        """
        var out: [WordSummary] = []
        try? connection.withStatement(sql) { stmt in
            stmt.bind(normalized, at: 1)
            while try stmt.step() {
                out.append(readSummary(from: stmt, reason: .exact))
            }
        }
        return out
    }

    private func inflectionMatches(normalized: String) -> [WordSummary] {
        let sql = """
            SELECT w.id, w.word, w.ipa_us, w.ipa_uk, w.primary_pos, w.primary_def, w.sense_count, w.freq_rank
            FROM word_forms f
            JOIN words w ON w.id = f.word_id
            WHERE f.form_normalized = ?
            ORDER BY COALESCE(w.freq_rank, 999999)
            LIMIT 5
        """
        var out: [WordSummary] = []
        try? connection.withStatement(sql) { stmt in
            stmt.bind(normalized, at: 1)
            while try stmt.step() {
                out.append(readSummary(from: stmt, reason: .inflection(normalized)))
            }
        }
        return out
    }

    private func lookupFormWordID(normalized: String) -> Int? {
        let sql = "SELECT word_id FROM word_forms WHERE form_normalized = ? LIMIT 1"
        return try? connection.withStatement(sql) { stmt in
            stmt.bind(normalized, at: 1)
            return try stmt.step() ? stmt.int(at: 0) : nil
        }
    }

    private func prefixMatches(normalized: String, limit: Int) -> [WordSummary] {
        // Compute strict B-tree upper bound by incrementing the last Unicode scalar
        guard let lastScalar = normalized.unicodeScalars.last,
              let nextScalar = UnicodeScalar(lastScalar.value + 1) else {
            return []
        }
        let upper = String(normalized.dropLast()) + String(nextScalar)
        let sql = """
            SELECT id, word, ipa_us, ipa_uk, primary_pos, primary_def, sense_count, freq_rank
            FROM words
            WHERE normalized >= ? AND normalized < ?
            ORDER BY
                CASE WHEN normalized = ? THEN 0 ELSE 1 END,
                CASE WHEN freq_rank IS NOT NULL THEN 0 ELSE 1 END,
                COALESCE(freq_rank, 999999),
                length(normalized),
                word
            LIMIT ?
        """
        var out: [WordSummary] = []
        try? connection.withStatement(sql) { stmt in
            stmt.bind(normalized, at: 1)
            stmt.bind(upper, at: 2)
            stmt.bind(normalized, at: 3)
            stmt.bind(limit, at: 4)
            while try stmt.step() {
                let word = stmt.string(at: 1)
                let reason: MatchReason = word.lowercased() == normalized ? .exact : .prefix
                out.append(readSummary(from: stmt, reason: reason))
            }
        }
        return out
    }

    private func substringMatches(normalized: String, limit: Int) -> [WordSummary] {
        let escaped = normalized.replacingOccurrences(of: "\"", with: "\"\"")
        let matchExpr = "\"\(escaped)\""
        let sql = """
            SELECT w.id, w.word, w.ipa_us, w.ipa_uk, w.primary_pos, w.primary_def, w.sense_count, w.freq_rank
            FROM words_trigram t
            JOIN words w ON w.id = t.rowid
            WHERE words_trigram MATCH ?
            ORDER BY
                CASE WHEN w.freq_rank IS NOT NULL THEN 0 ELSE 1 END,
                COALESCE(w.freq_rank, 999999),
                length(w.normalized)
            LIMIT ?
        """
        var out: [WordSummary] = []
        try? connection.withStatement(sql) { stmt in
            stmt.bind(matchExpr, at: 1)
            stmt.bind(limit, at: 2)
            while try stmt.step() {
                out.append(readSummary(from: stmt, reason: .contains))
            }
        }
        return out
    }

    private func definitionMatches(query: String, limit: Int) -> [WordSummary] {
        let tokens = query
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 }
        guard !tokens.isEmpty else { return [] }
        let expr = "definitions: " + tokens.map { "\"\($0)\"*" }.joined(separator: " AND ")
        let sql = """
            SELECT w.id, w.word, w.ipa_us, w.ipa_uk, w.primary_pos, w.primary_def, w.sense_count, w.freq_rank
            FROM words_fts f
            JOIN words w ON w.id = f.rowid
            WHERE words_fts MATCH ?
            ORDER BY
                CASE WHEN w.freq_rank IS NOT NULL THEN 0 ELSE 1 END,
                COALESCE(w.freq_rank, 999999),
                bm25(words_fts)
            LIMIT ?
        """
        var out: [WordSummary] = []
        try? connection.withStatement(sql) { stmt in
            stmt.bind(expr, at: 1)
            stmt.bind(limit, at: 2)
            while try stmt.step() {
                out.append(readSummary(from: stmt, reason: .definition))
            }
        }
        return out
    }

    /// Typo-tolerant spelling suggestions using Soundex bucket + prefix-2 bucket +
    /// offline UITextChecker + true Damerau-Levenshtein edit distance ranking.
    private func typoSuggestions(for normalized: String, excluding: Set<Int>, limit: Int) async -> [WordSummary] {
        let maxDistance = normalized.count <= 4 ? 1 : (normalized.count <= 7 ? 2 : 3)
        let minLen = max(2, normalized.count - maxDistance)
        let maxLen = normalized.count + maxDistance
        let sk = Self.soundex(normalized)

        var candidates: [Int: (summary: WordSummary, distance: Int)] = [:]

        // Source A: Phonetic Soundex bucket
        if !sk.isEmpty {
            let sql = """
                SELECT id, word, ipa_us, ipa_uk, primary_pos, primary_def, sense_count, freq_rank
                FROM words
                WHERE skeleton = ?
                  AND length(normalized) BETWEEN ? AND ?
                  AND freq_rank IS NOT NULL
                ORDER BY freq_rank
                LIMIT 200
            """
            try? connection.withStatement(sql) { stmt in
                stmt.bind(sk, at: 1)
                stmt.bind(minLen, at: 2)
                stmt.bind(maxLen, at: 3)
                while try stmt.step() {
                    let s = readSummary(from: stmt, reason: nil)
                    if excluding.contains(s.id) || candidates[s.id] != nil { continue }
                    let d = Self.damerauLevenshtein(normalized, s.word.lowercased())
                    if d > 0 && d <= maxDistance {
                        candidates[s.id] = (s, d)
                    }
                }
            }
        }

        // Source B: Prefix-2 length-bucketed scan (catches initial vowel / consonant typos)
        if normalized.count >= 2 {
            let p2 = String(normalized.prefix(2))
            if let last = p2.unicodeScalars.last, let next = UnicodeScalar(last.value + 1) {
                let p2Upper = String(p2.dropLast()) + String(next)
                let sql = """
                    SELECT id, word, ipa_us, ipa_uk, primary_pos, primary_def, sense_count, freq_rank
                    FROM words
                    WHERE normalized >= ? AND normalized < ?
                      AND length(normalized) BETWEEN ? AND ?
                    ORDER BY CASE WHEN freq_rank IS NOT NULL THEN 0 ELSE 1 END, COALESCE(freq_rank, 999999)
                    LIMIT 250
                """
                try? connection.withStatement(sql) { stmt in
                    stmt.bind(p2, at: 1)
                    stmt.bind(p2Upper, at: 2)
                    stmt.bind(minLen, at: 3)
                    stmt.bind(maxLen, at: 4)
                    while try stmt.step() {
                        let s = readSummary(from: stmt, reason: nil)
                        if excluding.contains(s.id) || candidates[s.id] != nil { continue }
                        let d = Self.damerauLevenshtein(normalized, s.word.lowercased())
                        if d > 0 && d <= maxDistance {
                            candidates[s.id] = (s, d)
                        }
                    }
                }
            }
        }

        // Source C: Apple's on-device offline UITextChecker (works in Airplane Mode)
        let checkerGuesses = await Self.systemSpellGuesses(for: normalized)
        for guess in checkerGuesses {
            for s in exactMatches(normalized: guess.lowercased()) {
                if excluding.contains(s.id) || candidates[s.id] != nil { continue }
                let d = Self.damerauLevenshtein(normalized, s.word.lowercased())
                if d > 0 && d <= maxDistance {
                    candidates[s.id] = (s, d)
                }
            }
        }

        // Rank by edit distance first, then word frequency, then prefix bonus
        let sorted = candidates.values.sorted { lhs, rhs in
            if lhs.distance != rhs.distance { return lhs.distance < rhs.distance }
            let lhsPrefix = lhs.summary.word.lowercased().hasPrefix(String(normalized.prefix(1)))
            let rhsPrefix = rhs.summary.word.lowercased().hasPrefix(String(normalized.prefix(1)))
            if lhsPrefix != rhsPrefix { return lhsPrefix }
            return (lhs.summary.freqRank ?? 999_999) < (rhs.summary.freqRank ?? 999_999)
        }

        return sorted.prefix(limit).map { item in
            let s = item.summary
            return WordSummary(
                id: s.id,
                word: s.word,
                ipaUS: s.ipaUS,
                ipaUK: s.ipaUK,
                primaryPOS: s.primaryPOS,
                primaryDefinition: s.primaryDefinition,
                senseCount: s.senseCount,
                freqRank: s.freqRank,
                matchReason: .suggestion(distance: item.distance)
            )
        }
    }

    @MainActor
    private static func systemSpellGuesses(for word: String) -> [String] {
        let checker = UITextChecker()
        let range = NSRange(location: 0, length: word.utf16.count)
        let guesses = checker.guesses(forWordRange: range, in: word, language: "en_US") ?? []
        return Array(guesses.prefix(6))
    }

    // MARK: - Row Decoding

    private struct RawWordRow {
        let id: Int
        let word: String
        let ipaUS: String?
        let ipaUK: String?
        let formsJSON: String?
        let etymologyJSON: String?
        let freqRank: Int?
    }

    private func fetchWordRow(byID id: Int) -> RawWordRow? {
        let sql = "SELECT id, word, ipa_us, ipa_uk, forms_json, etymology_json, freq_rank FROM words WHERE id = ? LIMIT 1"
        return try? connection.withStatement(sql) { stmt in
            stmt.bind(id, at: 1)
            guard try stmt.step() else { return nil }
            return RawWordRow(
                id: stmt.int(at: 0),
                word: stmt.string(at: 1),
                ipaUS: stmt.optionalString(at: 2),
                ipaUK: stmt.optionalString(at: 3),
                formsJSON: stmt.optionalString(at: 4),
                etymologyJSON: stmt.optionalString(at: 5),
                freqRank: stmt.optionalInt(at: 6)
            )
        }
    }

    private func fetchWordRow(normalized: String, preferredExact: String) -> RawWordRow? {
        let sql = """
            SELECT id, word, ipa_us, ipa_uk, forms_json, etymology_json, freq_rank
            FROM words
            WHERE normalized = ?
            ORDER BY CASE WHEN word = ? THEN 0 ELSE 1 END, COALESCE(freq_rank, 999999)
            LIMIT 1
        """
        return try? connection.withStatement(sql) { stmt in
            stmt.bind(normalized, at: 1)
            stmt.bind(preferredExact, at: 2)
            guard try stmt.step() else { return nil }
            return RawWordRow(
                id: stmt.int(at: 0),
                word: stmt.string(at: 1),
                ipaUS: stmt.optionalString(at: 2),
                ipaUK: stmt.optionalString(at: 3),
                formsJSON: stmt.optionalString(at: 4),
                etymologyJSON: stmt.optionalString(at: 5),
                freqRank: stmt.optionalInt(at: 6)
            )
        }
    }

    private func buildEntry(from row: RawWordRow) -> WordEntry {
        var senses: [SenseEntry] = []
        let sql = """
            SELECT id, synset_id, pos, sense_order, definition, examples_json, synonyms_json, antonyms_json, related_json, topic
            FROM senses
            WHERE word_id = ?
            ORDER BY sense_order
        """
        try? connection.withStatement(sql) { stmt in
            stmt.bind(row.id, at: 1)
            while try stmt.step() {
                let examples = decodeJSON([String].self, from: stmt.optionalString(at: 5)) ?? []
                let synonyms = decodeJSON([String].self, from: stmt.optionalString(at: 6)) ?? []
                let antonyms = decodeJSON([String].self, from: stmt.optionalString(at: 7)) ?? []
                let related = decodeJSON([RelatedWord].self, from: stmt.optionalString(at: 8)) ?? []
                senses.append(
                    SenseEntry(
                        id: stmt.int(at: 0),
                        synsetID: stmt.string(at: 1),
                        pos: PartOfSpeech.from(code: stmt.string(at: 2)),
                        order: stmt.int(at: 3),
                        definition: stmt.string(at: 4),
                        examples: examples,
                        synonyms: synonyms,
                        antonyms: antonyms,
                        related: related,
                        topic: stmt.optionalString(at: 9)
                    )
                )
            }
        }

        let forms = decodeJSON([String].self, from: row.formsJSON) ?? []
        let etymologies = decodeJSON([EtymologyOrigin].self, from: row.etymologyJSON) ?? []

        return WordEntry(
            id: row.id,
            word: row.word,
            ipaUS: row.ipaUS,
            ipaUK: row.ipaUK,
            forms: forms,
            etymologies: etymologies,
            freqRank: row.freqRank,
            senses: senses
        )
    }

    private func readSummary(from stmt: SQLiteStatement, reason: MatchReason?) -> WordSummary {
        WordSummary(
            id: stmt.int(at: 0),
            word: stmt.string(at: 1),
            ipaUS: stmt.optionalString(at: 2),
            ipaUK: stmt.optionalString(at: 3),
            primaryPOS: PartOfSpeech.from(code: stmt.string(at: 4)),
            primaryDefinition: stmt.string(at: 5),
            senseCount: stmt.int(at: 6),
            freqRank: stmt.optionalInt(at: 7),
            matchReason: reason
        )
    }

    private func decodeJSON<T: Decodable>(_ type: T.Type, from json: String?) -> T? {
        guard let json, let data = json.data(using: .utf8) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    // MARK: - Linguistic Utilities

    static func soundex(_ text: String) -> String {
        let letters = text.lowercased().filter { $0.isASCII && $0.isLetter }
        guard let first = letters.first else { return "" }
        func code(_ c: Character) -> Character? {
            switch c {
            case "b", "f", "p", "v": "1"
            case "c", "g", "j", "k", "q", "s", "x", "z": "2"
            case "d", "t": "3"
            case "l": "4"
            case "m", "n": "5"
            case "r": "6"
            default: nil
            }
        }
        var out = String(first).uppercased()
        var prev = code(first)
        for ch in letters.dropFirst() {
            let mapped = code(ch)
            if let mapped, mapped != prev {
                out.append(mapped)
                if out.count == 4 { break }
            }
            prev = mapped
        }
        while out.count < 4 { out.append("0") }
        return out
    }

    /// Optimal string alignment (Damerau-Levenshtein) distance treating adjacent transpositions as cost 1.
    static func damerauLevenshtein(_ a: String, _ b: String) -> Int {
        let s = Array(a.utf8)
        let t = Array(b.utf8)
        let m = s.count
        let n = t.count
        if m == 0 { return n }
        if n == 0 { return m }

        var d = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)
        for i in 0...m { d[i][0] = i }
        for j in 0...n { d[0][j] = j }

        for i in 1...m {
            for j in 1...n {
                let cost = s[i - 1] == t[j - 1] ? 0 : 1
                var best = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
                if i > 1 && j > 1 && s[i - 1] == t[j - 2] && s[i - 2] == t[j - 1] {
                    best = min(best, d[i - 2][j - 2] + 1)
                }
                d[i][j] = best
            }
        }
        return d[m][n]
    }
}

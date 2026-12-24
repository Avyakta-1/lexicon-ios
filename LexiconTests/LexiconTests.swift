import XCTest
@testable import Lexicon

final class LexiconTests: XCTestCase {
    private var db: DictionaryDatabase!

    override func setUpWithError() throws {
        db = try DictionaryDatabase()
    }

    func testDatabaseMetadataIsPopulated() async {
        let meta = await db.metadata()
        XCTAssertGreaterThan(meta.wordCount, 120_000, "Expected 120k+ real headwords")
        XCTAssertGreaterThan(meta.senseCount, 175_000, "Expected 175k+ senses")
        XCTAssertGreaterThan(meta.ipaUSCount, 35_000, "Expected 35k+ US IPA entries")
        XCTAssertGreaterThan(meta.etymologyCount, 20_000, "Expected 20k+ etymologies")
        XCTAssertGreaterThan(meta.wotdPoolCount, 5_000, "Expected 5k+ WOTD eligible words")
        XCTAssertGreaterThan(meta.fileSizeBytes, 50_000_000)
    }

    func testCommonAndUncommonWordLookup() async {
        let beautiful = await db.entry(word: "beautiful")
        XCTAssertNotNil(beautiful)
        XCTAssertNotNil(beautiful?.ipaUS)
        XCTAssertFalse(beautiful?.allAntonyms.isEmpty ?? true)
        XCTAssertFalse(beautiful?.senses.first?.examples.isEmpty ?? true)

        let ephemeral = await db.entry(word: "ephemeral")
        XCTAssertNotNil(ephemeral)
        XCTAssertFalse(ephemeral?.etymologies.isEmpty ?? true)
        XCTAssertFalse(ephemeral?.allSynonyms.isEmpty ?? true)

        let lexicon = await db.entry(word: "lexicon")
        XCTAssertNotNil(lexicon)
        XCTAssertNotNil(lexicon?.ipaUS)
        XCTAssertNotNil(lexicon?.ipaUK)
        XCTAssertTrue(lexicon?.allSynonyms.contains("dictionary") ?? false)
    }

    func testInflectionReverseLookup() async {
        let entry = await db.entry(word: "aardwolves")
        XCTAssertEqual(entry?.word.lowercased(), "aardwolf")
    }

    func testPrefixSubstringAndDefinitionSearch() async {
        let prefix = await db.search(query: "beaut", scope: .all)
        XCTAssertTrue(prefix.results.contains { $0.word == "beautiful" })
        XCTAssertLessThan(prefix.elapsedMilliseconds, 250)

        let contains = await db.search(query: "graph", scope: .contains)
        XCTAssertTrue(contains.results.contains { $0.word.contains("graph") })

        let defSearch = await db.search(query: "unexpected fortune", scope: .definitions)
        XCTAssertTrue(defSearch.results.contains { $0.word == "serendipity" })
    }

    func testTypoTolerantSuggestions() async {
        let cases: [(query: String, expected: String)] = [
            ("Beautifull", "beautiful"),
            ("definately", "definitely"),
            ("recieve", "receive"),
            ("seperate", "separate")
        ]
        for item in cases {
            let response = await db.search(query: item.query, scope: .all)
            let suggestionWords = response.suggestions.map { $0.word.lowercased() }
            XCTAssertTrue(
                suggestionWords.contains(item.expected),
                "Expected '\(item.expected)' in suggestions for '\(item.query)', got \(suggestionWords)"
            )
        }
    }

    func testWordOfTheDayIsDeterministic() async {
        let cal = Calendar(identifier: .gregorian)
        let d1 = cal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 8))!
        let d2 = cal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 22))!
        let d3 = cal.date(from: DateComponents(year: 2026, month: 6, day: 16, hour: 8))!

        let w1 = await db.wordOfTheDay(date: d1, calendar: cal)
        let w2 = await db.wordOfTheDay(date: d2, calendar: cal)
        let w3 = await db.wordOfTheDay(date: d3, calendar: cal)

        XCTAssertNotNil(w1)
        XCTAssertEqual(w1?.id, w2?.id, "WOTD must stay identical throughout the day")
        XCTAssertNotEqual(w1?.id, w3?.id, "WOTD should rotate on the next day")
    }

    @MainActor
    func testVocabularyPersistenceAcrossRestarts() async throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("lexicon-test-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        guard let entry = await db.entry(word: "serendipity") else {
            return XCTFail("Missing serendipity")
        }

        // Session 1: write data
        do {
            let store = try UserVocabularyStore(databaseURL: tempURL)
            store.saveWord(entry.summary, note: "Discovered in a great book.")
            let collection = store.createCollection(name: "Favorites", symbolName: "star")
            XCTAssertNotNil(collection)
            if let col = collection {
                store.setMembership(word: entry.summary, in: col.id, isMember: true)
            }
            store.recordSearch(query: "serendipity")
            store.recordView(entry)
            store.recordReview(wordID: entry.id, rating: .good)
        }

        // Session 2: reopen database from disk to verify persistence
        let reloaded = try UserVocabularyStore(databaseURL: tempURL)
        XCTAssertTrue(reloaded.isSaved(wordID: entry.id))
        XCTAssertEqual(reloaded.savedWord(id: entry.id)?.note, "Discovered in a great book.")
        XCTAssertEqual(reloaded.collections.first?.name, "Favorites")
        XCTAssertEqual(reloaded.collections.first?.wordCount, 1)
        XCTAssertEqual(reloaded.searchHistory.first?.query, "serendipity")
        XCTAssertEqual(reloaded.viewedHistory.first?.wordID, entry.id)
        XCTAssertEqual(reloaded.progressByWordID[entry.id]?.repetitions, 1)

        // Verify export formats
        let csv = reloaded.exportVocabulary(format: .csv)
        XCTAssertTrue(csv.contains("serendipity"))
        XCTAssertTrue(csv.contains("Discovered in a great book."))

        let json = reloaded.exportVocabulary(format: .json)
        let decoded = try JSONDecoder.iso8601Test.decode([VocabularyExportRecord].self, from: Data(json.utf8))
        XCTAssertEqual(decoded.first?.word, "serendipity")
        XCTAssertEqual(decoded.first?.collections, ["Favorites"])

        let text = reloaded.exportVocabulary(format: .text)
        XCTAssertTrue(text.contains("serendipity"))
    }

    func testSM2SpacedRepetitionProgression() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var progress = FlashcardProgress.initial(wordID: 1, now: now)

        progress = LearningEngine.applyReview(.good, to: progress, now: now)
        XCTAssertEqual(progress.repetitions, 1)
        XCTAssertEqual(progress.intervalDays, 1)

        progress = LearningEngine.applyReview(.good, to: progress, now: now)
        XCTAssertEqual(progress.repetitions, 2)
        XCTAssertEqual(progress.intervalDays, 6)

        progress = LearningEngine.applyReview(.again, to: progress, now: now)
        XCTAssertEqual(progress.repetitions, 0)
        XCTAssertEqual(progress.intervalDays, 0)
    }

    func testOfflineQuizBuilder() async {
        let words = await db.exploreWords(limit: 4)
        XCTAssertEqual(words.count, 4)

        for quizMode in [StudyMode.wordToMeaning, .meaningToWord] {
            let quiz = await LearningEngine.buildQuiz(targets: words, mode: quizMode, database: db)
            XCTAssertEqual(quiz.count, 4)
            for q in quiz {
                XCTAssertEqual(q.options.count, 4)
                XCTAssertEqual(q.options.filter(\.isCorrect).count, 1)
            }
        }
    }

    func testAllExploreTopicsReturnWords() async {
        for topic in ExploreTopic.curated {
            let words = await db.exploreWords(topic: topic, limit: 15)
            XCTAssertFalse(words.isEmpty, "Topic '\(topic.title)' returned no words")
        }
    }

    @MainActor
    func testSpeechServiceExcludesNoveltyAndRoboticVoices() {
        let speech = SpeechService()
        for accent in PronunciationAccent.allCases {
            let voices = speech.availableVoices(for: accent)
            for v in voices {
                XCTAssertFalse(v.id.lowercased().contains("eloquence"), "Eloquence voice leaked: \(v.id)")
                XCTAssertFalse(v.id.lowercased().contains("com.apple.speech.synthesis.voice."), "Legacy novelty voice leaked: \(v.id)")
            }
        }
    }
}

private extension JSONDecoder {
    static var iso8601Test: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

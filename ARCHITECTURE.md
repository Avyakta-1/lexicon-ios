# Lexicon — Architecture Documentation

## Overview
Lexicon is a 100% native, offline-first iOS dictionary built with **Swift 6** (`SWIFT_STRICT_CONCURRENCY = complete`), **SwiftUI**, and Apple system frameworks only (`SQLite3`, `AVFoundation`, `UIKit` for `UITextChecker` and haptics). There are **zero third-party Swift dependencies** and **zero network requests**.

## Module Separation

```text
Lexicon/
├── App/               # Lifecycle entry point & 5-tab RootTabView
├── Models/            # Immutable Sendable domain types (Word, Vocabulary, Learning)
├── Services/          # Actor-isolated SQLite engines, SM-2 scheduler, speech, settings
├── DesignSystem/      # Typography, color palette, haptics, reusable HIG components
├── Features/
│   ├── Home/          # Search trigger, Word of the Day, Continue Learning, Explore
│   ├── Search/        # Instant search, scope picker, typo correction, history
│   ├── Entry/         # Editorial word entry, pronunciation, linked graph, etymology
│   ├── Favourites/    # Saved words, custom collections, notes, history, CSV/JSON/TXT export
│   ├── Learn/         # Dashboard, SM-2 flashcards, definition recall, MCQ quizzes
│   └── Settings/      # Theme, accent, serif toggle, DB stats, privacy, license notices
└── Resources/         # lexicon.sqlite, Assets.xcassets, Licenses/, PrivacyInfo.xcprivacy
```

## Dual-Database Storage Strategy

### 1. Bundled Read-Only Dictionary (`lexicon.sqlite`, ~78.5 MB)
Opened with `SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX` inside the Swift `actor DictionaryDatabase`. Only queried rows are decoded into memory, keeping RAM usage minimal even with **128,063 headwords** and **185,181 senses**.

| Table / Index | Purpose |
| --- | --- |
| `words` | Headword, normalized key, Soundex skeleton, US/UK IPA, forms JSON, etymology JSON, frequency rank, primary POS/def, WOTD flag |
| `senses` | Ordered definitions, examples, synonyms, antonyms, related lexical links, domain topic |
| `word_forms` | Reverse inflection lookup (e.g. `aardwolves` → `aardwolf`) |
| `words_fts` | SQLite FTS5 (`porter unicode61`) for instant multi-word definition search |
| `words_trigram` | SQLite FTS5 (`trigram`) for instant partial-word substring matching |
| `meta` | Schema version, build timestamp, verified record counts, dataset licenses |

### 2. Local Read-Write User Store (`Application Support/Lexicon/user_data.sqlite`)
Managed by `@MainActor @Observable final class UserVocabularyStore` using WAL mode and foreign keys:
- `saved_words` — favourites, cached display metadata, personal notes, timestamps
- `collections` & `collection_words` — custom user collections with SF Symbol icons
- `search_history` & `viewed_history` — bounded recent searches (50) and viewed words (100)
- `learning_progress` — SM-2 spaced repetition state (`repetitions`, `interval_days`, `ease_factor`, `next_review_at`)
- `review_days` — daily review counters driving daily goals and streaks

## Search Pipeline
Every keystroke triggers a 45 ms debounced `Task` hitting `DictionaryDatabase.search(query:scope:limit:)`:
1. **Exact Match** (`normalized = ?`, B-tree index)
2. **Inflection Match** (`word_forms.form_normalized = ?`)
3. **Prefix Match** (strict range scan `normalized >= q AND normalized < q_next`, frequency-ranked)
4. **Substring Match** (`words_trigram MATCH '"q"'`, enabled for queries ≥ 3 chars)
5. **Definition Search** (`words_fts MATCH 'definitions: "tok1"* AND "tok2"*'`)
6. **Typo Tolerance** (triggered when no exact match exists): gathers candidates from the **Soundex skeleton bucket**, **prefix-2 length bucket**, and Apple's offline on-device **`UITextChecker`**, then scores them with **Damerau-Levenshtein** (adjacent transpositions cost 1) and frequency ranking.

Benchmarks measured on Mac Apple Silicon during ETL:
- Prefix (`beaut`): `0.04 ms`
- Inflection (`aardwolves`): `0.02 ms`
- Definition FTS (`unexpected fortune`): `0.12 ms`
- Trigram substring (`graph`): `0.77 ms`

## Privacy by Architecture
- `PrivacyInfo.xcprivacy` declares `NSPrivacyTracking = false`, empty collected data types, and only `NSPrivacyAccessedAPICategoryUserDefaults` (`CA92.1`).
- No `URLSession`, third-party analytics, ads, or accounts exist anywhere in the codebase.

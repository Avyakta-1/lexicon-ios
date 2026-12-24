# Changelog

All notable changes to **Lexicon** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] — 2026-12-24

### Added
- Native **Swift 6 / SwiftUI** iOS application (iOS 18.0+) with zero third-party Swift dependencies.
- Bundled offline SQLite + FTS5 dictionary database (`lexicon.sqlite`) containing:
  - **128,063** English headwords and **185,181** senses (Open English WordNet 2026, CC BY 4.0)
  - **40,077** US IPA and **11,752** UK IPA transcriptions (MIT `cmudict-ipa` + OEWN 2026; GPL data excluded)
  - **24,776** multi-hop etymology lineages (Etymological WordNet 2013-02-08, CC BY-SA 3.0)
  - **36,528** words with contextual example sentences
  - **7,550** curated Word of the Day candidates (ranked via FrequencyWords, CC BY-SA 4.0)
- Sub-millisecond local search: exact lookup, inflection reverse lookup, B-tree prefix autocomplete, FTS5 trigram substring matching, FTS5 definition search, and Damerau-Levenshtein + offline `UITextChecker` typo correction.
- Personal vocabulary persistence (`user_data.sqlite`): favourites, custom collections, personal notes, search/viewed history, and CSV/JSON/Plain Text export.
- 4 distinct offline learning modes: **Flashcards** (SM-2), **Active Recall** (typed input with masked examples and progressive hints), **Word → Meaning**, and **Meaning → Word**.
- On-device pronunciation via `AVSpeechSynthesizer` with automatic **Neural → Enhanced → Compact** voice ranking (novelty and robotic legacy Eloquence voices filtered out), voice picker, speaking speed presets, and preview control.
- Light/Dark Mode, toggleable New York serif headwords, Dynamic Type, VoiceOver accessibility, haptics, bespoke app icon, and `PrivacyInfo.xcprivacy`.
- Reproducible ETL pipeline (`DataPipeline/download_sources.sh`, `DataPipeline/build_lexicon_db.py`) and 11 XCTest unit tests.

### Fixed
- Fixed `HomeView` Explore Vocabulary topic card navigation by migrating `NavigationStack` path from `[Int]` to `NavigationPath`, and corrected OEWN topic names (`object`, `emotion`, `perception`, `creation`, `temporal`).
- Removed duplicate/overlapping Practice Modes by replacing the shared flip-card/quiz modes with a dedicated `ActiveRecallSessionView` and removing redundant `mixedQuiz`.
- Removed double-pill styling on the iOS toolbar `Offline` badge and prevented truncation on Explore topic cards on compact iPhones.
- Fixed robotic pronunciation caused by selecting the first alphabetical `AVSpeechSynthesisVoice`.

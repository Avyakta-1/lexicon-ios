# Contributing to Lexicon

Thank you for your interest in improving **Lexicon**! Contributions — bug fixes, linguistic data improvements, accessibility enhancements, and documentation — are welcome.

## Development Setup

1. Fork and clone the repository:
   ```bash
   git clone https://github.com/<your-username>/lexicon-ios.git
   cd lexicon-ios
   ```
2. Download the offline dictionary database from the latest release (or rebuild it via `DataPipeline/`):
   ```bash
   curl -fsSL https://github.com/Kumar-Gaurav-1/lexicon-ios/releases/download/v1.0.0/lexicon.sqlite.gz \
     | gunzip > Lexicon/Resources/lexicon.sqlite
   ```
3. Open `Lexicon.xcodeproj` in Xcode 16+ (or run `xcodegen generate` after adding/moving files).
4. Run the test suite before submitting a PR:
   ```bash
   xcodebuild -project Lexicon.xcodeproj -scheme Lexicon \
     -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
   ```

## Engineering Principles

Please keep all pull requests aligned with Lexicon's core principles:

- **100% Offline-First:** Do not introduce `URLSession`, streaming audio, remote APIs, or network dependencies for core dictionary functionality.
- **Privacy by Default:** Do not add analytics, ads, tracking SDKs, or mandatory sign-in flows.
- **Zero Unnecessary Dependencies:** Prefer Apple system frameworks (`SwiftUI`, `AVFoundation`, `SQLite3`, `UIKit`) over third-party packages.
- **Strict Concurrency:** The project builds with `SWIFT_VERSION = 6.0` and `SWIFT_STRICT_CONCURRENCY = complete`. Keep actors and `Sendable` types clean.
- **License Hygiene:** Never commit GPL-licensed or unverified dictionary datasets. Every bundled dataset must be redistributable, documented in `ATTRIBUTIONS.md`, and include its license notice in `Lexicon/Resources/Licenses/`.
- **No Fabricated Data:** Never invent missing definitions, IPA transcriptions, or etymologies — omit unavailable fields gracefully.

## Pull Request Checklist

- [ ] Code compiles cleanly in Xcode with zero new warnings under Swift 6 strict concurrency.
- [ ] All unit tests in `LexiconTests` pass.
- [ ] UI changes verified in both Light Mode and Dark Mode (plus Dynamic Type where relevant).
- [ ] No personal signing teams, secrets, or large binary files (`*.sqlite`, `*.zip`) committed to git.
- [ ] `README.md` / `ARCHITECTURE.md` / `ATTRIBUTIONS.md` updated if applicable.

## Reporting Bugs & Requesting Features

Please use the [GitHub Issue Templates](https://github.com/Kumar-Gaurav-1/lexicon-ios/issues/new/choose) and include your iOS version, Xcode version, and steps to reproduce.

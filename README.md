<div align="center">

<img src="docs/assets/icon.png" width="112" height="112" alt="Lexicon App Icon" />

# Lexicon

**A 100% offline, native English dictionary for iPhone.**

Built with Swift 6, SwiftUI, and SQLite/FTS5 — zero ads, zero tracking, zero accounts, zero network dependencies.

[![iOS 18.0+](https://img.shields.io/badge/iOS-18.0%2B-111827?style=flat-square&logo=apple&logoColor=white)](https://developer.apple.com/ios/)
[![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-2C4A6E?style=flat-square)](LICENSE)
[![Release](https://img.shields.io/github/v/release/Kumar-Gaurav-1/lexicon-ios?style=flat-square&color=2C4A6E)](https://github.com/Kumar-Gaurav-1/lexicon-ios/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/Kumar-Gaurav-1/lexicon-ios/ci.yml?branch=main&style=flat-square&label=CI)](https://github.com/Kumar-Gaurav-1/lexicon-ios/actions)

[Download Database](https://github.com/Kumar-Gaurav-1/lexicon-ios/releases/latest) · [Architecture](ARCHITECTURE.md) · [Attributions](ATTRIBUTIONS.md) · [Contributing](CONTRIBUTING.md) · [Report a Bug](https://github.com/Kumar-Gaurav-1/lexicon-ios/issues/new?template=bug_report.yml)

</div>

---

## Screenshots

| Light Mode | Dark Mode |
| :---: | :---: |
| <img src="docs/assets/home-light.png" width="280" alt="Lexicon Home Screen in Light Mode" /> | <img src="docs/assets/home-dark.png" width="280" alt="Lexicon Home Screen in Dark Mode" /> |

---

## Why Lexicon?

Most dictionary apps wrap web views, track every search, or lock core features behind subscriptions. **Lexicon** ships the entire indexed dictionary directly inside the app bundle so it opens instantaneously — even in Airplane Mode.

| Dataset Metric | Count | Verified Source |
| --- | ---: | --- |
| Headwords | `128,063` | Open English WordNet 2026 (`CC BY 4.0`) |
| Definitions / Senses | `185,181` | Open English WordNet 2026 (`CC BY 4.0`) |
| Words with Examples | `36,528` | Open English WordNet 2026 (`CC BY 4.0`) |
| US IPA Transcriptions | `40,077` | `ipa-dict` / `cmudict-ipa` (`MIT`) & OEWN 2026 |
| UK IPA Transcriptions | `11,752` | Open English WordNet 2026 (`CC BY 4.0`) |
| Etymology Lineages | `24,776` | Etymological WordNet (`CC BY-SA 3.0`) |
| Word of the Day Pool | `7,550` | Ranked with `FrequencyWords` (`CC BY-SA 4.0`) |

> **Zero GPL data.** British English `en_UK.txt` from `ipa-dict` (GPL 3.0-derived) is intentionally excluded. Full licensing terms live in [ATTRIBUTIONS.md](ATTRIBUTIONS.md) and inside the app under **Settings → Data Sources & Licenses**.

---

## Features

- **Instant Local Search** — Exact lookup, inflection resolution (`aardwolves` → `aardwolf`), B-tree prefix autocomplete, FTS5 trigram substring matching, FTS5 definition search, and typo correction (Soundex + prefix bucket + offline `UITextChecker` + Damerau-Levenshtein).
- **Rich Editorial Entries** — New York serif headwords (toggleable), US/UK IPA, parts of speech, numbered definitions, contextual examples, tappable synonyms/antonyms/related words, inflected forms, and multi-hop etymology lineages.
- **Personal Vocabulary** — Favourites, custom collections with SF Symbol icons, personal notes, search & view history, and **CSV / JSON / Plain Text** export — persisted atomically on-device in SQLite.
- **4 Distinct Offline Learning Modes**
  - **Flashcards** — Spaced repetition (SM-2) flip cards with `Again / Hard / Good / Easy` intervals
  - **Active Recall** — Type the word from its definition with masked example sentences and progressive hints
  - **Word → Meaning** — 4-option multiple-choice definition quiz
  - **Meaning → Word** — 4-option multiple-choice word quiz
- **Offline Pronunciation** — Uses Apple's on-device `AVSpeechSynthesizer` with automatic **Neural → Enhanced → Compact** voice ranking (novelty and legacy robotic Eloquence voices are excluded), plus voice selection, speed control, and preview in Settings.
- **Word Discovery** — Deterministic offline **Word of the Day**, **Random Word**, and 6 curated **Explore Vocabulary** categories.
- **Accessibility & Design** — Light/Dark Mode, Dynamic Type, VoiceOver labels, haptic feedback, and a clean 5-tab native layout (`Home`, `Search`, `Favourites`, `Learn`, `Settings`).

---

## Supported iPhone Models

Lexicon targets **iOS 18.0+** (iPhone only) and works on every iPhone that supports iOS 18 or later:

- **iPhone 17 series:** iPhone 17, iPhone Air, iPhone 17 Pro, iPhone 17 Pro Max
- **iPhone 16 series:** iPhone 16e, iPhone 16, iPhone 16 Plus, iPhone 16 Pro, iPhone 16 Pro Max
- **iPhone 15 series:** iPhone 15, iPhone 15 Plus, iPhone 15 Pro, iPhone 15 Pro Max
- **iPhone 14 series:** iPhone 14, iPhone 14 Plus, iPhone 14 Pro, iPhone 14 Pro Max
- **iPhone 13 series:** iPhone 13 mini, iPhone 13, iPhone 13 Pro, iPhone 13 Pro Max
- **iPhone 12 series:** iPhone 12 mini, iPhone 12, iPhone 12 Pro, iPhone 12 Pro Max
- **iPhone 11 series:** iPhone 11, iPhone 11 Pro, iPhone 11 Pro Max
- **iPhone X series:** iPhone XR, iPhone XS, iPhone XS Max
- **iPhone SE:** 2nd generation (2020), 3rd generation (2022)

> **Storage:** ~85 MB app size (`~79 MB` offline dictionary database). No Apple Intelligence or specific chip required.

---

## Quick Start

### Prerequisites
- macOS with **Xcode 16+** (verified on Xcode 27.0 / Swift 6.4)
- **iOS 18.0+** deployment target
- Optional: [`xcodegen`](https://github.com/yonaskolb/XcodeGen) if adding or moving Swift source files

### 1. Clone the repository
```bash
git clone https://github.com/Kumar-Gaurav-1/lexicon-ios.git
cd lexicon-ios
```

### 2. Add the offline dictionary database
Because `lexicon.sqlite` is ~79 MB uncompressed, it is distributed via GitHub Releases to keep git clones fast:

**Option A — Download prebuilt database (recommended, ~29 MB)**
```bash
curl -fsSL https://github.com/Kumar-Gaurav-1/lexicon-ios/releases/download/v1.0.0/lexicon.sqlite.gz \
  | gunzip > Lexicon/Resources/lexicon.sqlite
```

**Option B — Rebuild reproducibly from open sources**
```bash
bash DataPipeline/download_sources.sh
python3 DataPipeline/build_lexicon_db.py
cp DataPipeline/lexicon.sqlite Lexicon/Resources/lexicon.sqlite
```

### 3. Open & run in Xcode
```bash
open Lexicon.xcodeproj
```

- **iOS Simulator:** Pick any iPhone simulator (iOS 18.0+) and press **⌘R**.
- **Physical iPhone:**
  1. Select the **Lexicon** target → **Signing & Capabilities**.
  2. Enable **Automatically manage signing**, choose your **Team**, and set a unique **Bundle Identifier** (e.g. `com.<yourname>.lexicon`).
  3. Set **Build Settings → Code Signing Allowed** to **Yes**.
  4. Enable **Developer Mode** on your iPhone (**Settings → Privacy & Security → Developer Mode**), connect via USB, and press **⌘R**.
  5. Trust your certificate once under **Settings → General → VPN & Device Management**.

> **Better offline voice tip:** On your iPhone, download Apple's **Enhanced** or **Premium** voices in **Settings → Accessibility → Read & Speak → Voices** — Lexicon automatically uses them.

### 4. Run unit tests
```bash
xcodebuild -project Lexicon.xcodeproj -scheme Lexicon \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

---

## Project Structure

```text
lexicon-ios/
├── Lexicon/
│   ├── App/              # @main entry point & 5-tab RootTabView
│   ├── Models/           # Sendable domain models (Word, Vocabulary, Learning)
│   ├── Services/         # SQLite engines, SM-2 scheduler, SpeechService, AppSettings
│   ├── DesignSystem/     # Theme, typography, haptics, reusable HIG components
│   ├── Features/         # Home, Search, Entry, Favourites, Learn, Settings
│   └── Resources/        # Assets.xcassets, Info.plist, PrivacyInfo.xcprivacy, Licenses/
├── LexiconTests/         # XCTest suite (DB integrity, search, typos, persistence, SM-2, speech)
├── DataPipeline/         # download_sources.sh & build_lexicon_db.py (reproducible ETL)
├── docs/assets/          # README screenshots & icon
├── project.yml           # XcodeGen project specification
├── ARCHITECTURE.md       # System design & SQLite schema
├── ATTRIBUTIONS.md       # Full linguistic dataset credits & licenses
├── CHANGELOG.md          # Release history
├── CONTRIBUTING.md       # Contribution guidelines
└── SECURITY.md           # Privacy guarantees & vulnerability reporting
```

---

## Known Limitations
- **Closed-class words & proper nouns:** Built on Open English WordNet 2026 (`n`, `v`, `a`, `r`). Grammar function words (e.g. `the`, `and`, `because`, `with`, `she`, `they`) and proper names are not yet included.
- **Audio recordings:** Spoken pronunciation uses on-device `AVSpeechSynthesizer` rather than bundled studio recordings (128k MP3 recordings would add ~1.2–2.5 GB).
- **UK IPA & Etymology coverage:** UK IPA (`11,752` words) comes solely from OEWN 2026; etymology (`24,776` headwords) is shown wherever Etymological WordNet provides verified lineages and omitted elsewhere.

---

## Privacy & License
- **Privacy:** No `URLSession`, no `WKWebView`, no ads, no analytics, no accounts. See [PrivacyInfo.xcprivacy](Lexicon/Resources/PrivacyInfo.xcprivacy) and [SECURITY.md](SECURITY.md).
- **Source Code:** [MIT License](LICENSE).
- **Dictionary Data:** Retains original open licenses (`CC BY 4.0`, Princeton WordNet License, `MIT`, `CC BY-SA 4.0`, `CC BY-SA 3.0`) — see [ATTRIBUTIONS.md](ATTRIBUTIONS.md).

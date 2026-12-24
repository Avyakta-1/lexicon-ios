# Lexicon — Offline English Dictionary for iOS

Lexicon is a native Swift/SwiftUI English dictionary for iPhone built to work **100% offline** (including in Airplane Mode), with zero ads, zero tracking, zero accounts, and zero third-party Swift dependencies.

## Features
- **128,063 real English headwords & 185,181 senses** from Open English WordNet 2026 (`CC BY 4.0`)
- **40,077 US IPA & 11,752 UK IPA transcriptions** (`MIT` `cmudict-ipa` + OEWN 2026; GPL data excluded)
- **24,776 etymology lineages** with multi-hop word origins (Etymological WordNet `CC BY-SA 3.0`)
- **36,528 words with contextual example sentences**
- **Sub-millisecond local search:** exact lookup, inflection resolution (`aardwolves` → `aardwolf`), B-tree prefix autocomplete, FTS5 trigram substring search, FTS5 definition search, and Damerau-Levenshtein + offline `UITextChecker` typo correction
- **Personal vocabulary:** favourites, custom collections, personal notes, search & view history, and CSV / JSON / Plain Text export — persisted locally in SQLite
- **4 distinct offline Learning Modes:**
  - **Flashcards** — spaced repetition (SM-2) flip cards
  - **Active Recall** — type the word from its definition with masked examples and progressive hints
  - **Word → Meaning** — 4-option definition quiz
  - **Meaning → Word** — 4-option word quiz
- **Offline pronunciation:** Apple's on-device `AVSpeechSynthesizer` (filters out legacy robotic/novelty voices and prioritizes Neural / Enhanced / Compact voices), with voice picker, speed control (`Slow` / `Clear` / `Natural`), and preview button in Settings
- **Word Discovery:** deterministic offline **Word of the Day** (7,550 curated words), **Random Word**, and 6 **Explore Vocabulary** topic collections
- **Apple-native design:** Light & Dark Mode, toggleable New York serif headwords, Dynamic Type, VoiceOver accessibility, and haptic feedback

## Quick Start

### 1. Clone the repository
```bash
git clone https://github.com/Kumar-Gaurav-1/lexicon-ios.git
cd lexicon-ios
```

### 2. Get the offline dictionary database (`lexicon.sqlite`)
Because `lexicon.sqlite` is ~79 MB uncompressed, it is distributed via **GitHub Releases** rather than git history:

- **Fastest (recommended):** Download `lexicon.sqlite.gz` from the [Latest Release](https://github.com/Kumar-Gaurav-1/lexicon-ios/releases/latest), decompress it, and place it at `Lexicon/Resources/lexicon.sqlite`:
  ```bash
  gunzip -c lexicon.sqlite.gz > Lexicon/Resources/lexicon.sqlite
  ```
- **Or rebuild it from scratch** from the official open datasets:
  ```bash
  bash DataPipeline/download_sources.sh
  python3 DataPipeline/build_lexicon_db.py
  cp DataPipeline/lexicon.sqlite Lexicon/Resources/lexicon.sqlite
  ```

### 3. Open & run in Xcode
```bash
open Lexicon.xcodeproj
```
- **Simulator:** Select an iPhone simulator (iOS 18.0+) and press **⌘R**.
- **Physical iPhone:**
  1. In **Lexicon target → Signing & Capabilities**, enable **Automatically manage signing**, choose your **Team**, and set a unique **Bundle Identifier** (e.g. `com.<yourname>.lexicon`).
  2. In **Build Settings**, set **Code Signing Allowed** to **Yes**.
  3. Enable **Developer Mode** on your iPhone (**Settings → Privacy & Security → Developer Mode**), connect via USB, and press **⌘R**.
  4. On first launch, trust your certificate in **Settings → General → VPN & Device Management**.

> **Tip:** For the most natural offline pronunciation on a real iPhone, download Apple's **Enhanced** or **Premium** voices in **Settings → Accessibility → Read & Speak → Voices** — Lexicon automatically selects them.

### 4. Run tests
```bash
xcodebuild -project Lexicon.xcodeproj -scheme Lexicon -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

If you add or move Swift files, regenerate `Lexicon.xcodeproj` using [XcodeGen](https://github.com/yonaskolb/XcodeGen):
```bash
xcodegen generate
```

## Documentation
- [ARCHITECTURE.md](ARCHITECTURE.md) — system architecture, SQLite schema, search pipeline, privacy design
- [ATTRIBUTIONS.md](ATTRIBUTIONS.md) — dataset licenses, credits, and share-alike notice

## Known Limitations
- **Dictionary scope:** Based on Open English WordNet 2026 (`n`, `v`, `a`, `r`). Closed-class grammar words (e.g. `the`, `and`, `because`, `with`, `she`, `they`) and proper nouns are not included in the current dataset.
- **Audio pronunciation:** Uses on-device `AVSpeechSynthesizer` rather than studio-recorded audio files.
- **UK IPA & Etymology coverage:** UK IPA (`11,752` words) comes solely from OEWN 2026 because `ipa-dict`'s `en_UK.txt` is GPL 3.0-derived. Etymology lineages (`24,776` headwords) are included where Etymological WordNet provides them and omitted elsewhere.

## License
- **Source code:** [MIT License](LICENSE)
- **Linguistic data:** See [ATTRIBUTIONS.md](ATTRIBUTIONS.md) for the CC BY 4.0, Princeton WordNet, MIT, CC BY-SA 4.0, and CC BY-SA 3.0 terms covering the dictionary datasets.

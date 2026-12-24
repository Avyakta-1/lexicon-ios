# Data Sources & Attributions

Lexicon bundles legitimate, redistributable open linguistic datasets inside the application so every feature works completely offline with zero external API dependencies.

## 1. Open English WordNet 2026
- **Source:** https://en-word.net/ / https://github.com/globalwordnet/english-wordnet
- **License:** Creative Commons Attribution 4.0 International (CC BY 4.0) + Princeton University WordNet License
- **Used for:** 128,063 English headwords, 185,181 senses, parts of speech, definitions, 36,528 words with contextual example sentences, synonyms, antonyms, inflected forms, related lexical concepts, and US/GB IPA pronunciations where supplied by OEWN.
- **Full notice:** `Lexicon/Resources/Licenses/oewn-LICENSE.txt`

## 2. US English IPA (`open-dict-data/ipa-dict`)
- **Source:** https://github.com/open-dict-data/ipa-dict (`data/en_US.txt`, derived from `cmudict-ipa` by @lingz with stress markers via `syllabify`)
- **License:** MIT License
- **Used for:** General American IPA phonemic transcriptions where OEWN does not specify one.
- **Note on License Hygiene:** The UK English file in `ipa-dict` (`en_UK.txt`) is derived from `ipacards` (GPL 3.0) and was **intentionally excluded**. British English IPA entries shown in Lexicon come strictly from Open English WordNet 2026 (CC BY 4.0).
- **Full notice:** `Lexicon/Resources/Licenses/ipa-dict-LICENSE.txt`

## 3. FrequencyWords (`en_50k.txt`)
- **Source:** https://github.com/hermitdave/FrequencyWords
- **License:** Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0) for frequency list content; MIT License for generation scripts.
- **Used for:** Word frequency ranks powering relevance-ordered prefix/substring/definition search and Word of the Day curation.
- **Full notice:** `Lexicon/Resources/Licenses/frequency-words-LICENSE.txt`

## 4. Etymological WordNet (2013-02-08)
- **Source:** Gerard de Melo — https://archive.org/download/etymwn-20130208/etymwn-20130208.zip (mined from English Wiktionary)
- **License:** Creative Commons Attribution-ShareAlike 3.0 Unported (CC BY-SA 3.0)
- **Used for:** Authentic etymology lineages attached to 24,499 English headwords (24,776 normalized entries).
- **Citation:** Gerard de Melo & Gerhard Weikum, *"Towards Universal Multilingual Knowledge Bases"*, GWC 2010.
- **Full notice:** `Lexicon/Resources/Licenses/etymwn-LICENSE.txt`

## Share-Alike Notice
The derived data tables in `DataPipeline/lexicon.sqlite` incorporating FrequencyWords (`freq_rank`) and Etymological WordNet (`etymology_json`) are made available under the same CC BY-SA 4.0 / CC BY-SA 3.0 terms alongside the reproducible ETL script in `DataPipeline/build_lexicon_db.py`.

## Audio Pronunciation
Offline spoken pronunciation uses Apple's native on-device `AVSpeechSynthesizer` framework. No audio is downloaded or streamed, and no bundled third-party audio recordings are required.

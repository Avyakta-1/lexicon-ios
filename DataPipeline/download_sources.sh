#!/usr/bin/env bash
set -euo pipefail

# Downloads the verified, App Store-compatible open linguistic datasets
# required to build Lexicon's offline SQLite dictionary database.
# GPL-derived en_UK.txt from ipa-dict is intentionally excluded.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCES_DIR="$SCRIPT_DIR/sources"
mkdir -p "$SOURCES_DIR"

echo "1/5 Downloading Open English WordNet 2026 (CC BY 4.0)..."
curl -fsSL "https://en-word.net/downloads/english-wordnet-2026-json.zip" -o "$SOURCES_DIR/oewn-2026-json.zip"
rm -rf "$SOURCES_DIR/oewn"
unzip -q -o "$SOURCES_DIR/oewn-2026-json.zip" -d "$SOURCES_DIR/oewn"

echo "2/5 Downloading US English IPA from open-dict-data/ipa-dict (MIT)..."
curl -fsSL "https://raw.githubusercontent.com/open-dict-data/ipa-dict/master/data/en_US.txt" -o "$SOURCES_DIR/en_US_ipa.txt"
curl -fsSL "https://raw.githubusercontent.com/open-dict-data/ipa-dict/master/LICENSE" -o "$SOURCES_DIR/ipa-dict-LICENSE"

echo "3/5 Downloading FrequencyWords en_50k (CC BY-SA 4.0 content / MIT code)..."
curl -fsSL "https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/en/en_50k.txt" -o "$SOURCES_DIR/en_50k_freq.txt"
curl -fsSL "https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/LICENSE" -o "$SOURCES_DIR/freq-LICENSE"

echo "4/5 Downloading Etymological WordNet 2013-02-08 (CC BY-SA 3.0)..."
curl -fsSL "https://archive.org/download/etymwn-20130208/etymwn-20130208.zip" -o "$SOURCES_DIR/etymwn-20130208.zip"

echo "5/5 Syncing license notices into Lexicon/Resources/Licenses/..."
LIC_DIR="$SCRIPT_DIR/../Lexicon/Resources/Licenses"
mkdir -p "$LIC_DIR"
curl -fsSL "https://raw.githubusercontent.com/globalwordnet/english-wordnet/main/LICENSE.md" -o "$LIC_DIR/oewn-LICENSE.txt"
cp "$SOURCES_DIR/ipa-dict-LICENSE" "$LIC_DIR/ipa-dict-LICENSE.txt"
cp "$SOURCES_DIR/freq-LICENSE" "$LIC_DIR/frequency-words-LICENSE.txt"
unzip -p "$SOURCES_DIR/etymwn-20130208.zip" readme.txt > "$LIC_DIR/etymwn-LICENSE.txt"

echo "Done! Next run:"
echo "  python3 DataPipeline/build_lexicon_db.py"
echo "  cp DataPipeline/lexicon.sqlite Lexicon/Resources/lexicon.sqlite"

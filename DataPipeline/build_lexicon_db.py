#!/usr/bin/env python3
"""Build Lexicon's offline SQLite dictionary database from verified open datasets.

Datasets used (all App Store redistributable with attribution):
  1. Open English WordNet 2026 (CC BY 4.0 + Princeton WordNet License)
  2. US English IPA via open-dict-data/ipa-dict / cmudict-ipa (MIT License)
  3. hermitdave/FrequencyWords en_50k.txt (CC BY-SA 4.0 content / MIT code)
  4. Etymological WordNet 2013-02-08 by Gerard de Melo (CC BY-SA 3.0)

No data is fabricated; missing fields are stored as NULL.
"""

from __future__ import annotations

import glob
import json
import os
import re
import sqlite3
import sys
import time
import zipfile
from collections import defaultdict
from datetime import datetime, timezone

ROOT = os.path.dirname(os.path.abspath(__file__))
SOURCES = os.path.join(ROOT, "sources")
OEWN_DIR = os.path.join(SOURCES, "oewn", "src", "yaml")
US_IPA_PATH = os.path.join(SOURCES, "en_US_ipa.txt")
FREQ_PATH = os.path.join(SOURCES, "en_50k_freq.txt")
ETYMWN_ZIP = os.path.join(SOURCES, "etymwn-20130208.zip")
OUTPUT_DB = os.path.join(ROOT, "lexicon.sqlite")

# Human-readable language names for common ISO 639-3 / proto codes in EtymWN
LANG_NAMES: dict[str, str] = {
    "eng": "English",
    "ang": "Old English",
    "enm": "Middle English",
    "lat": "Latin",
    "grc": "Ancient Greek",
    "ell": "Greek",
    "fra": "French",
    "fro": "Old French",
    "frm": "Middle French",
    "xno": "Anglo-Norman",
    "deu": "German",
    "gmh": "Middle High German",
    "goh": "Old High German",
    "nld": "Dutch",
    "dum": "Middle Dutch",
    "odt": "Old Dutch",
    "non": "Old Norse",
    "dan": "Danish",
    "swe": "Swedish",
    "nor": "Norwegian",
    "isl": "Icelandic",
    "ita": "Italian",
    "spa": "Spanish",
    "por": "Portuguese",
    "cat": "Catalan",
    "oci": "Occitan",
    "pro": "Old Occitan",
    "ron": "Romanian",
    "ara": "Arabic",
    "heb": "Hebrew",
    "fas": "Persian",
    "san": "Sanskrit",
    "hin": "Hindi",
    "urd": "Urdu",
    "zho": "Chinese",
    "jpn": "Japanese",
    "kor": "Korean",
    "rus": "Russian",
    "pol": "Polish",
    "ces": "Czech",
    "tur": "Turkish",
    "gle": "Irish",
    "sga": "Old Irish",
    "gla": "Scottish Gaelic",
    "cym": "Welsh",
    "bre": "Breton",
    "got": "Gothic",
    "fry": "West Frisian",
    "ofs": "Old Frisian",
    "osx": "Old Saxon",
    "nds": "Low German",
    "gml": "Middle Low German",
    "p_gem": "Proto-Germanic",
    "p_ine": "Proto-Indo-European",
    "p_itc": "Proto-Italic",
    "p_cel": "Proto-Celtic",
    "p_sla": "Proto-Slavic",
    "p_sem": "Proto-Semitic",
    "p_gmq": "Proto-Norse",
    "p_wgmc": "Proto-West Germanic",
    "mul": "Translingual",
    "und": "Unknown",
    "nah": "Nahuatl",
    "tam": "Tamil",
    "mal": "Malayalam",
    "msa": "Malay",
    "ind": "Indonesian",
    "tgl": "Tagalog",
    "haw": "Hawaiian",
    "mao": "Māori",
    "fin": "Finnish",
    "hun": "Hungarian",
    "eus": "Basque",
    "yid": "Yiddish",
    "afr": "Afrikaans",
    "swa": "Swahili",
    "zul": "Zulu",
    "xho": "Xhosa",
    "sqi": "Albanian",
    "hye": "Armenian",
    "kat": "Georgian",
    "tha": "Thai",
    "vie": "Vietnamese",
    "mya": "Burmese",
    "bod": "Tibetan",
    "mon": "Mongolian",
    "egy": "Egyptian",
    "cop": "Coptic",
    "akk": "Akkadian",
    "arc": "Aramaic",
    "syc": "Syriac",
    "phn": "Phoenician",
    "ave": "Avestan",
    "pal": "Middle Persian",
    "peo": "Old Persian",
    "hit": "Hittite",
    "prg": "Old Prussian",
    "lit": "Lithuanian",
    "lav": "Latvian",
    "chu": "Old Church Slavonic",
    "ukr": "Ukrainian",
    "bel": "Belarusian",
    "bul": "Bulgarian",
    "hrv": "Croatian",
    "srp": "Serbian",
    "slv": "Slovenian",
    "slk": "Slovak",
    "glg": "Galician",
    "cos": "Corsican",
    "srd": "Sardinian",
    "nap": "Neapolitan",
    "vec": "Venetian",
    "scn": "Sicilian",
    "lmo": "Lombard",
    "roh": "Romansh",
    "mlt": "Maltese",
    "est": "Estonian",
    "sme": "Northern Sami",
    "kal": "Greenlandic",
    "chr": "Cherokee",
    "ojb": "Ojibwe",
    "cre": "Cree",
    "que": "Quechua",
    "grn": "Guarani",
    "car": "Carib",
    "ben": "Bengali",
    "guj": "Gujarati",
    "mar": "Marathi",
    "pan": "Punjabi",
    "sin": "Sinhala",
    "nep": "Nepali",
    "tel": "Telugu",
    "kan": "Kannada",
    "pli": "Pali",
    "pra": "Prakrit",
    "khm": "Khmer",
    "lao": "Lao",
    "jav": "Javanese",
    "sun": "Sundanese",
    "smo": "Samoan",
    "ton": "Tongan",
    "fij": "Fijian",
}

POS_PRIORITY = {"n": 0, "v": 1, "a": 2, "r": 3}

SOUNDEX_MAP = str.maketrans({
    "b": "1", "f": "1", "p": "1", "v": "1",
    "c": "2", "g": "2", "j": "2", "k": "2", "q": "2", "s": "2", "x": "2", "z": "2",
    "d": "3", "t": "3",
    "l": "4",
    "m": "5", "n": "5",
    "r": "6",
})


def soundex(text: str) -> str:
    """American Soundex over normalized alphabetic characters (fast fuzzy bucket)."""
    cleaned = re.sub(r"[^a-z]", "", text.lower())
    if not cleaned:
        return ""
    first = cleaned[0].upper()
    rest = cleaned[1:].translate(SOUNDEX_MAP)
    out = [first]
    prev = cleaned[0].translate(SOUNDEX_MAP)
    for ch in rest:
        if ch.isdigit() and ch != prev:
            out.append(ch)
            if len(out) == 4:
                break
        prev = ch if ch.isdigit() else ""
    return "".join(out).ljust(4, "0")


def norm_word(w: str) -> str:
    return w.strip().lower()


def wrap_ipa(ipa: str) -> str:
    s = ipa.strip()
    if not s:
        return ""
    # Take first pronunciation if comma-separated duplicates appear
    first = s.split(",")[0].strip()
    if not first:
        return ""
    # Clean stray whitespace after stress markers present in a few source entries
    first = re.sub(r"([ˈˌ])\s+", r"\1", first)
    if not (first.startswith("/") and first.endswith("/")):
        first = f"/{first.strip('/')}/"
    return first


def load_us_ipa() -> dict[str, str]:
    print("Loading US IPA (MIT, cmudict-ipa via open-dict-data/ipa-dict)...")
    mapping: dict[str, str] = {}
    with open(US_IPA_PATH, "r", encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 2:
                continue
            word = parts[0].strip().lower()
            ipa = wrap_ipa(parts[1])
            if word and ipa and word not in mapping:
                mapping[word] = ipa
    print(f"  Loaded {len(mapping):,} US IPA entries.")
    return mapping


def load_frequencies() -> dict[str, int]:
    print("Loading word frequency rankings (CC BY-SA 4.0, FrequencyWords)...")
    ranks: dict[str, int] = {}
    rank = 1
    with open(FREQ_PATH, "r", encoding="utf-8") as f:
        for line in f:
            parts = line.strip().split()
            if not parts:
                continue
            word = parts[0].lower()
            if word not in ranks:
                ranks[word] = rank
                rank += 1
    print(f"  Loaded {len(ranks):,} frequency ranks.")
    return ranks


def load_synsets() -> tuple[dict[str, dict], dict[str, tuple[str, str]]]:
    print("Loading OEWN 2026 synsets...")
    synsets: dict[str, dict] = {}
    sense_id_to_target: dict[str, tuple[str, str]] = {}

    for path in sorted(glob.glob(os.path.join(OEWN_DIR, "*.json"))):
        name = os.path.basename(path)
        if not name.startswith(("noun.", "verb.", "adj.", "adv.")):
            continue
        data = json.load(open(path, "r", encoding="utf-8"))
        topic = name.rsplit(".", 1)[0].split(".", 1)[1].replace("_", " ")
        for sid, sdata in data.items():
            if not isinstance(sdata, dict):
                continue
            defs = [d.strip() for d in sdata.get("definition", []) if isinstance(d, str) and d.strip()]
            raw_examples = sdata.get("example", [])
            examples: list[str] = []
            for ex in raw_examples:
                if isinstance(ex, str) and ex.strip():
                    examples.append(ex.strip())
                elif isinstance(ex, dict):
                    txt = ex.get("text", "").strip()
                    if txt:
                        examples.append(txt)
            members = [m.strip() for m in sdata.get("members", []) if isinstance(m, str) and m.strip()]
            pos = sdata.get("partOfSpeech", "n")
            if pos == "s":
                pos = "a"
            synsets[sid] = {
                "pos": pos,
                "definition": defs[0] if defs else "",
                "extra_defs": defs[1:],
                "examples": examples,
                "members": members,
                "hypernym": sdata.get("hypernym", []),
                "similar": sdata.get("similar", []),
                "also": sdata.get("also", []),
                "attribute": sdata.get("attribute", []),
                "topic": topic,
            }
    print(f"  Loaded {len(synsets):,} synsets.")
    return synsets, sense_id_to_target


def extract_example_text(items: list) -> list[str]:
    out = []
    for ex in items:
        if isinstance(ex, str) and ex.strip():
            out.append(ex.strip())
        elif isinstance(ex, dict) and ex.get("text", "").strip():
            out.append(ex["text"].strip())
    return out


def parse_etym_token(raw: str) -> tuple[str, str] | None:
    if ": " not in raw:
        return None
    code, term = raw.split(": ", 1)
    code = code.strip()
    term = term.strip()
    if not code or not term:
        return None
    return code, term


def load_etymologies(valid_norm_words: set[str]) -> dict[str, list[dict]]:
    print("Loading English etymology links (CC BY-SA 3.0, Etymological WordNet)...")
    direct_etym: dict[str, list[tuple[str, str]]] = defaultdict(list)
    non_eng_etym: dict[tuple[str, str], tuple[str, str]] = {}

    with zipfile.ZipFile(ETYMWN_ZIP) as zf:
        with zf.open("etymwn.tsv") as f:
            for raw in f:
                line = raw.decode("utf-8", "ignore").rstrip("\n")
                parts = line.split("\t")
                if len(parts) != 3:
                    continue
                src_raw, rel, dst_raw = parts
                if rel != "rel:etymology":
                    continue
                src = parse_etym_token(src_raw)
                dst = parse_etym_token(dst_raw)
                if not src or not dst:
                    continue
                s_code, s_term = src
                d_code, d_term = dst
                if s_code == "eng":
                    key = s_term.lower()
                    if key in valid_norm_words:
                        # Avoid self-loops and overly noisy blank entries
                        if not (d_code == "eng" and d_term.lower() == key):
                            direct_etym[key].append((d_code, d_term))
                else:
                    # Keep first parent for chain tracing (max 1 extra hop)
                    if (s_code, s_term) not in non_eng_etym and s_code != d_code:
                        non_eng_etym[(s_code, s_term)] = (d_code, d_term)

    result: dict[str, list[dict]] = {}
    for key, parents in direct_etym.items():
        # Deduplicate preserving order, cap at 4 direct etymological origins
        seen = set()
        items: list[dict] = []
        for code, term in parents:
            if (code, term) in seen:
                continue
            seen.add((code, term))
            if code not in LANG_NAMES:
                continue
            entry: dict[str, str] = {"lang": LANG_NAMES[code], "code": code, "term": term}
            # Follow up to 2 hops for non-English roots so users see real lineages
            if code != "eng":
                chain = []
                cur = (code, term)
                visited = {cur}
                for _ in range(2):
                    nxt = non_eng_etym.get(cur)
                    if not nxt or nxt in visited or nxt[0] not in LANG_NAMES:
                        break
                    visited.add(nxt)
                    chain.append({"lang": LANG_NAMES[nxt[0]], "code": nxt[0], "term": nxt[1]})
                    cur = nxt
                if chain:
                    entry["chain"] = chain  # type: ignore[assignment]
            items.append(entry)
            if len(items) >= 4:
                break
        if items:
            result[key] = items

    print(f"  Attached etymology lineages to {len(result):,} English headwords.")
    return result


def build_database() -> None:
    t0 = time.time()
    us_ipa_map = load_us_ipa()
    freq_map = load_frequencies()
    synsets, _ = load_synsets()

    print("Loading OEWN 2026 entries and indexing sense IDs...")
    raw_entries: dict[str, dict] = {}
    sense_id_to_word: dict[str, str] = {}

    for path in sorted(glob.glob(os.path.join(OEWN_DIR, "entries-*.json"))):
        data = json.load(open(path, "r", encoding="utf-8"))
        for word, pos_map in data.items():
            clean_word = word.strip()
            if not clean_word:
                continue
            entry = raw_entries.setdefault(clean_word, {
                "ipa_us": None,
                "ipa_uk": None,
                "ipa_generic": None,
                "forms": [],
                "senses": [],
            })
            seen_forms = set(entry["forms"])
            for raw_pos, info in pos_map.items():
                pos = raw_pos.split("-")[0]
                if pos == "s":
                    pos = "a"
                for p in info.get("pronunciation", []):
                    if not isinstance(p, dict):
                        continue
                    val = wrap_ipa(p.get("value", ""))
                    if not val:
                        continue
                    variety = p.get("variety", "")
                    if variety == "US" and not entry["ipa_us"]:
                        entry["ipa_us"] = val
                    elif variety == "GB" and not entry["ipa_uk"]:
                        entry["ipa_uk"] = val
                    elif not variety and not entry["ipa_generic"]:
                        entry["ipa_generic"] = val
                for frm in info.get("form", []):
                    if isinstance(frm, str):
                        fs = frm.strip()
                        if fs and fs != clean_word and fs not in seen_forms:
                            entry["forms"].append(fs)
                            seen_forms.add(fs)
                for s in info.get("sense", []):
                    sid = s.get("id")
                    if sid:
                        sense_id_to_word[sid] = clean_word
                    entry["senses"].append((pos, s))

    print(f"  Loaded {len(raw_entries):,} unique headwords, {len(sense_id_to_word):,} sense IDs.")

    # Resolve normalized headwords for etymology lookup
    norm_set = {norm_word(w) for w in raw_entries.keys()}
    etym_map = load_etymologies(norm_set)

    # Create fresh SQLite database
    if os.path.exists(OUTPUT_DB):
        os.remove(OUTPUT_DB)

    conn = sqlite3.connect(OUTPUT_DB)
    conn.execute("PRAGMA journal_mode = OFF;")
    conn.execute("PRAGMA synchronous = OFF;")
    conn.execute("PRAGMA temp_store = MEMORY;")
    conn.execute("PRAGMA cache_size = -128000;")
    conn.execute("PRAGMA page_size = 4096;")

    conn.executescript("""
        CREATE TABLE meta (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
        );

        CREATE TABLE words (
            id INTEGER PRIMARY KEY,
            word TEXT NOT NULL,
            normalized TEXT NOT NULL,
            skeleton TEXT NOT NULL,
            ipa_us TEXT,
            ipa_uk TEXT,
            forms_json TEXT,
            etymology_json TEXT,
            freq_rank INTEGER,
            primary_pos TEXT NOT NULL,
            primary_def TEXT NOT NULL,
            sense_count INTEGER NOT NULL,
            has_example INTEGER NOT NULL,
            is_wotd_eligible INTEGER NOT NULL
        );

        CREATE TABLE senses (
            id INTEGER PRIMARY KEY,
            word_id INTEGER NOT NULL,
            synset_id TEXT NOT NULL,
            pos TEXT NOT NULL,
            sense_order INTEGER NOT NULL,
            definition TEXT NOT NULL,
            examples_json TEXT,
            synonyms_json TEXT,
            antonyms_json TEXT,
            related_json TEXT,
            topic TEXT
        );

        CREATE TABLE word_forms (
            form_normalized TEXT NOT NULL,
            word_id INTEGER NOT NULL
        );

        CREATE VIRTUAL TABLE words_fts USING fts5(
            word,
            definitions,
            content='',
            tokenize='porter unicode61'
        );

        CREATE VIRTUAL TABLE words_trigram USING fts5(
            word,
            content='words',
            content_rowid='id',
            tokenize='trigram'
        );
    """)

    print("Populating words, senses, forms, and FTS5 indexes...")
    word_rows = []
    sense_rows = []
    form_rows = []
    fts_rows = []

    next_word_id = 1
    next_sense_id = 1

    # Sort deterministically for clean reproducible builds & better locality
    for word in sorted(raw_entries.keys(), key=lambda w: (w.lower(), w)):
        entry = raw_entries[word]
        senses_raw = entry["senses"]
        if not senses_raw:
            continue

        # Build resolved senses grouped by POS priority
        resolved_senses = []
        for pos, s in senses_raw:
            syn_id = s.get("synset")
            syn = synsets.get(syn_id)
            if not syn or not syn["definition"]:
                continue
            definition = syn["definition"]
            if syn["extra_defs"]:
                definition = f"{definition}; {'; '.join(syn['extra_defs'])}"

            # Examples: combine synset examples (and sense sent if non-template)
            examples = list(syn["examples"])
            seen_ex = {e.lower() for e in examples}
            for ex in s.get("sent", []):
                if isinstance(ex, str) and ex.strip() and ex.strip().lower() not in seen_ex:
                    examples.append(ex.strip())
                    seen_ex.add(ex.strip().lower())

            # Synonyms: other members in the same synset
            synonyms = []
            seen_syn = {word.lower()}
            for m in syn["members"]:
                ml = m.lower()
                if ml not in seen_syn:
                    synonyms.append(m)
                    seen_syn.add(ml)

            # Antonyms: sense-level explicit antonyms
            antonyms = []
            seen_ant = set()
            for target_sid in s.get("antonym", []):
                tw = sense_id_to_word.get(target_sid)
                if tw and tw.lower() not in seen_ant and tw.lower() != word.lower():
                    antonyms.append(tw)
                    seen_ant.add(tw.lower())

            # Related words: derivations, pertainyms, similar, also, hypernym members
            related = []
            seen_rel = {word.lower()} | {x.lower() for x in synonyms} | {x.lower() for x in antonyms}

            def add_rel(term: str, rel_label: str) -> None:
                tl = term.lower()
                if tl not in seen_rel and len(related) < 12:
                    related.append({"word": term, "relation": rel_label})
                    seen_rel.add(tl)

            for target_sid in s.get("derivation", []):
                tw = sense_id_to_word.get(target_sid)
                if tw:
                    add_rel(tw, "derived")
            for target_sid in s.get("pertainym", []):
                tw = sense_id_to_word.get(target_sid)
                if tw:
                    add_rel(tw, "pertains to")
            for target_sid in s.get("also", []):
                tw = sense_id_to_word.get(target_sid)
                if tw:
                    add_rel(tw, "see also")
            for syn_target_id in syn.get("similar", []):
                st = synsets.get(syn_target_id)
                if st and st["members"]:
                    add_rel(st["members"][0], "similar")
            for syn_target_id in syn.get("hypernym", [])[:2]:
                st = synsets.get(syn_target_id)
                if st and st["members"]:
                    add_rel(st["members"][0], "broader")

            resolved_senses.append({
                "synset_id": syn_id,
                "pos": pos,
                "definition": definition,
                "examples": examples[:5],
                "synonyms": synonyms[:16],
                "antonyms": antonyms[:12],
                "related": related,
                "topic": syn.get("topic") if syn.get("topic") not in ("Tops", "all", "pert", "ppl") else None,
            })

        if not resolved_senses:
            continue

        resolved_senses.sort(key=lambda item: (POS_PRIORITY.get(item["pos"], 9), 0 if item["examples"] else 1))

        nw = norm_word(word)
        sk = soundex(word)
        # Prefer OEWN US IPA, fall back to MIT cmudict-ipa, then OEWN generic
        ipa_us = entry["ipa_us"] or us_ipa_map.get(nw) or entry["ipa_generic"]
        ipa_uk = entry["ipa_uk"]
        forms = entry["forms"]
        etym = etym_map.get(nw)
        freq_rank = freq_map.get(nw)
        primary_pos = resolved_senses[0]["pos"]
        primary_def = resolved_senses[0]["definition"]
        has_example = 1 if any(rs["examples"] for rs in resolved_senses) else 0

        # Eligible for Word of the Day: pure alphabetic single word, 5..14 chars,
        # lowercase headword, interesting frequency band (1000..28000), has example & IPA
        is_wotd = 1 if (
            word.isalpha()
            and word.islower()
            and 5 <= len(word) <= 14
            and freq_rank is not None
            and 1000 <= freq_rank <= 28000
            and has_example == 1
            and ipa_us is not None
            and len(primary_def) >= 18
            and len(primary_def) <= 180
        ) else 0

        wid = next_word_id
        next_word_id += 1

        word_rows.append((
            wid,
            word,
            nw,
            sk,
            ipa_us,
            ipa_uk,
            json.dumps(forms, ensure_ascii=False) if forms else None,
            json.dumps(etym, ensure_ascii=False) if etym else None,
            freq_rank,
            primary_pos,
            primary_def,
            len(resolved_senses),
            has_example,
            is_wotd,
        ))

        all_defs_for_fts = []
        for idx, rs in enumerate(resolved_senses):
            sense_rows.append((
                next_sense_id,
                wid,
                rs["synset_id"],
                rs["pos"],
                idx,
                rs["definition"],
                json.dumps(rs["examples"], ensure_ascii=False) if rs["examples"] else None,
                json.dumps(rs["synonyms"], ensure_ascii=False) if rs["synonyms"] else None,
                json.dumps(rs["antonyms"], ensure_ascii=False) if rs["antonyms"] else None,
                json.dumps(rs["related"], ensure_ascii=False) if rs["related"] else None,
                rs["topic"],
            ))
            next_sense_id += 1
            all_defs_for_fts.append(rs["definition"])

        for f in forms:
            form_rows.append((norm_word(f), wid))

        fts_rows.append((wid, word, " ".join(all_defs_for_fts)))

    conn.executemany(
        "INSERT INTO words (id, word, normalized, skeleton, ipa_us, ipa_uk, forms_json, etymology_json, freq_rank, primary_pos, primary_def, sense_count, has_example, is_wotd_eligible) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
        word_rows,
    )
    conn.executemany(
        "INSERT INTO senses (id, word_id, synset_id, pos, sense_order, definition, examples_json, synonyms_json, antonyms_json, related_json, topic) VALUES (?,?,?,?,?,?,?,?,?,?,?)",
        sense_rows,
    )
    conn.executemany(
        "INSERT INTO word_forms (form_normalized, word_id) VALUES (?,?)",
        form_rows,
    )
    conn.executemany(
        "INSERT INTO words_fts (rowid, word, definitions) VALUES (?,?,?)",
        fts_rows,
    )

    print("Building trigram substring index & B-tree indexes...")
    conn.execute("INSERT INTO words_trigram(words_trigram) VALUES('rebuild');")

    conn.executescript("""
        CREATE INDEX idx_words_norm_prefix ON words(normalized COLLATE BINARY);
        CREATE INDEX idx_words_skeleton ON words(skeleton);
        CREATE INDEX idx_words_len ON words(length(normalized));
        CREATE INDEX idx_words_freq ON words(freq_rank) WHERE freq_rank IS NOT NULL;
        CREATE INDEX idx_words_wotd ON words(is_wotd_eligible) WHERE is_wotd_eligible = 1;
        CREATE INDEX idx_senses_word_id ON senses(word_id, sense_order);
        CREATE INDEX idx_forms_norm ON word_forms(form_normalized);
    """)

    wotd_count = sum(1 for r in word_rows if r[13] == 1)
    ipa_count = sum(1 for r in word_rows if r[4] is not None)
    uk_ipa_count = sum(1 for r in word_rows if r[5] is not None)
    etym_count = sum(1 for r in word_rows if r[7] is not None)
    example_word_count = sum(1 for r in word_rows if r[12] == 1)

    meta_items = [
        ("schema_version", "1"),
        ("built_at", datetime.now(timezone.utc).isoformat()),
        ("word_count", str(len(word_rows))),
        ("sense_count", str(len(sense_rows))),
        ("ipa_us_count", str(ipa_count)),
        ("ipa_uk_count", str(uk_ipa_count)),
        ("etymology_count", str(etym_count)),
        ("example_word_count", str(example_word_count)),
        ("wotd_pool_count", str(wotd_count)),
        ("primary_source", "Open English WordNet 2026 (CC BY 4.0 / Princeton WordNet License)"),
        ("ipa_source", "open-dict-data/ipa-dict en_US / cmudict-ipa (MIT License) & OEWN 2026"),
        ("frequency_source", "hermitdave/FrequencyWords en_50k (CC BY-SA 4.0 content / MIT code)"),
        ("etymology_source", "Etymological Wordnet 2013-02-08 (CC BY-SA 3.0)"),
    ]
    conn.executemany("INSERT INTO meta (key, value) VALUES (?,?)", meta_items)

    print("Optimizing FTS5 & VACUUM...")
    conn.execute("INSERT INTO words_fts(words_fts) VALUES('optimize');")
    conn.execute("INSERT INTO words_trigram(words_trigram) VALUES('optimize');")
    conn.execute("ANALYZE;")
    conn.commit()
    conn.execute("VACUUM;")
    conn.close()

    size_mb = os.path.getsize(OUTPUT_DB) / (1024 * 1024)
    print(f"\nDONE in {time.time() - t0:.1f}s!")
    print(f"  Database: {OUTPUT_DB} ({size_mb:.1f} MB)")
    print(f"  Words: {len(word_rows):,}")
    print(f"  Senses: {len(sense_rows):,}")
    print(f"  US IPA: {ipa_count:,} | UK IPA (OEWN): {uk_ipa_count:,}")
    print(f"  Etymologies: {etym_count:,}")
    print(f"  Words with examples: {example_word_count:,}")
    print(f"  Word of the Day pool: {wotd_count:,}")


if __name__ == "__main__":
    build_database()

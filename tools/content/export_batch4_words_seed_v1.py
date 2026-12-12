#!/usr/bin/env python3
"""Export human-approved ET-10D Batch 4 (4,284 open-license words) into
etyra-seed-package v1 JSON.

Strictly enforces that ONLY records explicitly marked `approved` in
docs/ET10D_BATCH4_WORDS.csv are exported. Deferred/pending/excluded rows are
skipped. Never reads or modifies the raw Muse XLSX workbook.
"""

from __future__ import annotations

import csv
import hashlib
import json
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parents[2]
WORDS_CSV = ROOT_DIR / "docs" / "ET10D_BATCH4_WORDS.csv"
OUT_PATH = ROOT_DIR / "assets" / "seed" / "etyra_v0_3_words_batch4.json"

REVIEW_META = {
    "reviewedBy": "LovMus",
    "reviewReference": "docs/ET10D_BATCH4_REVIEW.md",
    "reviewedAt": "2026-12-12T12:45:08Z",
    "approvedForRedistribution": True,
}

CANONICAL_SOURCES = {
    "SRC-WIKTIONARY-TRANS": {
        "id": "SRC-WIKTIONARY-TRANS",
        "title": "English Wiktionary Translations",
        "publisher": "Wikimedia Foundation",
        "url": "https://en.wiktionary.org/",
        "licenseName": "CC BY-SA 4.0",
        "licenseUrl": "https://creativecommons.org/licenses/by-sa/4.0/",
        "attributionText": "English Wiktionary contributors (https://en.wiktionary.org/), licensed under CC BY-SA 4.0.",
        "accessedAt": "2026-11-22T00:00:00Z",
        "redistributionDecision": "approved_for_redistribution",
    },
    "SRC-KAIKKI-WIKT": {
        "id": "SRC-KAIKKI-WIKT",
        "title": "Kaikki English (Wiktextract / Wiktionary)",
        "publisher": "Kaikki.org / English Wiktionary contributors",
        "url": "https://kaikki.org/dictionary/English/",
        "licenseName": "CC BY-SA 4.0",
        "licenseUrl": "https://creativecommons.org/licenses/by-sa/4.0/",
        "attributionText": "Kaikki.org / English Wiktionary contributors (https://kaikki.org/dictionary/English/), licensed under CC BY-SA 4.0.",
        "accessedAt": "2026-11-14T00:00:00Z",
        "redistributionDecision": "approved_for_redistribution",
    },
    "SRC-OEWN-2024": {
        "id": "SRC-OEWN-2024",
        "title": "Open English WordNet 2024 Edition",
        "publisher": "Global WordNet Association",
        "edition": "2024",
        "url": "https://github.com/globalwordnet/english-wordnet/releases/tag/2024-edition",
        "licenseName": "CC BY 4.0",
        "licenseUrl": "https://creativecommons.org/licenses/by/4.0/",
        "attributionText": "Open English WordNet 2024 Edition (https://en-word.net/), licensed under CC BY 4.0; derived from Princeton WordNet.",
        "accessedAt": "2026-11-14T00:00:00Z",
        "redistributionDecision": "approved_for_redistribution",
    },
    "SRC-OEWN-2025": {
        "id": "SRC-OEWN-2025",
        "title": "Open English WordNet 2025 Edition",
        "publisher": "Global WordNet Association",
        "edition": "2025",
        "url": "https://github.com/globalwordnet/english-wordnet",
        "licenseName": "CC BY 4.0",
        "licenseUrl": "https://creativecommons.org/licenses/by/4.0/",
        "attributionText": "Open English WordNet 2025 Edition (https://en-word.net/), licensed under CC BY 4.0; derived from Princeton WordNet.",
        "accessedAt": "2026-11-22T00:00:00Z",
        "redistributionDecision": "approved_for_redistribution",
    },
}


def main() -> None:
    words_by_id: dict[str, dict] = {}
    used_source_ids: set[str] = set()
    skipped = 0

    with WORDS_CSV.open(encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            if row["human_review_decision"].strip() != "approved":
                skipped += 1
                continue
            word_id = row["word_id"].strip()
            headword = row["headword"].strip()
            norm_word = row["normalized_word"].strip() or headword.lower()
            pos = row["part_of_speech"].strip() or None
            definition = row["en_definition_candidate"].strip()
            translation = row["muse_zh_draft"].strip()
            word_src = row["word_source_id"].strip()

            if word_src not in CANONICAL_SOURCES:
                raise SystemExit(
                    f"Blocked non-canonical source: {word_src} for {headword}"
                )
            if not definition or not translation:
                raise SystemExit(
                    f"Blank definition or translation for approved word {headword}"
                )
            used_source_ids.add(word_src)

            if word_id in words_by_id:
                raise SystemExit(f"Duplicate word_id in Batch 4: {word_id}")

            words_by_id[word_id] = {
                "id": word_id,
                "word": headword,
                "normalizedWord": norm_word,
                "partOfSpeech": pos,
                "definition": definition,
                "translation": translation,
                "pronunciationRef": None,
                "reviewStatus": "approved",
                "sourceIds": [word_src],
            }

    package = {
        "format": "etyra-seed-package",
        "formatVersion": 1,
        "packageId": "etyra-v0.3-words-batch4",
        "version": 1,
        "review": REVIEW_META,
        "sources": [CANONICAL_SOURCES[sid] for sid in sorted(used_source_ids)],
        "roots": [],
        "affixes": [],
        "words": sorted(words_by_id.values(), key=lambda w: w["id"]),
        "components": [],
        "examples": [],
    }

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    # Compact JSON keeps the bundled 4,284-word asset lean (~1.1 MB) and fast to parse.
    payload_text = json.dumps(package, ensure_ascii=False, separators=(",", ":")) + "\n"
    OUT_PATH.write_text(payload_text, encoding="utf-8")
    sha256 = hashlib.sha256(payload_text.encode("utf-8")).hexdigest()
    size_kb = len(payload_text.encode("utf-8")) / 1024.0
    print(
        f"Exported {OUT_PATH.relative_to(ROOT_DIR)}: "
        f"sources={len(package['sources'])}, words={len(package['words'])}, "
        f"skipped={skipped}, size={size_kb:.1f} KiB, sha256={sha256}"
    )


if __name__ == "__main__":
    main()

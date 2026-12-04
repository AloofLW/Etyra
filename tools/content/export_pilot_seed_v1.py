#!/usr/bin/env python3
"""Export human-approved Pilot Batch 1 records into etyra-seed-package v1 JSON.

Strictly enforces that ONLY records explicitly marked `approved` in the review
CSV are exported. Deferred/pending/excluded rows are skipped. Never reads or
modifies the raw Muse XLSX workbook.
"""

from __future__ import annotations

import csv
import json
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parents[2]
CSV_PATH = ROOT_DIR / "docs" / "V0_1_PILOT_WORDS_BATCH1.csv"
OUT_PATH = ROOT_DIR / "assets" / "seed" / "etyra_v0_1_pilot_batch1.json"

REVIEW_META = {
    "reviewedBy": "LovMus",
    "reviewReference": "docs/V0_1_PILOT_REVIEW_BATCH1.md",
    "reviewedAt": "2026-12-04T14:53:28Z",
    "approvedForRedistribution": True,
}

CANONICAL_SOURCES = {
    "SRC-WIKTIONARY": {
        "id": "SRC-WIKTIONARY",
        "title": "English Wiktionary",
        "publisher": "Wikimedia Foundation",
        "url": "https://en.wiktionary.org/",
        "licenseName": "CC BY-SA 4.0",
        "licenseUrl": "https://creativecommons.org/licenses/by-sa/4.0/",
        "attributionText": "English Wiktionary contributors (https://en.wiktionary.org/), licensed under CC BY-SA 4.0.",
        "accessedAt": "2026-11-22T00:00:00Z",
        "redistributionDecision": "approved_for_redistribution",
    },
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

APPROVED_PILOT_ROOTS = [
    {
        "id": "RC-123",
        "lemma": "sta",
        "displayForm": "sta- / stat-",
        "language": "Latin",
        "meaning": "站立（拉丁 stāre）",
        "originNote": "Derived from Latin stāre ('to stand'); verified via English Wiktionary.",
        "reviewStatus": "approved",
        "verificationStatus": "verified",
        "sourceIds": ["SRC-WIKTIONARY"],
    },
    {
        "id": "RC-089",
        "lemma": "ven",
        "displayForm": "ven- / vent-",
        "language": "Latin",
        "meaning": "来（拉丁 venīre）",
        "originNote": "Derived from Latin venīre ('to come'); verified via English Wiktionary.",
        "reviewStatus": "approved",
        "verificationStatus": "verified",
        "sourceIds": ["SRC-WIKTIONARY"],
    },
    {
        "id": "RC-006",
        "lemma": "ced",
        "displayForm": "ced- / cess-",
        "language": "Latin",
        "meaning": "去；走（拉丁 cēdere）",
        "originNote": "Derived from Latin cēdere ('to go, yield'); verified via English Wiktionary.",
        "reviewStatus": "approved",
        "verificationStatus": "verified",
        "sourceIds": ["SRC-WIKTIONARY"],
    },
    {
        "id": "RC-010",
        "lemma": "fac",
        "displayForm": "fac- / fact- / fic-",
        "language": "Latin",
        "meaning": "做；制造（拉丁 facere）",
        "originNote": "Derived from Latin facere ('to make, do'); verified via English Wiktionary.",
        "reviewStatus": "approved",
        "verificationStatus": "verified",
        "sourceIds": ["SRC-WIKTIONARY"],
    },
    {
        "id": "RC-017",
        "lemma": "leg",
        "displayForm": "leg- / lect-",
        "language": "Latin",
        "meaning": "读；选择（拉丁 legere）",
        "originNote": "Derived from Latin legere ('to gather, choose, read'); verified via English Wiktionary.",
        "reviewStatus": "approved",
        "verificationStatus": "verified",
        "sourceIds": ["SRC-WIKTIONARY"],
    },
]


def main() -> None:
    words_by_id: dict[str, dict] = {}
    components: list[dict] = []
    seen_components: set[tuple[str, str, str, str]] = set()
    used_source_ids: set[str] = {"SRC-WIKTIONARY"}
    skipped = 0

    with CSV_PATH.open(encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            if row["human_review_decision"].strip() != "approved":
                skipped += 1
                continue
            word_id = row["word_id"].strip()
            headword = row["headword"].strip()
            pos = row["part_of_speech"].strip() or None
            definition = row["oewn_en_definition_candidate"].strip()
            translation = row["muse_zh_draft"].strip()
            word_src = row["word_source_id"].strip()
            root_id = row["root_id"].strip()
            role = row["component_role"].strip() or "root"

            if word_src not in CANONICAL_SOURCES:
                raise SystemExit(f"Blocked non-canonical source: {word_src} for {headword}")
            used_source_ids.add(word_src)

            if word_id not in words_by_id:
                words_by_id[word_id] = {
                    "id": word_id,
                    "word": headword,
                    "normalizedWord": headword.lower(),
                    "partOfSpeech": pos,
                    "definition": definition,
                    "translation": translation,
                    "pronunciationRef": None,
                    "reviewStatus": "approved",
                    "sourceIds": [word_src],
                }

            comp_key = (word_id, "root", root_id, role)
            if comp_key not in seen_components:
                seen_components.add(comp_key)
                components.append(
                    {
                        "wordId": word_id,
                        "componentType": "root",
                        "componentId": root_id,
                        "role": role,
                        "confidence": 1.0,
                        "reviewStatus": "approved",
                        "sourceIds": ["SRC-WIKTIONARY"],
                    }
                )

    package = {
        "format": "etyra-seed-package",
        "formatVersion": 1,
        "packageId": "etyra-v0.1-pilot-batch1",
        "version": 1,
        "review": REVIEW_META,
        "sources": [CANONICAL_SOURCES[sid] for sid in sorted(used_source_ids)],
        "roots": APPROVED_PILOT_ROOTS,
        "affixes": [],
        "words": sorted(words_by_id.values(), key=lambda w: w["id"]),
        "components": sorted(
            components, key=lambda c: (c["componentId"], c["wordId"])
        ),
        "examples": [],
    }

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text(
        json.dumps(package, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(
        f"Exported {OUT_PATH.relative_to(ROOT_DIR)}: "
        f"sources={len(package['sources'])}, roots={len(package['roots'])}, "
        f"words={len(package['words'])}, components={len(package['components'])}, "
        f"skipped={skipped}"
    )


if __name__ == "__main__":
    main()

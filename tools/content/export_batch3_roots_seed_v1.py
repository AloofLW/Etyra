#!/usr/bin/env python3
"""Export human-approved ET-10D Batch 3 (59 new open-license roots + 365
open-license root-linked words, including verbatim existing root stubs for
self-contained SeedPackageLoader validation) into etyra-seed-package v1 JSON.

Strictly enforces that ONLY records explicitly marked `approved` in
docs/ET10D_BATCH3_ROOTS.csv and docs/ET10D_BATCH3_WORDS.csv are exported.
Deferred/pending/excluded rows are skipped. Never reads or modifies the raw
Muse XLSX workbook.
"""

from __future__ import annotations

import csv
import hashlib
import json
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parents[2]
ROOTS_CSV = ROOT_DIR / "docs" / "ET10D_BATCH3_ROOTS.csv"
WORDS_CSV = ROOT_DIR / "docs" / "ET10D_BATCH3_WORDS.csv"
EXISTING_SEEDS = [
    ROOT_DIR / "assets" / "seed" / "etyra_v0_1_pilot_batch1.json",
    ROOT_DIR / "assets" / "seed" / "etyra_v0_1_core_batch2.json",
]
OUT_PATH = ROOT_DIR / "assets" / "seed" / "etyra_v0_3_roots_batch3.json"

REVIEW_META = {
    "reviewedBy": "LovMus",
    "reviewReference": "docs/ET10D_BATCH3_REVIEW.md",
    "reviewedAt": "2026-12-12T11:32:48Z",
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


def map_language(raw: str) -> str:
    if "希腊" in raw or "greek" in raw.lower():
        return "Greek"
    return "Latin"


def build_origin_note(language: str, locator: str) -> str:
    loc = locator.split("|")[0].strip()
    return f"Derived from {language} root; verified via English Wiktionary ({loc})."


def main() -> None:
    existing_roots: dict[str, dict] = {}
    for sp in EXISTING_SEEDS:
        data = json.loads(sp.read_text(encoding="utf-8"))
        for r in data.get("roots", []):
            existing_roots[r["id"]] = r

    roots_by_id: dict[str, dict] = {}
    used_source_ids: set[str] = {"SRC-WIKTIONARY"}
    skipped_roots = 0

    with ROOTS_CSV.open(encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            if row["human_review_decision"].strip() != "approved":
                skipped_roots += 1
                continue
            rid = row["root_id"].strip()
            lemma = row["lemma"].strip()
            display_form = row["display_form"].strip()
            language = map_language(row["language"].strip())
            meaning = row["meaning_zh"].strip()
            src_id = row["source_id"].strip()
            locator = row["source_locator"].strip()
            if src_id not in CANONICAL_SOURCES:
                raise SystemExit(f"Blocked non-canonical root source: {src_id} for {rid}")
            used_source_ids.add(src_id)
            roots_by_id[rid] = {
                "id": rid,
                "lemma": lemma,
                "displayForm": display_form,
                "language": language,
                "meaning": meaning,
                "originNote": build_origin_note(language, locator),
                "reviewStatus": "approved",
                "verificationStatus": "verified",
                "sourceIds": [src_id],
            }

    words_by_id: dict[str, dict] = {}
    components: list[dict] = []
    seen_components: set[tuple[str, str, str, str]] = set()
    referenced_existing_roots: set[str] = set()
    skipped_words = 0

    with WORDS_CSV.open(encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            if row["human_review_decision"].strip() != "approved":
                skipped_words += 1
                continue
            word_id = row["word_id"].strip()
            headword = row["headword"].strip()
            pos = row["part_of_speech"].strip() or None
            definition = row["en_definition_candidate"].strip()
            translation = row["muse_zh_draft"].strip()
            word_src = row["word_source_id"].strip()
            root_id = row["root_id"].strip()
            role = row["component_role"].strip() or "root"

            if word_src not in CANONICAL_SOURCES:
                raise SystemExit(f"Blocked non-canonical word source: {word_src} for {headword}")
            used_source_ids.add(word_src)

            if root_id not in roots_by_id:
                if root_id in existing_roots:
                    # Copy verbatim existing root so SeedPackageLoader sees
                    # self-contained references and SeedImporter skips byte-identical rows.
                    roots_by_id[root_id] = existing_roots[root_id]
                    referenced_existing_roots.add(root_id)
                else:
                    raise SystemExit(f"Dangling root reference: {root_id} for {headword}")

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
        "packageId": "etyra-v0.3-roots-batch3",
        "version": 1,
        "review": REVIEW_META,
        "sources": [CANONICAL_SOURCES[sid] for sid in sorted(used_source_ids)],
        "roots": sorted(roots_by_id.values(), key=lambda r: r["id"]),
        "affixes": [],
        "words": sorted(words_by_id.values(), key=lambda w: w["id"]),
        "components": sorted(
            components, key=lambda c: (c["componentId"], c["wordId"])
        ),
        "examples": [],
    }

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    payload_text = json.dumps(package, ensure_ascii=False, indent=2) + "\n"
    OUT_PATH.write_text(payload_text, encoding="utf-8")
    sha256 = hashlib.sha256(payload_text.encode("utf-8")).hexdigest()
    new_root_count = len(roots_by_id) - len(referenced_existing_roots)
    print(
        f"Exported {OUT_PATH.relative_to(ROOT_DIR)}: "
        f"sources={len(package['sources'])}, "
        f"roots={len(package['roots'])} (new={new_root_count}, existing_stubs={len(referenced_existing_roots)}), "
        f"words={len(package['words'])}, components={len(package['components'])}, "
        f"skipped_roots={skipped_roots}, skipped_words={skipped_words}, "
        f"sha256={sha256}"
    )


if __name__ == "__main__":
    main()

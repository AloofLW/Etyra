#!/usr/bin/env python3
"""Export human-approved ET-14 Batch 6 (50 high-frequency open-license English
affixes + 413 pinned-oldid Wiktionary word-affix relations across 409 existing
verified words) into etyra-seed-package v1 JSON.

Strictly enforces that ONLY records explicitly marked `approved` in
docs/ET14_AFFIXES_BATCH6.csv are exported. Copies verbatim existing Word JSON
objects and their SourceRefs from assets/seed/batch1..batch5 so SeedPackageLoader
self-contained validation and SeedImporter byte-identical conflict checks both
pass with zero conflicts.
"""

from __future__ import annotations

import csv
import glob
import hashlib
import json
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parents[2]
SEED_DIR = ROOT_DIR / "assets" / "seed"
BATCH6_CSV = ROOT_DIR / "docs" / "ET14_AFFIXES_BATCH6.csv"
OUT_PATH = SEED_DIR / "etyra_v0_5_affixes_batch6.json"

REVIEW_META = {
    "reviewedBy": "LovMus",
    "reviewReference": "docs/ET14_AFFIXES_REVIEW.md",
    "reviewedAt": "2026-12-19T10:32:45Z",
    "approvedForRedistribution": True,
}

WIKTIONARY_ATTRIBUTION = (
    "English Wiktionary contributors (https://en.wiktionary.org/), "
    "licensed under CC BY-SA 4.0."
)


def load_existing_words_and_sources() -> tuple[dict[str, dict], dict[str, dict]]:
    words_by_id: dict[str, dict] = {}
    sources_by_id: dict[str, dict] = {}
    for p in sorted(glob.glob(str(SEED_DIR / "*.json"))):
        if Path(p).resolve() == OUT_PATH.resolve():
            continue
        with open(p, encoding="utf-8") as f:
            pkg = json.load(f)
        pkg_sources = {s["id"]: s for s in pkg.get("sources", [])}
        for sid, s in pkg_sources.items():
            if sid not in sources_by_id:
                sources_by_id[sid] = s
        for w in pkg.get("words", []):
            wid = w["id"]
            if wid not in words_by_id:
                words_by_id[wid] = w
                for sid in w.get("sourceIds", []):
                    if sid in pkg_sources:
                        sources_by_id[sid] = pkg_sources[sid]
    return words_by_id, sources_by_id


def main() -> None:
    existing_words, existing_sources = load_existing_words_and_sources()

    sources_by_id: dict[str, dict] = {}
    affixes_by_id: dict[str, dict] = {}
    words_by_id: dict[str, dict] = {}
    components_by_key: dict[tuple[str, str, str, str], dict] = {}
    skipped = 0

    with BATCH6_CSV.open(encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            if row["review_status"].strip() != "approved":
                skipped += 1
                continue

            affix_id = row["affix_id"].strip()
            affix_form = row["affix_form"].strip()
            affix_kind = row["affix_kind"].strip()
            affix_meaning = row["affix_meaning"].strip()
            affix_url = row["affix_wiktionary_url"].strip()
            word_id = row["word_id"].strip()
            rev_id = row["wiktionary_revision_id"].strip()
            rev_url = row["wiktionary_revision_url"].strip()
            headword = row["word"].strip()

            if affix_kind not in ("prefix", "suffix", "other"):
                raise SystemExit(f"Invalid affix kind {affix_kind} for {affix_id}")
            if not affix_meaning or not affix_url or not rev_id or not rev_url:
                raise SystemExit(f"Incomplete metadata for {affix_id} / {headword}")
            if word_id not in existing_words:
                raise SystemExit(
                    f"Word {word_id} ({headword}) not found in existing approved seeds"
                )

            # 1) Verbatim existing Word + its exact SourceRefs.
            if word_id not in words_by_id:
                word_obj = existing_words[word_id]
                words_by_id[word_id] = word_obj
                for sid in word_obj["sourceIds"]:
                    if sid not in existing_sources:
                        raise SystemExit(f"Missing source {sid} for word {word_id}")
                    sources_by_id[sid] = existing_sources[sid]

            # 2) Affix entry + its Wiktionary CC BY-SA 4.0 SourceRef.
            affix_src_id = f"SRC-WIKT-{affix_id.upper().replace('.', '-')}"
            if affix_src_id not in sources_by_id:
                sources_by_id[affix_src_id] = {
                    "id": affix_src_id,
                    "title": f"English Wiktionary: {affix_form}",
                    "publisher": "Wikimedia Foundation",
                    "url": affix_url,
                    "licenseName": "CC BY-SA 4.0",
                    "licenseUrl": "https://creativecommons.org/licenses/by-sa/4.0/",
                    "attributionText": WIKTIONARY_ATTRIBUTION,
                    "accessedAt": "2026-12-19T00:00:00Z",
                    "redistributionDecision": "approved_for_redistribution",
                }
            if affix_id not in affixes_by_id:
                affixes_by_id[affix_id] = {
                    "id": affix_id,
                    "form": affix_form,
                    "kind": affix_kind,
                    "meaning": affix_meaning,
                    "reviewStatus": "approved",
                    "verificationStatus": "verified",
                    "sourceIds": [affix_src_id],
                }

            # 3) WordComponent (word <-> affix) + pinned oldid Wiktionary SourceRef.
            comp_src_id = f"SRC-WIKT-OLDID-{rev_id}"
            if comp_src_id not in sources_by_id:
                sources_by_id[comp_src_id] = {
                    "id": comp_src_id,
                    "title": f"English Wiktionary: {headword} (oldid {rev_id})",
                    "publisher": "Wikimedia Foundation",
                    "edition": f"oldid={rev_id}",
                    "url": rev_url,
                    "licenseName": "CC BY-SA 4.0",
                    "licenseUrl": "https://creativecommons.org/licenses/by-sa/4.0/",
                    "attributionText": WIKTIONARY_ATTRIBUTION,
                    "accessedAt": "2026-11-14T00:00:00Z",
                    "redistributionDecision": "approved_for_redistribution",
                }
            comp_key = (word_id, "affix", affix_id, affix_kind)
            if comp_key in components_by_key:
                raise SystemExit(f"Duplicate component key: {comp_key}")
            components_by_key[comp_key] = {
                "wordId": word_id,
                "componentType": "affix",
                "componentId": affix_id,
                "role": affix_kind,
                "confidence": 0.95,
                "reviewStatus": "approved",
                "sourceIds": [comp_src_id],
            }

    package = {
        "format": "etyra-seed-package",
        "formatVersion": 1,
        "packageId": "etyra-v0.5-affixes-batch6",
        "version": 1,
        "review": REVIEW_META,
        "sources": [sources_by_id[sid] for sid in sorted(sources_by_id)],
        "roots": [],
        "affixes": sorted(affixes_by_id.values(), key=lambda a: a["id"]),
        "words": sorted(words_by_id.values(), key=lambda w: w["id"]),
        "components": [
            components_by_key[k] for k in sorted(components_by_key)
        ],
        "examples": [],
    }

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    payload_text = json.dumps(package, ensure_ascii=False, separators=(",", ":")) + "\n"
    OUT_PATH.write_text(payload_text, encoding="utf-8")
    sha256 = hashlib.sha256(payload_text.encode("utf-8")).hexdigest()
    size_kb = len(payload_text.encode("utf-8")) / 1024.0
    print(
        f"Exported {OUT_PATH.relative_to(ROOT_DIR)}: "
        f"sources={len(package['sources'])}, affixes={len(package['affixes'])}, "
        f"words(verbatim)={len(package['words'])}, components={len(package['components'])}, "
        f"skipped={skipped}, size={size_kb:.1f} KiB, sha256={sha256}"
    )


if __name__ == "__main__":
    main()

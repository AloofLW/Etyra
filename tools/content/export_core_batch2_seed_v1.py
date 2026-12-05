#!/usr/bin/env python3
"""Export human-approved v0.1 Core Batch 2 (45 Latin roots + 373 open-license words)
into etyra-seed-package v1 JSON.

Strictly enforces that ONLY records explicitly marked `approved` in
docs/V0_1_REMAINING_45_WORDS.csv are exported. Deferred/pending/excluded rows
are skipped. Never reads or modifies the raw Muse XLSX workbook.
"""

from __future__ import annotations

import csv
import json
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parents[2]
CSV_PATH = ROOT_DIR / "docs" / "V0_1_REMAINING_45_WORDS.csv"
OUT_PATH = ROOT_DIR / "assets" / "seed" / "etyra_v0_1_core_batch2.json"

REVIEW_META = {
    "reviewedBy": "LovMus",
    "reviewReference": "docs/V0_1_REMAINING_45_REVIEW.md",
    "reviewedAt": "2026-12-05T10:55:17Z",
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

RAW_ROOTS = [
    ("RC-040", "vid", "vid- / vis-", "看（拉丁 vidēre）", "Derived from Latin vidēre ('to see'); verified via English Wiktionary."),
    ("RC-001", "act", "act- / ag-", "做；行动（拉丁 agere）", "Derived from Latin agere ('to do, act'); verified via English Wiktionary."),
    ("RC-011", "fer", "fer-", "携带；带来（拉丁 ferre）", "Derived from Latin ferre ('to bear, carry'); verified via English Wiktionary."),
    ("RC-019", "man", "man- / manu-", "手（拉丁 manus）", "Derived from Latin manus ('hand'); verified via English Wiktionary."),
    ("RC-033", "spect", "spect- / spic-", "看（拉丁 specere）", "Derived from Latin specere ('to look at'); verified via English Wiktionary."),
    ("RC-056", "pon", "pon- / pos-", "放置；放（拉丁 pōnere）", "Derived from Latin pōnere ('to place, put'); verified via English Wiktionary."),
    ("RC-073", "sist", "sist-", "站立；使站立（拉丁 sistere）", "Derived from Latin sistere ('to stand, set'); verified via English Wiktionary."),
    ("RC-021", "mot", "mot- / mov-", "移动（拉丁 movēre）", "Derived from Latin movēre ('to move'); verified via English Wiktionary."),
    ("RC-054", "tend", "tend- / tens-", "伸展；指向（拉丁 tendere）", "Derived from Latin tendere ('to stretch, aim'); verified via English Wiktionary."),
    ("RC-055", "vert", "vert- / vers-", "转动；转向（拉丁 vertere）", "Derived from Latin vertere ('to turn'); verified via English Wiktionary."),
    ("RC-083", "plic", "plic- / ply-", "折叠（拉丁 plicāre）", "Derived from Latin plicāre ('to fold'); verified via English Wiktionary."),
    ("RC-101", "part", "part-", "部分（拉丁 pars / partis）", "Derived from Latin pars, partis ('part'); verified via English Wiktionary."),
    ("RC-008", "dic", "dic- / dict-", "说；言（拉丁 dīcere）", "Derived from Latin dīcere ('to say, speak'); verified via English Wiktionary."),
    ("RC-051", "pend", "pend- / pens-", "悬挂；称量（拉丁 pendere）", "Derived from Latin pendere ('to hang, weigh'); verified via English Wiktionary."),
    ("RC-057", "gen", "gen-", "产生；种类（拉丁 genus / gignere）", "Derived from Latin genus / gignere ('kind, birth, produce'); verified via English Wiktionary."),
    ("RC-066", "reg", "reg- / rect-", "规则；管辖（拉丁 regere）", "Derived from Latin regere ('to rule, guide straight'); verified via English Wiktionary."),
    ("RC-005", "cap", "cap- / cept- / cip-", "拿；取；抓（拉丁 capere）", "Derived from Latin capere ('to take, seize'); verified via English Wiktionary."),
    ("RC-012", "fin", "fin-", "终点；界限（拉丁 fīnis）", "Derived from Latin fīnis ('end, boundary'); verified via English Wiktionary."),
    ("RC-016", "ject", "ject-", "投掷（拉丁 iacere）", "Derived from Latin iacere ('to throw'); verified via English Wiktionary."),
    ("RC-032", "script", "scrib- / script-", "写（拉丁 scrībere）", "Derived from Latin scrībere ('to write'); verified via English Wiktionary."),
    ("RC-058", "grad", "grad- / gress-", "步；级（拉丁 gradus / gradī）", "Derived from Latin gradus / gradī ('step, walk'); verified via English Wiktionary."),
    ("RC-062", "sign", "sign-", "标记；符号（拉丁 signum）", "Derived from Latin signum ('mark, sign'); verified via English Wiktionary."),
    ("RC-064", "sens", "sens- / sent-", "感觉；感知（拉丁 sentīre）", "Derived from Latin sentīre ('to feel, perceive'); verified via English Wiktionary."),
    ("RC-118", "equ", "equ-", "相等（拉丁 aequus）", "Derived from Latin aequus ('equal, even'); verified via English Wiktionary."),
    ("RC-020", "mit", "mit- / miss-", "送；放（拉丁 mittere）", "Derived from Latin mittere ('to send'); verified via English Wiktionary."),
    ("RC-027", "port", "port-", "搬运；携带（拉丁 portāre，不含港口义）", "Derived from Latin portāre ('to carry'); verified via English Wiktionary."),
    ("RC-034", "struct", "struct-", "建造；结构（拉丁 struere）", "Derived from Latin struere ('to build'); verified via English Wiktionary."),
    ("RC-052", "press", "press-", "按压；压（拉丁 premere）", "Derived from Latin premere ('to press'); verified via English Wiktionary."),
    ("RC-084", "serv", "serv-", "守护；服侍（拉丁 servāre / servīre）", "Derived from Latin servāre ('to keep, guard') and servīre ('to serve'); verified via English Wiktionary."),
    ("RC-098", "mod", "mod-", "度量；方式（拉丁 modus）", "Derived from Latin modus ('measure, manner'); verified via English Wiktionary."),
    ("RC-109", "nat", "nat-", "出生（拉丁 nāscī / nātus）", "Derived from Latin nāscī, past participle nātus ('to be born'); verified via English Wiktionary."),
    ("RC-111", "sed", "sed- / sid- / sess-", "坐（拉丁 sedēre）", "Derived from Latin sedēre ('to sit'); verified via English Wiktionary."),
    ("RC-116", "pass", "pass-", "步；通过（拉丁 passus）", "Derived from Latin passus ('step, pace'); verified via English Wiktionary."),
    ("RC-127", "jur", "jur- / jud- / just-", "法律；审判（拉丁 iūs / iūris）", "Derived from Latin iūs, genitive iūris ('law, right'); verified via English Wiktionary."),
    ("RC-009", "duc", "duc- / duct-", "引导；拉（拉丁 dūcere）", "Derived from Latin dūcere ('to lead'); verified via English Wiktionary."),
    ("RC-037", "ten", "ten- / tain- / tin-", "持有；保持（拉丁 tenēre）", "Derived from Latin tenēre ('to hold, keep'); verified via English Wiktionary."),
    ("RC-039", "tract", "tract-", "拉；拖（拉丁 trahere）", "Derived from Latin trahere ('to pull, drag'); verified via English Wiktionary."),
    ("RC-053", "solv", "solv- / solut-", "松开；解决（拉丁 solvere）", "Derived from Latin solvere ('to loosen, release'); verified via English Wiktionary."),
    ("RC-072", "sequ", "sequ- / secut-", "跟随（拉丁 sequī）", "Derived from Latin sequī ('to follow'); verified via English Wiktionary."),
    ("RC-082", "pet", "pet-", "寻求（拉丁 petere）", "Derived from Latin petere ('to seek, aim at'); verified via English Wiktionary."),
    ("RC-088", "val", "val-", "强壮；有价值（拉丁 valēre）", "Derived from Latin valēre ('to be strong, be worth'); verified via English Wiktionary."),
    ("RC-099", "not", "not-", "知道；标记（拉丁 nōtus / nōscere）", "Derived from Latin nōtus / nōscere ('known, to know'); verified via English Wiktionary."),
    ("RC-106", "uni", "uni-", "一（拉丁 ūnus）", "Derived from Latin ūnus ('one'); verified via English Wiktionary."),
    ("RC-114", "quest", "quest- / quir-", "询问；寻求（拉丁 quaerere）", "Derived from Latin quaerere ('to ask, seek'); verified via English Wiktionary."),
    ("RC-117", "lev", "lev-", "举起；轻（拉丁 levāre / levis）", "Derived from Latin levāre ('to lift') / levis ('light'); verified via English Wiktionary."),
]

APPROVED_CORE_ROOTS = [
    {
        "id": rid,
        "lemma": lemma,
        "displayForm": display_form,
        "language": "Latin",
        "meaning": meaning,
        "originNote": note,
        "reviewStatus": "approved",
        "verificationStatus": "verified",
        "sourceIds": ["SRC-WIKTIONARY"],
    }
    for rid, lemma, display_form, meaning, note in RAW_ROOTS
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
        "packageId": "etyra-v0.1-core-batch2",
        "version": 1,
        "review": REVIEW_META,
        "sources": [CANONICAL_SOURCES[sid] for sid in sorted(used_source_ids)],
        "roots": APPROVED_CORE_ROOTS,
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

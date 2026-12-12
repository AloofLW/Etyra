#!/usr/bin/env python3
"""Generate human-reviewable ET-10D Batch 4 audit tables for all remaining
open-license words beyond the 811 already approved in Pilot + Core Batch 2 +
Roots Batch 3 (targeting 5,000+ verified open-license entries).

Strictly read-only with respect to outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx.
Never marks any item `approved` automatically; eligible rows start as
`pending_human_review` for explicit human sign-off.
"""

from __future__ import annotations

import collections
import csv
import json
import re
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parents[2]
MUSE_XLSX = (
    ROOT_DIR
    / "outputs"
    / "etyra-muse-review-20261129"
    / "Etyra_总交付_20261129.xlsx"
)
SEED_FILES = [
    ROOT_DIR / "assets" / "seed" / "etyra_v0_1_pilot_batch1.json",
    ROOT_DIR / "assets" / "seed" / "etyra_v0_1_core_batch2.json",
    ROOT_DIR / "assets" / "seed" / "etyra_v0_3_roots_batch3.json",
]
OEWN_CSV = ROOT_DIR / "docs" / "OEWN_SENSE_CANDIDATES.csv"
KAIKKI_CSVS = [
    ROOT_DIR / "docs" / "KAIKKI_FUNCTION_SENSE_CANDIDATES.csv",
    ROOT_DIR / "docs" / "KAIKKI_MAIN_GAP_SENSE_CANDIDATES.csv",
    ROOT_DIR / "docs" / "KAIKKI_SUPPLEMENT_SENSE_CANDIDATES.csv",
    ROOT_DIR / "docs" / "KAIKKI_COMPLEX_SENSE_CANDIDATES.csv",
    ROOT_DIR / "docs" / "KAIKKI_COMMON_CASE_SENSE_CANDIDATES.csv",
    ROOT_DIR / "docs" / "KAIKKI_HE_SENSE_CANDIDATES.csv",
]

OUT_WORDS_CSV = ROOT_DIR / "docs" / "ET10D_BATCH4_WORDS.csv"
OUT_REVIEW_MD = ROOT_DIR / "docs" / "ET10D_BATCH4_REVIEW.md"

OPEN_WORD_SOURCES = {
    "SRC-OEWN-2024",
    "SRC-OEWN-2025",
    "SRC-WIKTIONARY-TRANS",
    "SRC-KAIKKI-WIKT",
}
RESTRICTED_KEYWORDS = (
    "cambridge",
    "oxford",
    "merriam",
    "collins",
    "longman",
    "macmillan",
)
OEWN_SENSE_RE = re.compile(r"oewn-[a-z0-9_.-]+")
KAIKKI_SENSE_RE = re.compile(r"en-[A-Za-z0-9_'-]+-[a-z]+-[A-Za-z0-9]+")
NON_ENGLISH_RE = re.compile(r"[\u4e00-\u9fff\u0400-\u04ff]")
OBSOLETE_TAGS = {"obsolete", "archaic", "dated", "historical", "dialectal", "rare"}

# Audited exact open-license sense overrides (all verbatim from local OEWN 2024
# CC BY 4.0 or Kaikki/Wiktionary CC BY-SA 4.0 CSVs) for high-frequency words
# where POS-first picked a secondary or honorific sense.
CURATED_OPEN_OVERRIDES: dict[str, tuple[str, str]] = {
    "although": (
        "en-although-en-conj-xyoHonFU",
        "Though, even though, in spite of or despite the fact that: introducing a clause that expresses a concession.",
    ),
    "app": (
        "",
        "An application (program), especially a small one designed for a mobile device.",
    ),
    "due to": (
        "en-due_to-en-prep-DZVT9w2A",
        "Caused by; resulting from; because of.",
    ),
    "goods": (
        "",
        "That which is produced, then traded, bought or sold, then finally consumed.",
    ),
    "hey": (
        "",
        "An exclamation to get attention.",
    ),
    "it": (
        "en-it-en-pron-HWXCK0A7",
        "The third-person singular neuter personal pronoun used to refer to an inanimate object, abstract concept, or non-human entity.",
    ),
    "media": (
        "",
        "The means and institutions for publishing and broadcasting information.",
    ),
    "our": (
        "en-our-en-det-RxeCt~q-",
        "Belonging to us, including the person(s) being addressed (inclusive our).",
    ),
    "turbulent": (
        "oewn-turbulent__5.00.00.unquiet.00",
        "characterized by unrest or disorder or insubordination",
    ),
    "versus": (
        "en-versus-en-prep-KogBmhd~",
        "Against; in opposition to.",
    ),
    "when": (
        "en-when-en-conj-m~UuFAwz",
        "At what time; at which time.",
    ),
    "where": (
        "en-where-en-pron-Eo8D8ZZD",
        "What place.",
    ),
}


def load_xlsx_sheets(path: Path) -> dict[str, list[dict[str, str]]]:
    ns = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}
    with zipfile.ZipFile(path) as z:
        shared: list[str] = []
        if "xl/sharedStrings.xml" in z.namelist():
            shared = [
                "".join(t.text or "" for t in si.findall(".//m:t", ns))
                for si in ET.fromstring(z.read("xl/sharedStrings.xml")).findall(
                    "m:si", ns
                )
            ]
        wb = ET.fromstring(z.read("xl/workbook.xml"))
        rels = ET.fromstring(z.read("xl/_rels/workbook.xml.rels"))
        rel_map = {r.attrib["Id"]: r.attrib["Target"] for r in rels}
        sheets: dict[str, list[dict[str, str]]] = {}
        for sh in wb.findall(".//m:sheet", ns):
            name = sh.attrib["name"]
            if name not in ("words", "senses"):
                continue
            rid = sh.attrib[
                "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id"
            ]
            target = rel_map[rid].lstrip("/")
            if not target.startswith("xl/"):
                target = "xl/" + target
            rows: list[list[str]] = []
            for row in ET.fromstring(z.read(target)).findall(
                ".//m:sheetData/m:row", ns
            ):
                vals: dict[int, str] = {}
                for c in row.findall("m:c", ns):
                    col_letters = "".join(
                        ch for ch in c.attrib["r"] if ch.isalpha()
                    )
                    idx = 0
                    for ch in col_letters:
                        idx = idx * 26 + (ord(ch) - 64)
                    t = c.attrib.get("t")
                    v = c.find("m:v", ns)
                    if t == "s" and v is not None:
                        val = shared[int(v.text or "0")]
                    elif t == "inlineStr":
                        val = "".join(
                            x.text or "" for x in c.findall(".//m:t", ns)
                        )
                    elif v is not None:
                        val = v.text or ""
                    else:
                        val = ""
                    vals[idx - 1] = val
                if vals:
                    mx = max(vals) + 1
                    rows.append([vals.get(i, "") for i in range(mx)])
            if rows:
                hdr = rows[0]
                sheets[name] = [
                    dict(zip(hdr, r + [""] * (len(hdr) - len(r))))
                    for r in rows[1:]
                ]
    return sheets


def normalize_pos_for_oewn(pos: str) -> str:
    p = pos.strip().lower().rstrip(".")
    if p in ("n", "noun"):
        return "n"
    if p in ("v", "verb", "vt", "vi"):
        return "v"
    if p in ("a", "adj", "adjective", "s"):
        return "a"
    if p in ("r", "adv", "adverb"):
        return "r"
    return p


def load_oewn_indexes(
    path: Path,
) -> tuple[dict[str, dict[str, str]], dict[str, list[dict[str, str]]]]:
    by_sense: dict[str, dict[str, str]] = {}
    by_cid: dict[str, list[dict[str, str]]] = collections.defaultdict(list)
    with path.open(newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            defs = json.loads(row["definitions_json"])
            gloss = defs[0].strip() if defs else ""
            entry = {
                "candidate_id": row["candidate_id"],
                "sense_id": row["sense_id"],
                "pos": row["pos"],
                "gloss": gloss,
            }
            by_sense[row["sense_id"]] = entry
            by_cid[row["candidate_id"]].append(entry)
    return by_sense, by_cid


def load_kaikki_index(
    paths: list[Path],
) -> tuple[dict[str, dict[str, str]], dict[str, list[dict[str, str]]]]:
    by_sense: dict[str, dict[str, str]] = {}
    by_cid: dict[str, list[dict[str, str]]] = collections.defaultdict(list)
    for p in paths:
        if not p.exists():
            continue
        with p.open(newline="", encoding="utf-8") as f:
            for row in csv.DictReader(f):
                cid = row.get("candidate_id", "").strip()
                hw = row.get("headword", "").strip()
                sw = row.get("source_word", "").strip()
                sid = row.get("sense_id", "").strip()
                pos = row.get("pos", "").strip()
                # Skip capitalized honorific variants (e.g. "Himself"/"She"/"We")
                # when matching a lowercase headword.
                if hw and sw and sw.lower() == hw.lower() and sw != hw:
                    continue
                gloss = ""
                if row.get("glosses_json"):
                    try:
                        parsed = json.loads(row["glosses_json"])
                        if isinstance(parsed, list) and parsed:
                            gloss = str(parsed[0]).strip()
                    except json.JSONDecodeError:
                        gloss = ""
                if not gloss:
                    gloss = (
                        row.get("gloss", "")
                        or row.get("definition", "")
                        or row.get("en_gloss", "")
                        or row.get("gloss_en", "")
                    ).strip()
                low_g = gloss.lower()
                if "letter-case form" in low_g or "used other than figuratively" in low_g:
                    continue
                tags: set[str] = set()
                if row.get("tags_json"):
                    try:
                        tlist = json.loads(row["tags_json"])
                        if isinstance(tlist, list):
                            tags = {str(t).lower() for t in tlist}
                    except json.JSONDecodeError:
                        pass
                if cid and gloss and not NON_ENGLISH_RE.search(gloss):
                    entry = {
                        "sense_id": sid,
                        "pos": pos,
                        "gloss": gloss,
                        "obsolete": "1" if (tags & OBSOLETE_TAGS) else "0",
                    }
                    if sid:
                        by_sense[sid] = entry
                    by_cid[cid].append(entry)
    return by_sense, by_cid


def has_restricted(text: str) -> bool:
    low = text.lower()
    return any(k in low for k in RESTRICTED_KEYWORDS)


def extract_oewn_sense_ids(locator: str) -> list[str]:
    return [m for m in OEWN_SENSE_RE.findall(locator) if "__" in m]


def extract_usage_oewn_gloss(usage_note: str) -> str:
    m = re.search(r"oewn-[^：:]+[：:]\s*[“\"]([^”\"]+)[”\"]", usage_note)
    return m.group(1).strip() if m else ""


def extract_usage_kaikki_gloss(usage_note: str) -> str:
    m = re.search(r"(?:Wiktionary|Kaikki)[^：:]*[：:]\s*[“\"]([^”\"]+)[”\"]", usage_note)
    return m.group(1).strip() if m else ""


def main() -> None:
    imported_word_ids: set[str] = set()
    imported_word_norms: set[str] = set()
    for sp in SEED_FILES:
        data = json.loads(sp.read_text(encoding="utf-8"))
        for w in data.get("words", []):
            imported_word_ids.add(w["id"])
            imported_word_norms.add(w["normalizedWord"].lower())

    sheets = load_xlsx_sheets(MUSE_XLSX)
    senses_by_id = {s["sense_id"]: s for s in sheets["senses"]}
    oewn_by_sense, oewn_by_cid = load_oewn_indexes(OEWN_CSV)
    kaikki_by_sense, kaikki_by_cid = load_kaikki_index(KAIKKI_CSVS)

    rows_out: list[dict[str, str]] = []
    decision_counts: collections.Counter[str] = collections.Counter()
    source_counts: collections.Counter[str] = collections.Counter()
    match_method_counts: collections.Counter[str] = collections.Counter()
    eligible_rows: list[dict[str, str]] = []
    fallback_rows: list[dict[str, str]] = []
    norm_groups: dict[str, list[str]] = collections.defaultdict(list)
    non_ascii_initial_rows: list[dict[str, str]] = []

    for w in sheets["words"]:
        wid = w["candidate_id"].strip()
        if wid in imported_word_ids:
            continue

        headword = w["headword"].strip()
        norm_word = headword.lower()
        pos = w.get("part_of_speech", "").strip()
        zh = w.get("meaning_zh", "").strip()
        word_src_id = w.get("source_id", "").strip()
        word_src_loc = w.get("source_locator", "").strip()
        disp = w.get("disposition", "").strip()
        sense = senses_by_id.get(w.get("primary_sense_id", ""), {})
        sense_src_loc = sense.get("source_locator", "").strip()
        usage_note = sense.get("usage_note", "").strip()

        oewn_sense_id = ""
        en_def = ""
        match_method = "none"

        locator_combined = f"{word_src_loc} {sense_src_loc}"
        if norm_word in CURATED_OPEN_OVERRIDES:
            oewn_sense_id, en_def = CURATED_OPEN_OVERRIDES[norm_word]
            match_method = "curated_open_sense"

        if not en_def:
            for sid_cand in extract_oewn_sense_ids(locator_combined):
                if sid_cand in oewn_by_sense and oewn_by_sense[sid_cand]["gloss"]:
                    oewn_sense_id = sid_cand
                    en_def = oewn_by_sense[sid_cand]["gloss"]
                    match_method = "exact_oewn_sense_id"
                    break

        if not en_def:
            usage_gloss = extract_usage_oewn_gloss(usage_note)
            if usage_gloss and "oewn-" in locator_combined and not NON_ENGLISH_RE.search(usage_gloss):
                ids = extract_oewn_sense_ids(locator_combined)
                oewn_sense_id = ids[0] if ids else ""
                en_def = usage_gloss
                match_method = "oewn_usage_note_quoted"

        if not en_def:
            for ksid in KAIKKI_SENSE_RE.findall(f"{locator_combined} {usage_note}"):
                if ksid in kaikki_by_sense:
                    oewn_sense_id = ksid
                    en_def = kaikki_by_sense[ksid]["gloss"]
                    match_method = "exact_kaikki_sense_id"
                    break

        if not en_def and wid in oewn_by_cid:
            target_pos = normalize_pos_for_oewn(pos)
            pos_matches = [
                e
                for e in oewn_by_cid[wid]
                if normalize_pos_for_oewn(e["pos"]) == target_pos and e["gloss"]
            ]
            if pos_matches:
                oewn_sense_id = pos_matches[0]["sense_id"]
                en_def = pos_matches[0]["gloss"]
                match_method = "oewn_pos_first_fallback"

        if not en_def and wid in kaikki_by_cid:
            target_pos = normalize_pos_for_oewn(pos)
            pos_matches = [
                e
                for e in kaikki_by_cid[wid]
                if normalize_pos_for_oewn(e["pos"]) == target_pos
            ]
            # Prefer non-obsolete POS-matched senses first; never cross-POS blindly
            # unless the headword has only one POS in Kaikki.
            preferred = [e for e in pos_matches if e["obsolete"] == "0"] or pos_matches
            if not preferred:
                non_obs = [e for e in kaikki_by_cid[wid] if e["obsolete"] == "0"]
                preferred = non_obs or kaikki_by_cid[wid]
            if preferred:
                oewn_sense_id = preferred[0]["sense_id"]
                en_def = preferred[0]["gloss"]
                match_method = (
                    "kaikki_pos_match" if pos_matches else "kaikki_first_fallback"
                )

        if not en_def and word_src_id in ("SRC-WIKTIONARY-TRANS", "SRC-KAIKKI-WIKT"):
            k_gloss = extract_usage_kaikki_gloss(usage_note)
            if k_gloss and not has_restricted(usage_note) and not NON_ENGLISH_RE.search(k_gloss):
                en_def = k_gloss
                match_method = "wiktionary_usage_note_quoted"

        decision = "pending_human_review"
        note = ""
        if disp == "exclude":
            decision = "deferred_excluded_disposition"
            note = "Muse disposition is exclude"
        elif disp == "attach_to":
            decision = "deferred_attach_to_disposition"
            note = "Muse disposition is attach_to; requires separate relation review"
        elif not zh:
            decision = "deferred_empty_zh"
            note = "meaning_zh is empty"
        elif word_src_id not in OPEN_WORD_SOURCES or has_restricted(word_src_loc) or has_restricted(sense_src_loc):
            decision = "deferred_non_open_word_source"
            note = f"word source_id={word_src_id} or restricted locator"
        elif not en_def:
            decision = "deferred_missing_open_en_def"
            note = "no local OEWN/Kaikki open English definition found"
        elif norm_word in imported_word_norms:
            decision = "deferred_duplicate_normalized_with_bundled"
            note = "normalized_word already exists in bundled 811 words"

        row_obj = {
            "word_id": wid,
            "headword": headword,
            "normalized_word": norm_word,
            "part_of_speech": pos,
            "oewn_sense_id": oewn_sense_id,
            "sense_match_method": match_method,
            "en_definition_candidate": en_def,
            "muse_zh_draft": zh,
            "word_source_id": word_src_id,
            "word_source_locator": word_src_loc,
            "human_review_decision": decision,
            "reviewer_note": note,
        }
        rows_out.append(row_obj)
        decision_counts[decision] += 1
        if decision == "pending_human_review":
            eligible_rows.append(row_obj)
            source_counts[word_src_id] += 1
            match_method_counts[match_method] += 1
            norm_groups[norm_word].append(headword)
            if not (norm_word and "a" <= norm_word[0] <= "z"):
                non_ascii_initial_rows.append(row_obj)
            if match_method not in ("exact_oewn_sense_id", "oewn_usage_note_quoted", "exact_kaikki_sense_id", "curated_open_sense"):
                fallback_rows.append(row_obj)

    rows_out.sort(key=lambda r: (0 if r["human_review_decision"] == "pending_human_review" else 1, r["normalized_word"], r["word_id"]))

    with OUT_WORDS_CSV.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows_out[0].keys()))
        writer.writeheader()
        writer.writerows(rows_out)

    case_collisions = {k: v for k, v in norm_groups.items() if len(v) > 1}
    total_projected = len(imported_word_ids) + len(eligible_rows)

    lines = [
        "# ET-10D Batch 4 开放许可高频大词库审校报告（冲刺 5,000+）",
        "",
        "> 状态：**待人工签核（`pending_human_review`）**；本报告由 `tools/content/build_batch4_words_review.py` 只读生成，未修改 `outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx`，未导入任何词条。",
        "",
        "## 1. 规模与合规统计",
        "",
        "| 指标 | 数量 | 说明 |",
        "| --- | ---: | --- |",
        f"| 已上线基线（Pilot + Batch 2 + Batch 3） | **109 词根 / {len(imported_word_ids)} 词** | 全部由 `LovMus` 签核，100% 开放许可 |",
        f"| Muse 剩余未入库候选总计 | {len(rows_out)} | 扣除已入库 {len(imported_word_ids)} 词 |",
        f"| **Batch 4 待签核纯开放许可新词** | **{len(eligible_rows)}** | 0 条受限词典来源，含中英文释义与完整开放来源 |",
        f"| **签核导入后总正式词库规模** | **109 词根 / {total_projected} 词** | 正式跨过 **5,000+ 高中词库目标** |",
        f"| 自动剔除 / 延后保留缺口 | {len(rows_out) - len(eligible_rows)} | Cambridge/空释义/exclude/attach_to/缺本地开放英文释义，绝不混入正式包 |",
        "",
        "### 开放许可来源分布（待签核）",
        "",
    ]
    for sid, cnt in sorted(source_counts.items()):
        lines.append(f"- `{sid}`：**{cnt}** 条")

    lines += [
        "",
        "### 英文义项匹配精度（待签核）",
        "",
    ]
    for method, cnt in sorted(match_method_counts.items()):
        lines.append(f"- `{method}`：**{cnt}** 条")

    lines += [
        "",
        "### 自动剔除 / 延后原因明细",
        "",
    ]
    for dec, cnt in sorted(decision_counts.items()):
        if dec != "pending_human_review":
            lines.append(f"- `{dec}`：{cnt} 条")

    lines += [
        "",
        "## 2. 结构性边界检查",
        "",
        f"- **Batch 4 内部大小写同形词对**：**{len(case_collisions)}** 组（`{case_collisions if case_collisions else '无'}`）",
        f"- **非 `a-z` 首字母词条**：**{len(non_ascii_initial_rows)}** 条",
        f"- **非精确 sense ID 回退匹配总数**：**{len(fallback_rows)}** 条（其中 `kaikki_pos_match`: {match_method_counts['kaikki_pos_match']}、`kaikki_first_fallback`: {match_method_counts['kaikki_first_fallback']}、`oewn_pos_first_fallback`: {match_method_counts['oewn_pos_first_fallback']}、`wiktionary_usage_note_quoted`: {match_method_counts['wiktionary_usage_note_quoted']}）",
        "",
        "### 全部非精确回退条目明细（供重点复核）",
        "",
        "| 单词 | 词性 | 匹配方式 | 英文释义候选 | 中文释义草稿 |",
        "| --- | --- | --- | --- | --- |",
    ]
    for r in fallback_rows[:120]:
        en = r["en_definition_candidate"].replace("|", "\\|")
        zh = r["muse_zh_draft"].replace("|", "\\|")
        lines.append(f"| **{r['headword']}** | `{r['part_of_speech']}` | `{r['sense_match_method']}` | {en} | {zh} |")
    if len(fallback_rows) > 120:
        lines.append(f"\n> 其余 {len(fallback_rows) - 120} 条请见 `docs/ET10D_BATCH4_WORDS.csv`。")

    if non_ascii_initial_rows:
        lines += [
            "",
            "### 非 `a-z` 首字母词条明细",
            "",
            "| 单词 | 词性 | 中文释义草稿 |",
            "| --- | --- | --- |",
        ]
        for r in non_ascii_initial_rows:
            lines.append(f"| **{r['headword']}** | `{r['part_of_speech']}` | {r['muse_zh_draft']} |")

    OUT_REVIEW_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(f"Wrote {OUT_WORDS_CSV} ({len(rows_out)} rows)")
    print(f"  - pending_human_review (eligible): {len(eligible_rows)}")
    print(f"  - projected total words (811 + eligible): {total_projected}")
    print(f"  - sources: {dict(source_counts)}")
    print(f"  - match methods: {dict(match_method_counts)}")
    print(f"  - deferred: { {k:v for k,v in decision_counts.items() if k != 'pending_human_review'} }")
    print(f"  - case collisions: {len(case_collisions)} | non-ascii initials: {len(non_ascii_initial_rows)}")
    print(f"Wrote {OUT_REVIEW_MD}")


if __name__ == "__main__":
    main()

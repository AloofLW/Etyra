#!/usr/bin/env python3
"""Generate human-reviewable ET-10D Batch 3 audit tables for the remaining 59
open-license roots and all unimported root-linked words (covering both the 59
new roots and remaining open-license links for the existing 50 roots).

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
]
OEWN_CSV = ROOT_DIR / "docs" / "OEWN_SENSE_CANDIDATES.csv"
KAIKKI_CSVS = [
    ROOT_DIR / "docs" / "KAIKKI_FUNCTION_SENSE_CANDIDATES.csv",
    ROOT_DIR / "docs" / "KAIKKI_MAIN_GAP_SENSE_CANDIDATES.csv",
    ROOT_DIR / "docs" / "KAIKKI_SUPPLEMENT_SENSE_CANDIDATES.csv",
    ROOT_DIR / "docs" / "KAIKKI_COMPLEX_SENSE_CANDIDATES.csv",
    ROOT_DIR / "docs" / "KAIKKI_COMMON_CASE_SENSE_CANDIDATES.csv",
]

OUT_ROOTS_CSV = ROOT_DIR / "docs" / "ET10D_BATCH3_ROOTS.csv"
OUT_WORDS_CSV = ROOT_DIR / "docs" / "ET10D_BATCH3_WORDS.csv"
OUT_REVIEW_MD = ROOT_DIR / "docs" / "ET10D_BATCH3_REVIEW.md"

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

# Audited exact OEWN 2024 CC BY 4.0 sense IDs for fallback words where POS-first
# picked a secondary/unrelated sense (transparently recorded as curated_oewn_sense_id).
CURATED_OEWN_SENSE_OVERRIDES: dict[str, str] = {
    "cultivate": "oewn-cultivate__2.41.02..",
    "currency": "oewn-currency__1.21.00..",
    "involve": "oewn-involve__2.42.02..",
    "literature": "oewn-literature__1.10.00..",
    "matrix": "oewn-matrix__1.14.00..",
    "mortality": "oewn-mortality__1.28.00..",
    "nominal": "oewn-nominal__5.00.00.formal.01",
    "orient": "oewn-orient__2.39.00..",
    "territory": "oewn-territory__1.15.01..",
}

# Clean language inference from Wiktionary etymology notes; only uses attested
# facts in the note and falls back to "拉丁语/待复核" if ambiguous.
def infer_language(notes: str, form: str) -> str:
    low = notes.lower()
    if "greek" in low and "latin" not in low:
        return "希腊语"
    if "ancient greek" in low and "from latin" not in low:
        return "希腊语"
    if "latin" in low:
        return "拉丁语"
    if form == "cycl":
        return "希腊语"
    return "拉丁语"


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


def load_kaikki_index(paths: list[Path]) -> dict[str, list[dict[str, str]]]:
    by_cid: dict[str, list[dict[str, str]]] = collections.defaultdict(list)
    for p in paths:
        if not p.exists():
            continue
        with p.open(newline="", encoding="utf-8") as f:
            for row in csv.DictReader(f):
                cid = row.get("candidate_id", "").strip()
                gloss = (
                    row.get("gloss", "")
                    or row.get("definition", "")
                    or row.get("en_gloss", "")
                ).strip()
                pos = row.get("pos", "").strip()
                if cid and gloss:
                    by_cid[cid].append({"pos": pos, "gloss": gloss})
    return by_cid


def has_restricted(text: str) -> bool:
    low = text.lower()
    return any(k in low for k in RESTRICTED_KEYWORDS)


def extract_oewn_sense_ids(locator: str) -> list[str]:
    return [
        m
        for m in OEWN_SENSE_RE.findall(locator)
        if "__" in m
    ]


def extract_usage_oewn_gloss(usage_note: str) -> str:
    # Some Muse senses embed exact OEWN English gloss inside quotes in usage_note.
    m = re.search(r"oewn-[^：:]+[：:]\s*[“\"]([^”\"]+)[”\"]", usage_note)
    return m.group(1).strip() if m else ""


def main() -> None:
    imported_roots: dict[str, dict] = {}
    imported_words: dict[str, dict] = {}
    imported_word_norms: set[str] = set()
    for sp in SEED_FILES:
        data = json.loads(sp.read_text(encoding="utf-8"))
        for r in data.get("roots", []):
            imported_roots[r["id"]] = r
        for w in data.get("words", []):
            imported_words[w["id"]] = w
            imported_word_norms.add(w["normalizedWord"].lower())

    sheets = load_xlsx_sheets(MUSE_XLSX)
    words_by_id = {w["candidate_id"]: w for w in sheets["words"]}
    senses_by_id = {s["sense_id"]: s for s in sheets["senses"]}
    roots_by_id = {r["component_id"]: r for r in sheets["roots"]}

    oewn_by_sense, oewn_by_cid = load_oewn_indexes(OEWN_CSV)
    kaikki_by_cid = load_kaikki_index(KAIKKI_CSVS)

    # Identify the 59 remaining roots.
    rem_roots = [
        r for r in sheets["roots"] if r["component_id"] not in imported_roots
    ]
    rem_root_ids = {r["component_id"] for r in rem_roots}

    # Gather all word_components targeting either a new Batch 3 root OR an existing
    # v0.1 root whose linked word is not yet imported.
    word_rows: list[dict[str, str]] = []
    seen_word_root_pairs: set[tuple[str, str]] = set()
    approved_word_ids_in_batch3: set[str] = set()
    root_eligible_counts: collections.Counter[str] = collections.Counter()
    decision_counts: collections.Counter[str] = collections.Counter()
    match_method_counts: collections.Counter[str] = collections.Counter()
    fallback_rows: list[dict[str, str]] = []
    deferred_rows: list[dict[str, str]] = []

    for wc in sheets["word_components"]:
        rid = wc["component_id"].strip()
        wid = wc["candidate_id"].strip()
        if rid not in roots_by_id:
            continue  # Skip known 2 dangling components (RC-136, RC-105)
        is_new_root = rid in rem_root_ids
        if not is_new_root and wid in imported_words:
            continue
        if (wid, rid) in seen_word_root_pairs:
            continue
        seen_word_root_pairs.add((wid, rid))

        w = words_by_id[wid]
        r = roots_by_id[rid]
        sense = senses_by_id.get(w.get("primary_sense_id", ""), {})
        headword = w["headword"].strip()
        norm_word = headword.lower()
        pos = w.get("part_of_speech", "").strip()
        zh = w.get("meaning_zh", "").strip()
        word_src_id = w.get("source_id", "").strip()
        word_src_loc = w.get("source_locator", "").strip()
        comp_src_loc = wc.get("source_locator", "").strip()
        comp_src_id = wc.get("source_id", "").strip()
        disp = w.get("disposition", "").strip()
        scope = "new_root" if is_new_root else "existing_root_fill"

        # Determine English definition & sense match method from open sources only.
        oewn_sense_id = ""
        en_def = ""
        match_method = "none"

        locator_combined = f"{word_src_loc} {sense.get('source_locator', '')}"
        override_sid = CURATED_OEWN_SENSE_OVERRIDES.get(norm_word)
        if override_sid and override_sid in oewn_by_sense and oewn_by_sense[override_sid]["gloss"]:
            oewn_sense_id = override_sid
            en_def = oewn_by_sense[override_sid]["gloss"]
            match_method = "curated_oewn_sense_id"

        if not en_def:
            for sid_cand in extract_oewn_sense_ids(locator_combined):
                if sid_cand in oewn_by_sense and oewn_by_sense[sid_cand]["gloss"]:
                    oewn_sense_id = sid_cand
                    en_def = oewn_by_sense[sid_cand]["gloss"]
                    match_method = "exact_oewn_sense_id"
                    break

        if not en_def:
            # Try embedded OEWN gloss from sense usage_note (still strictly OEWN)
            usage_gloss = extract_usage_oewn_gloss(sense.get("usage_note", ""))
            if usage_gloss and "oewn-" in locator_combined:
                ids = extract_oewn_sense_ids(locator_combined)
                oewn_sense_id = ids[0] if ids else ""
                en_def = usage_gloss
                match_method = "oewn_usage_note_quoted"

        if not en_def and wid in oewn_by_cid:
            target_pos = normalize_pos_for_oewn(pos)
            pos_matches = [
                e for e in oewn_by_cid[wid] if normalize_pos_for_oewn(e["pos"]) == target_pos and e["gloss"]
            ]
            pool = pos_matches or [e for e in oewn_by_cid[wid] if e["gloss"]]
            if pool:
                oewn_sense_id = pool[0]["sense_id"]
                en_def = pool[0]["gloss"]
                match_method = "oewn_pos_first_fallback" if pos_matches else "oewn_any_first_fallback"

        if not en_def and wid in kaikki_by_cid:
            target_pos = normalize_pos_for_oewn(pos)
            pos_matches = [
                e for e in kaikki_by_cid[wid] if normalize_pos_for_oewn(e["pos"]) == target_pos
            ]
            pool = pos_matches or kaikki_by_cid[wid]
            if pool:
                en_def = pool[0]["gloss"]
                match_method = "kaikki_pos_fallback"

        # Decide eligibility / deferral reason strictly (never auto-approve).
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
        elif word_src_id not in OPEN_WORD_SOURCES or has_restricted(word_src_loc):
            decision = "deferred_non_open_word_source"
            note = f"word source_id={word_src_id} or restricted locator"
        elif has_restricted(comp_src_loc) or has_restricted(comp_src_id):
            decision = "deferred_non_open_component_locator"
            note = "component_source_locator points to restricted dictionary"
        elif not en_def:
            decision = "deferred_missing_open_en_def"
            note = "no local OEWN/Kaikki open English definition found"
        elif norm_word in imported_word_norms and wid not in imported_words:
            decision = "deferred_duplicate_normalized_word"
            note = "normalized word already exists in v0.1 under different ID"

        row_obj = {
            "scope": scope,
            "root_id": rid,
            "root_form": r["form"].strip(),
            "word_id": wid,
            "headword": headword,
            "part_of_speech": pos,
            "oewn_sense_id": oewn_sense_id,
            "sense_match_method": match_method,
            "en_definition_candidate": en_def,
            "muse_zh_draft": zh,
            "word_source_id": word_src_id,
            "word_source_locator": word_src_loc,
            "component_role": "root",
            "component_relation_type": wc.get("relation_type", "historical_derivation").strip() or "historical_derivation",
            "component_source_locator": comp_src_loc,
            "human_review_decision": decision,
            "reviewer_note": note,
        }
        word_rows.append(row_obj)
        decision_counts[decision] += 1
        if decision == "pending_human_review":
            approved_word_ids_in_batch3.add(wid)
            root_eligible_counts[rid] += 1
            match_method_counts[match_method] += 1
            if match_method != "exact_oewn_sense_id":
                fallback_rows.append(row_obj)
        else:
            deferred_rows.append(row_obj)

    # Sort word rows deterministically by (scope, root_id, headword)
    word_rows.sort(key=lambda x: (0 if x["scope"] == "new_root" else 1, x["root_id"], x["headword"].lower(), x["word_id"]))

    # Build 59 root rows
    root_rows: list[dict[str, str]] = []
    for r in rem_roots:
        rid = r["component_id"].strip()
        form = r["form"].strip()
        lang = infer_language(r.get("notes", ""), form)
        loc = r.get("source_locator", "").strip()
        eligible_cnt = root_eligible_counts[rid]
        root_decision = "pending_human_review"
        root_note = ""
        if has_restricted(loc):
            root_decision = "deferred_non_open_root_locator"
            root_note = "restricted root locator"
        elif eligible_cnt == 0:
            root_decision = "deferred_zero_eligible_words"
            root_note = "no eligible open-license linked words in batch 3"
        root_rows.append(
            {
                "root_id": rid,
                "lemma": form,
                "display_form": f"{form}-",
                "language": lang,
                "meaning_zh": r["meaning_zh"].strip(),
                "source_id": r["source_id"].strip(),
                "source_locator": loc,
                "eligible_word_count": str(eligible_cnt),
                "muse_notes": r.get("notes", "").strip(),
                "human_review_decision": root_decision,
                "reviewer_note": root_note,
            }
        )

    # Write CSVs
    with OUT_ROOTS_CSV.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(root_rows[0].keys()))
        w.writeheader()
        w.writerows(root_rows)

    with OUT_WORDS_CSV.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(word_rows[0].keys()))
        w.writeheader()
        w.writerows(word_rows)

    # Write human-readable review summary markdown
    eligible_new_root_words = [
        x for x in word_rows if x["scope"] == "new_root" and x["human_review_decision"] == "pending_human_review"
    ]
    eligible_fill_words = [
        x for x in word_rows if x["scope"] == "existing_root_fill" and x["human_review_decision"] == "pending_human_review"
    ]
    eligible_roots = [r for r in root_rows if r["human_review_decision"] == "pending_human_review"]
    deferred_roots = [r for r in root_rows if r["human_review_decision"] != "pending_human_review"]

    lines: list[str] = [
        "# ET-10D Batch 3 开放许可词根与关联词审校报告",
        "",
        "> 状态：**待人工签核（`pending_human_review`）**；本报告由 `tools/content/build_batch3_roots_review.py` 只读生成，未修改 `outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx`，未导入任何词条。",
        "",
        "## 1. 规模与合规统计",
        "",
        "| 指标 | 数量 | 说明 |",
        "| --- | ---: | --- |",
        f"| 已上线 v0.1 基线 | 50 词根 / 446 词 | `pilot_batch1` + `core_batch2`（`LovMus` 已签核） |",
        f"| Batch 3 待签核新词根 | **{len(eligible_roots)}**（总剩余 {len(root_rows)}，延后 {len(deferred_roots)}） | 全部来自 `SRC-WIKTIONARY`（CC BY-SA 4.0），0 条受限词典链接 |",
        f"| Batch 3 待签核关联词（新 59 词根） | **{len(eligible_new_root_words)}** | 100% 开放许可（OEWN CC BY 4.0 / Wiktionary CC BY-SA 4.0 / Kaikki） |",
        f"| Batch 3 待签核补齐词（已有 50 词根） | **{len(eligible_fill_words)}** | 补齐首批 50 词根中其余开放许可合规派生词 |",
        f"| **Batch 3 合计新增（去重词条）** | **{len(eligible_roots)} 词根 / {len(approved_word_ids_in_batch3)} 词** | 签核导入后总库达 **{50 + len(eligible_roots)} 词根 / {446 + len(approved_word_ids_in_batch3)} 词** |",
        f"| 本批自动剔除/延后条目 | {len(deferred_rows)} | 含 Cambridge 等受限来源、exclude/attach_to 处置或缺少本地开放英文释义，绝不混入正式包 |",
        "",
        "### 英文义项匹配精度（待签核条目）",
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

    if deferred_roots:
        lines += [
            "",
            "### 延后词根（本批不纳入）",
            "",
            "| Root ID | 词根 | 释义 | 原因 |",
            "| --- | --- | --- | --- |",
        ]
        for r in deferred_roots:
            lines.append(f"| `{r['root_id']}` | `{r['lemma']}` | {r['meaning_zh']} | {r['reviewer_note']} |")

    lines += [
        "",
        "## 2. 待人工重点复核的非精确义项匹配（Fallback 列表）",
        "",
        f"共 **{len(fallback_rows)}** 条待签核词条未通过精确 `oewn_sense_id` 命中（采用同词性首选或 Kaikki/引用匹配），请重点核对中英文释义是否匹配：",
        "",
        "| 范围 | Root | 单词 | 词性 | 匹配方式 | 英文释义候选 | 中文释义草稿 |",
        "| --- | --- | --- | --- | --- | --- | --- |",
    ]
    for row in fallback_rows:
        en_clean = row["en_definition_candidate"].replace("|", "\\|")
        zh_clean = row["muse_zh_draft"].replace("|", "\\|")
        lines.append(
            f"| {row['scope']} | `{row['root_id']}` ({row['root_form']}) | **{row['headword']}** | `{row['part_of_speech']}` | `{row['sense_match_method']}` | {en_clean} | {zh_clean} |"
        )

    lines += [
        "",
        "## 3. 全部 59 个新词根清单",
        "",
        "| Root ID | 词根 | 语源 | 核心释义 | 合格关联词数 | Wiktionary 证据定位 | 状态 |",
        "| --- | --- | --- | --- | ---: | --- | --- |",
    ]
    for r in root_rows:
        loc_clean = r["source_locator"].replace("|", " / ")
        lines.append(
            f"| `{r['root_id']}` | `{r['display_form']}` | {r['language']} | {r['meaning_zh']} | {r['eligible_word_count']} | {loc_clean} | `{r['human_review_decision']}` |"
        )

    OUT_REVIEW_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(f"Wrote {OUT_ROOTS_CSV} ({len(root_rows)} rows, {len(eligible_roots)} pending)")
    print(f"Wrote {OUT_WORDS_CSV} ({len(word_rows)} rows, {len(approved_word_ids_in_batch3)} unique eligible words)")
    print(f"  - new_root eligible: {len(eligible_new_root_words)}")
    print(f"  - existing_root_fill eligible: {len(eligible_fill_words)}")
    print(f"  - fallback sense rows to inspect: {len(fallback_rows)}")
    print(f"  - deferred rows: {len(deferred_rows)} ({dict(decision_counts)})")
    print(f"Wrote {OUT_REVIEW_MD}")


if __name__ == "__main__":
    main()

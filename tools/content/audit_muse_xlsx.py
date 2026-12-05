#!/usr/bin/env python3
"""Read-only structural and readiness audit for Muse XLSX delivery workbooks.

Uses Python standard library only (zipfile + xml.etree.ElementTree).
Does NOT modify the workbook and does NOT emit dictionary body text in reports.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
import xml.etree.ElementTree as ET
import zipfile
from collections import Counter, defaultdict
from pathlib import Path

NS = {"main": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def col_to_idx(col_str: str) -> int:
    idx = 0
    for ch in col_str:
        idx = idx * 26 + (ord(ch) - ord("A") + 1)
    return idx - 1


def load_xlsx(path: Path) -> dict[str, list[list[str]]]:
    with zipfile.ZipFile(path, "r") as zf:
        shared_strings: list[str] = []
        if "xl/sharedStrings.xml" in zf.namelist():
            root = ET.fromstring(zf.read("xl/sharedStrings.xml"))
            for si in root.findall("main:si", NS):
                parts = [t.text or "" for t in si.findall(".//main:t", NS)]
                shared_strings.append("".join(parts))

        wb = ET.fromstring(zf.read("xl/workbook.xml"))
        rels = ET.fromstring(zf.read("xl/_rels/workbook.xml.rels"))
        rel_map = {r.attrib["Id"]: r.attrib["Target"] for r in rels}

        sheets: dict[str, list[list[str]]] = {}
        for sheet in wb.findall(".//main:sheet", NS):
            name = sheet.attrib["name"]
            rid = sheet.attrib[
                "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id"
            ]
            target = rel_map[rid].lstrip("/")
            if not target.startswith("xl/"):
                target = "xl/" + target
            sroot = ET.fromstring(zf.read(target))
            rows: list[list[str]] = []
            for row_el in sroot.findall(".//main:sheetData/main:row", NS):
                row_vals: dict[int, str] = {}
                max_col = -1
                for c in row_el.findall("main:c", NS):
                    ref = c.attrib.get("r", "")
                    m = re.match(r"([A-Z]+)", ref)
                    cidx = col_to_idx(m.group(1)) if m else max_col + 1
                    if cidx > max_col:
                        max_col = cidx
                    ctype = c.attrib.get("t")
                    v_el = c.find("main:v", NS)
                    is_el = c.find("main:is", NS)
                    val = ""
                    if ctype == "s" and v_el is not None and v_el.text is not None:
                        val = shared_strings[int(v_el.text)]
                    elif ctype == "inlineStr" and is_el is not None:
                        val = "".join(
                            t.text or "" for t in is_el.findall(".//main:t", NS)
                        )
                    elif v_el is not None and v_el.text is not None:
                        val = v_el.text
                    row_vals[cidx] = val
                rows.append([row_vals.get(i, "") for i in range(max_col + 1)])
            sheets[name] = rows
        return sheets


def to_dicts(rows: list[list[str]]) -> list[dict[str, str]]:
    if not rows:
        return []
    header = rows[0]
    out: list[dict[str, str]] = []
    for r in rows[1:]:
        padded = r + [""] * max(0, len(header) - len(r))
        out.append({header[i]: padded[i] for i in range(len(header))})
    return out


def audit_workbook(path: Path) -> dict[str, object]:
    sheets = load_xlsx(path)
    words = to_dicts(sheets["words"])
    senses = to_dicts(sheets["senses"])
    roots = to_dicts(sheets["roots"])
    wcs = to_dicts(sheets["word_components"])
    sources = to_dicts(sheets["sources"])
    coverage = to_dicts(sheets["coverage"])
    disps = to_dicts(sheets["disposition"])
    issues = to_dicts(sheets["issues"])

    word_by_id = {w["candidate_id"]: w for w in words}
    words_by_headword: dict[str, list[str]] = defaultdict(list)
    for w in words:
        words_by_headword[w["headword"].strip().lower()].append(w["candidate_id"])

    root_ids = {r["component_id"] for r in roots}
    source_by_id = {s["source_id"]: s for s in sources}

    # 1. Dangling components
    dangling_components = []
    valid_wc_words = set()
    for idx, wc in enumerate(wcs, start=2):
        cid = wc["component_id"]
        wid = wc["candidate_id"]
        if cid not in root_ids:
            dangling_components.append(
                {
                    "row": idx,
                    "candidate_id": wid,
                    "headword": word_by_id.get(wid, {}).get("headword", ""),
                    "component_id": cid,
                    "verification_status": wc.get("verification_status", ""),
                }
            )
        else:
            valid_wc_words.add(wid)

    # 2. Empty Chinese meanings
    empty_zh = [
        {
            "candidate_id": w["candidate_id"],
            "headword": w["headword"],
            "disposition": w.get("disposition", ""),
            "review_status": w.get("review_status", ""),
            "blank_reason": w.get("blank_reason", ""),
        }
        for w in words
        if not w.get("meaning_zh", "").strip()
    ]

    # 3. Attach-to resolution analysis
    attach_items = []
    for d in disps:
        if d.get("disposition") != "attach_to":
            continue
        target_text = d.get("attached_to", "").strip()
        parts = [p.strip().lower() for p in re.split(r"[/,]", target_text) if p.strip()]
        matched_targets: dict[str, list[str]] = {}
        for part in parts:
            matched_targets[part] = words_by_headword.get(part, [])
        attach_items.append(
            {
                "candidate_id": d["candidate_id"],
                "headword": d["headword"],
                "bucket_id": d.get("bucket_id", ""),
                "bucket_name": d.get("bucket_name", ""),
                "attached_to_text": target_text,
                "resolved_target_ids": matched_targets,
                "target_in_candidates": any(bool(v) for v in matched_targets.values()),
            }
        )

    # 4. Source usage & redistribution readiness
    word_src_counts = Counter(w.get("source_id", "") for w in words)
    sense_src_counts = Counter(s.get("source_id", "") for s in senses)
    root_src_counts = Counter(r.get("source_id", "") for r in roots)
    wc_src_counts = Counter(wc.get("source_id", "") for wc in wcs)

    source_summary = []
    for s in sources:
        sid = s["source_id"]
        source_summary.append(
            {
                "source_id": sid,
                "redistribution_decision": s.get("redistribution_decision", ""),
                "variant_count": s.get("variant_count", ""),
                "words_count": word_src_counts.get(sid, 0),
                "senses_count": sense_src_counts.get(sid, 0),
                "roots_count": root_src_counts.get(sid, 0),
                "word_components_count": wc_src_counts.get(sid, 0),
            }
        )

    multi_variant_sources = [
        s["source_id"]
        for s in sources
        if str(s.get("variant_count", "")).isdigit() and int(s["variant_count"]) > 1
    ]

    # 5. Status summaries
    def status_counts(rows: list[dict[str, str]], col: str) -> dict[str, int]:
        return dict(Counter(r.get(col, "") for r in rows))

    return {
        "file": str(path),
        "sha256": sha256_file(path),
        "counts": {
            "words": len(words),
            "senses": len(senses),
            "roots": len(roots),
            "word_components_total": len(wcs),
            "word_components_valid_root_links": len(wcs) - len(dangling_components),
            "word_components_valid_unique_words": len(valid_wc_words),
            "sources": len(sources),
            "coverage": len(coverage),
            "disposition": len(disps),
            "issues": len(issues),
        },
        "review_statuses": {
            "words": status_counts(words, "review_status"),
            "senses": status_counts(senses, "review_status"),
            "roots": status_counts(roots, "verification_status"),
            "word_components": status_counts(wcs, "verification_status"),
        },
        "approved_counts": {
            "words": sum(1 for w in words if w.get("review_status") == "approved"),
            "senses": sum(1 for s in senses if s.get("review_status") == "approved"),
            "roots": sum(1 for r in roots if r.get("verification_status") == "approved"),
            "word_components": sum(
                1 for wc in wcs if wc.get("verification_status") == "approved"
            ),
        },
        "dangling_components": dangling_components,
        "empty_zh_count": len(empty_zh),
        "empty_zh_words": empty_zh,
        "attach_to_items": attach_items,
        "multi_variant_sources": multi_variant_sources,
        "redistribution_decisions": dict(
            Counter(s.get("redistribution_decision", "") for s in sources)
        ),
        "sources_usage": source_summary,
        "issues_status": status_counts(issues, "status"),
        "ready_for_official_import": False,
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Audit Muse XLSX delivery workbook (read-only)."
    )
    parser.add_argument(
        "xlsx_path",
        nargs="?",
        default="outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx",
        help="Path to the Muse XLSX delivery workbook.",
    )
    parser.add_argument("--json", action="store_true", help="Output JSON report.")
    args = parser.parse_args()

    path = Path(args.xlsx_path)
    if not path.is_file():
        print(f"ERROR: workbook not found: {path}", file=sys.stderr)
        return 2

    report = audit_workbook(path)
    if args.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        print(f"Workbook: {report['file']}")
        print(f"SHA-256 : {report['sha256']}")
        print(f"Counts  : {report['counts']}")
        print(f"Approved: {report['approved_counts']}")
        print(f"Dangling components ({len(report['dangling_components'])}):")
        for item in report["dangling_components"]:
            print(f"  - {item}")
        print(f"Empty meaning_zh: {report['empty_zh_count']}")
        print(f"Attach-to items ({len(report['attach_to_items'])}):")
        for item in report["attach_to_items"]:
            print(
                f"  - {item['headword']} ({item['candidate_id']}) -> "
                f"{item['attached_to_text']} | resolved={item['resolved_target_ids']}"
            )
        print(f"Multi-variant sources ({len(report['multi_variant_sources'])}): {report['multi_variant_sources']}")
        print(f"Redistribution decisions: {report['redistribution_decisions']}")
        print(f"Issues status: {report['issues_status']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

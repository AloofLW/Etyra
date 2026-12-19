#!/usr/bin/env python3
"""Build ET-14 Batch 6 open-license affix & word-affix review packet.

Inputs (read-only):
  - assets/seed/*.json (all 5 approved bundled seed packages, 5,387 words)
  - docs/WIKTIONARY_MORPHOLOGY_CLUES.csv (pinned English Wiktionary oldid URLs, CC BY-SA 4.0)
  - docs/MORPHOLOGY_CROSS_SENSE_WARNINGS.csv (22 homograph cross-sense exclusions)

Outputs (review-only, NOT imported into product seeds until LovMus sign-off):
  - docs/ET14_AFFIXES_BATCH6.csv
  - docs/ET14_AFFIXES_REVIEW.md
"""

from __future__ import annotations

import csv
import glob
import json
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SEED_GLOB = str(REPO_ROOT / "assets" / "seed" / "*.json")
CLUES_CSV = REPO_ROOT / "docs" / "WIKTIONARY_MORPHOLOGY_CLUES.csv"
WARNINGS_CSV = REPO_ROOT / "docs" / "MORPHOLOGY_CROSS_SENSE_WARNINGS.csv"
OUT_CSV = REPO_ROOT / "docs" / "ET14_AFFIXES_BATCH6.csv"
OUT_MD = REPO_ROOT / "docs" / "ET14_AFFIXES_REVIEW.md"


@dataclass(frozen=True)
class AffixSpec:
    affix_id: str
    form: str
    kind: str  # "prefix" | "suffix"
    meaning: str
    match_tokens: tuple[str, ...]
    wiktionary_url: str
    only_words: frozenset[str] | None = None
    exclude_words: frozenset[str] = frozenset()


# Curated, high-productivity high-school English affixes with explicit sense boundaries.
AFFIX_SPECS: tuple[AffixSpec, ...] = (
    # --- Prefixes (16) ---
    AffixSpec(
        affix_id="affix.prefix.un",
        form="un-",
        kind="prefix",
        meaning="否定、不、相反（加在形容词、副词或动词前）",
        match_tokens=("un-",),
        wiktionary_url="https://en.wiktionary.org/wiki/un-",
    ),
    AffixSpec(
        affix_id="affix.prefix.in_neg",
        form="in-（否定）",
        kind="prefix",
        meaning="否定、不、非（常见于拉丁词源形容词或名词前）",
        match_tokens=("in-",),
        wiktionary_url="https://en.wiktionary.org/wiki/in-#Etymology_1",
        only_words=frozenset(
            {
                "incredible",
                "independence",
                "independent",
                "indirectly",
                "inequality",
                "insufficient",
            }
        ),
    ),
    AffixSpec(
        affix_id="affix.prefix.in_inward",
        form="in-（向内）",
        kind="prefix",
        meaning="向内、进入、在……之中",
        match_tokens=("in-",),
        wiktionary_url="https://en.wiktionary.org/wiki/in-#Etymology_2",
        only_words=frozenset({"input", "inside", "insight", "intake"}),
    ),
    AffixSpec(
        affix_id="affix.prefix.im",
        form="im-",
        kind="prefix",
        meaning="否定、不（in- 在 b/m/p 前的拼写变体）",
        match_tokens=("im-",),
        wiktionary_url="https://en.wiktionary.org/wiki/im-",
    ),
    AffixSpec(
        affix_id="affix.prefix.re",
        form="re-",
        kind="prefix",
        meaning="再次、回、重新",
        match_tokens=("re-",),
        wiktionary_url="https://en.wiktionary.org/wiki/re-",
        exclude_words=frozenset({"regret"}),
    ),
    AffixSpec(
        affix_id="affix.prefix.dis",
        form="dis-",
        kind="prefix",
        meaning="否定、相反、分离、去除",
        match_tokens=("dis-",),
        wiktionary_url="https://en.wiktionary.org/wiki/dis-",
        exclude_words=frozenset({"difficulty"}),
    ),
    AffixSpec(
        affix_id="affix.prefix.over",
        form="over-",
        kind="prefix",
        meaning="过度、越过、在……上方",
        match_tokens=("over-",),
        wiktionary_url="https://en.wiktionary.org/wiki/over-",
    ),
    AffixSpec(
        affix_id="affix.prefix.out",
        form="out-",
        kind="prefix",
        meaning="向外、超出、胜过",
        match_tokens=("out-",),
        wiktionary_url="https://en.wiktionary.org/wiki/out-",
    ),
    AffixSpec(
        affix_id="affix.prefix.under",
        form="under-",
        kind="prefix",
        meaning="在……下、经历、不足",
        match_tokens=("under-",),
        wiktionary_url="https://en.wiktionary.org/wiki/under-",
    ),
    AffixSpec(
        affix_id="affix.prefix.en",
        form="en-",
        kind="prefix",
        meaning="使成为、使处于……之中",
        match_tokens=("en-",),
        wiktionary_url="https://en.wiktionary.org/wiki/en-",
    ),
    AffixSpec(
        affix_id="affix.prefix.inter",
        form="inter-",
        kind="prefix",
        meaning="在……之间、相互",
        match_tokens=("inter-",),
        wiktionary_url="https://en.wiktionary.org/wiki/inter-",
    ),
    AffixSpec(
        affix_id="affix.prefix.mis",
        form="mis-",
        kind="prefix",
        meaning="错误地、不当",
        match_tokens=("mis-",),
        wiktionary_url="https://en.wiktionary.org/wiki/mis-",
    ),
    AffixSpec(
        affix_id="affix.prefix.co",
        form="co-",
        kind="prefix",
        meaning="共同、一起、互相",
        match_tokens=("co-",),
        wiktionary_url="https://en.wiktionary.org/wiki/co-",
    ),
    AffixSpec(
        affix_id="affix.prefix.sub",
        form="sub-",
        kind="prefix",
        meaning="在……之下、次级、近乎",
        match_tokens=("sub-",),
        wiktionary_url="https://en.wiktionary.org/wiki/sub-",
    ),
    AffixSpec(
        affix_id="affix.prefix.trans",
        form="trans-",
        kind="prefix",
        meaning="跨越、转移、改变",
        match_tokens=("trans-",),
        wiktionary_url="https://en.wiktionary.org/wiki/trans-",
    ),
    AffixSpec(
        affix_id="affix.prefix.super",
        form="super-",
        kind="prefix",
        meaning="超级、在……之上、超过",
        match_tokens=("super-",),
        wiktionary_url="https://en.wiktionary.org/wiki/super-",
    ),
    AffixSpec(
        affix_id="affix.prefix.fore",
        form="fore-",
        kind="prefix",
        meaning="在前、预先、事先",
        match_tokens=("fore-",),
        wiktionary_url="https://en.wiktionary.org/wiki/fore-",
    ),
    # --- Suffixes (31) ---
    AffixSpec(
        affix_id="affix.suffix.ion",
        form="-ion",
        kind="suffix",
        meaning="名词后缀，表示动作、过程或结果",
        match_tokens=("-ion",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ion",
    ),
    AffixSpec(
        affix_id="affix.suffix.ation",
        form="-ation",
        kind="suffix",
        meaning="名词后缀，表示行为、过程或状态",
        match_tokens=("-ation",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ation",
    ),
    AffixSpec(
        affix_id="affix.suffix.tion",
        form="-tion",
        kind="suffix",
        meaning="名词后缀，表示行为、状态或结果",
        match_tokens=("-tion",),
        wiktionary_url="https://en.wiktionary.org/wiki/-tion",
    ),
    AffixSpec(
        affix_id="affix.suffix.ly",
        form="-ly",
        kind="suffix",
        meaning="副词/形容词后缀，表示方式、程度或“具有……特征的”",
        match_tokens=("-ly",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ly",
    ),
    AffixSpec(
        affix_id="affix.suffix.er",
        form="-er",
        kind="suffix",
        meaning="名词后缀，表示施动者、职业或器具",
        match_tokens=("-er",),
        wiktionary_url="https://en.wiktionary.org/wiki/-er",
    ),
    AffixSpec(
        affix_id="affix.suffix.or",
        form="-or",
        kind="suffix",
        meaning="名词后缀，表示施动者、身份或器物",
        match_tokens=("-or",),
        wiktionary_url="https://en.wiktionary.org/wiki/-or",
    ),
    AffixSpec(
        affix_id="affix.suffix.al",
        form="-al",
        kind="suffix",
        meaning="形容词/名词后缀，表示“属于……的、具有……性质的”或行为",
        match_tokens=("-al",),
        wiktionary_url="https://en.wiktionary.org/wiki/-al",
        exclude_words=frozenset({"cereal"}),
    ),
    AffixSpec(
        affix_id="affix.suffix.ity",
        form="-ity",
        kind="suffix",
        meaning="名词后缀，表示性质、状态或程度",
        match_tokens=("-ity",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ity",
    ),
    AffixSpec(
        affix_id="affix.suffix.ment",
        form="-ment",
        kind="suffix",
        meaning="名词后缀，表示行为、手段或结果",
        match_tokens=("-ment",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ment",
    ),
    AffixSpec(
        affix_id="affix.suffix.ful",
        form="-ful",
        kind="suffix",
        meaning="形容词/名词后缀，表示“充满……的”或“一……的量”",
        match_tokens=("-ful",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ful",
    ),
    AffixSpec(
        affix_id="affix.suffix.less",
        form="-less",
        kind="suffix",
        meaning="形容词后缀，表示“没有……的、无……的”",
        match_tokens=("-less",),
        wiktionary_url="https://en.wiktionary.org/wiki/-less",
    ),
    AffixSpec(
        affix_id="affix.suffix.ive",
        form="-ive",
        kind="suffix",
        meaning="形容词后缀，表示“具有……倾向或性质的”",
        match_tokens=("-ive",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ive",
    ),
    AffixSpec(
        affix_id="affix.suffix.ance",
        form="-ance",
        kind="suffix",
        meaning="名词后缀，表示行为、性质或状态",
        match_tokens=("-ance",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ance",
    ),
    AffixSpec(
        affix_id="affix.suffix.ence",
        form="-ence",
        kind="suffix",
        meaning="名词后缀，表示性质、状态或过程",
        match_tokens=("-ence",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ence",
    ),
    AffixSpec(
        affix_id="affix.suffix.ness",
        form="-ness",
        kind="suffix",
        meaning="名词后缀，加在形容词后表示性质或状态",
        match_tokens=("-ness",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ness",
    ),
    AffixSpec(
        affix_id="affix.suffix.ic",
        form="-ic",
        kind="suffix",
        meaning="形容词后缀，表示“与……有关的、具有……特征的”",
        match_tokens=("-ic",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ic",
    ),
    AffixSpec(
        affix_id="affix.suffix.ous",
        form="-ous",
        kind="suffix",
        meaning="形容词后缀，表示“充满……的、具有……特征的”",
        match_tokens=("-ous",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ous",
    ),
    AffixSpec(
        affix_id="affix.suffix.ism",
        form="-ism",
        kind="suffix",
        meaning="名词后缀，表示主义、学说、体系或现象",
        match_tokens=("-ism",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ism",
    ),
    AffixSpec(
        affix_id="affix.suffix.able",
        form="-able",
        kind="suffix",
        meaning="形容词后缀，表示“能够……的、值得……的”",
        match_tokens=("-able",),
        wiktionary_url="https://en.wiktionary.org/wiki/-able",
    ),
    AffixSpec(
        affix_id="affix.suffix.ize",
        form="-ize",
        kind="suffix",
        meaning="动词后缀，表示“使成为、……化”",
        match_tokens=("-ize",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ize",
    ),
    AffixSpec(
        affix_id="affix.suffix.en",
        form="-en",
        kind="suffix",
        meaning="动词/形容词后缀，表示“使变得……”或“由……制成的”",
        match_tokens=("-en",),
        wiktionary_url="https://en.wiktionary.org/wiki/-en",
        exclude_words=frozenset({"happen"}),
    ),
    AffixSpec(
        affix_id="affix.suffix.age",
        form="-age",
        kind="suffix",
        meaning="名词后缀，表示集合、行为、结果或状态",
        match_tokens=("-age",),
        wiktionary_url="https://en.wiktionary.org/wiki/-age",
    ),
    AffixSpec(
        affix_id="affix.suffix.cy",
        form="-cy",
        kind="suffix",
        meaning="名词后缀，表示性质、状态或职位",
        match_tokens=("-cy",),
        wiktionary_url="https://en.wiktionary.org/wiki/-cy",
    ),
    AffixSpec(
        affix_id="affix.suffix.ary",
        form="-ary",
        kind="suffix",
        meaning="形容词/名词后缀，表示“与……相关的”或场所/人",
        match_tokens=("-ary",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ary",
        exclude_words=frozenset({"scenery"}),
    ),
    AffixSpec(
        affix_id="affix.suffix.ant",
        form="-ant",
        kind="suffix",
        meaning="名词/形容词后缀，表示施动者或“处于……状态的”",
        match_tokens=("-ant",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ant",
    ),
    AffixSpec(
        affix_id="affix.suffix.ian",
        form="-ian",
        kind="suffix",
        meaning="名词/形容词后缀，表示“从事……的人”或“属于……的”",
        match_tokens=("-ian",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ian",
    ),
    AffixSpec(
        affix_id="affix.suffix.ship",
        form="-ship",
        kind="suffix",
        meaning="名词后缀，表示身份、关系或状态",
        match_tokens=("-ship",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ship",
    ),
    AffixSpec(
        affix_id="affix.suffix.dom",
        form="-dom",
        kind="suffix",
        meaning="名词后缀，表示领域、状态或身份",
        match_tokens=("-dom",),
        wiktionary_url="https://en.wiktionary.org/wiki/-dom",
    ),
    AffixSpec(
        affix_id="affix.suffix.hood",
        form="-hood",
        kind="suffix",
        meaning="名词后缀，表示身份、时期或群体",
        match_tokens=("-hood",),
        wiktionary_url="https://en.wiktionary.org/wiki/-hood",
    ),
    AffixSpec(
        affix_id="affix.suffix.ify",
        form="-ify",
        kind="suffix",
        meaning="动词后缀，表示“使成为、使……化”",
        match_tokens=("-ify",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ify",
    ),
    AffixSpec(
        affix_id="affix.suffix.logy",
        form="-logy",
        kind="suffix",
        meaning="名词后缀，表示“……学、……论”",
        match_tokens=("-logy",),
        wiktionary_url="https://en.wiktionary.org/wiki/-logy",
    ),
    AffixSpec(
        affix_id="affix.suffix.ics",
        form="-ics",
        kind="suffix",
        meaning="名词后缀，表示学科、技艺或理论体系",
        match_tokens=("-ics",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ics",
    ),
    AffixSpec(
        affix_id="affix.suffix.ward",
        form="-ward",
        kind="suffix",
        meaning="副词/形容词后缀，表示“朝向……方向”",
        match_tokens=("-ward",),
        wiktionary_url="https://en.wiktionary.org/wiki/-ward",
        exclude_words=frozenset({"awkward"}),
    ),
)


def extract_clue_affixes(template: str, comps: list[str]) -> list[tuple[str, str]]:
    """Return list of (kind, normalized_form) extracted from a Wiktionary clue."""
    found: list[tuple[str, str]] = []
    if template == "suffix" and len(comps) == 2:
        raw = comps[1].split("#")[0].strip().lower()
        if raw:
            found.append(("suffix", raw if raw.startswith("-") else f"-{raw}"))
    elif template == "prefix" and len(comps) == 2:
        raw = comps[0].split("#")[0].strip().lower()
        if raw:
            found.append(("prefix", raw if raw.endswith("-") else f"{raw}-"))
    elif template in ("af", "affix"):
        for c in comps:
            raw = c.split("#")[0].strip().lower()
            if raw.startswith("-") and len(raw) >= 2:
                found.append(("suffix", raw))
            elif raw.endswith("-") and len(raw) >= 2:
                found.append(("prefix", raw))
    return found


def main() -> None:
    word_by_lower: dict[str, dict] = {}
    existing_root_words: set[str] = set()
    for p in sorted(glob.glob(SEED_GLOB)):
        with open(p, encoding="utf-8") as f:
            data = json.load(f)
        for w in data.get("words", []):
            word_by_lower[w["word"].lower()] = w
        for c in data.get("components", []):
            if c.get("componentType") == "root":
                existing_root_words.add(c["wordId"])

    warn_words: set[str] = set()
    with open(WARNINGS_CSV, encoding="utf-8") as f:
        for r in csv.DictReader(f):
            hw = (r.get("headword") or "").strip().lower()
            if hw:
                warn_words.add(hw)

    specs_by_key: dict[tuple[str, str], list[AffixSpec]] = defaultdict(list)
    for spec in AFFIX_SPECS:
        for tok in spec.match_tokens:
            specs_by_key[(spec.kind, tok)].append(spec)

    # Deduplicate (affix_id, word_id) keeping first pinned revision.
    links: dict[tuple[str, str], dict] = {}
    with open(CLUES_CSV, encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r["etymology_heading"].strip() != "Etymology":
                continue
            hw = r["headword"].strip().lower()
            if hw not in word_by_lower or hw in warn_words:
                continue
            word_obj = word_by_lower[hw]
            comps = json.loads(r["components_json"])
            for kind, tok in extract_clue_affixes(r["template"].strip(), comps):
                for spec in specs_by_key.get((kind, tok), ()):
                    if spec.only_words is not None and hw not in spec.only_words:
                        continue
                    if hw in spec.exclude_words:
                        continue
                    key = (spec.affix_id, word_obj["id"])
                    if key in links:
                        continue
                    links[key] = {
                        "affix_id": spec.affix_id,
                        "affix_form": spec.form,
                        "affix_kind": spec.kind,
                        "affix_meaning": spec.meaning,
                        "affix_wiktionary_url": spec.wiktionary_url,
                        "word_id": word_obj["id"],
                        "word": word_obj["word"],
                        "word_translation": word_obj.get("translation") or "",
                        "word_has_existing_root": "yes"
                        if word_obj["id"] in existing_root_words
                        else "no",
                        "wiktionary_template": r["template"].strip(),
                        "wiktionary_components": r["components_json"].strip(),
                        "wiktionary_revision_id": r["revision_id"].strip(),
                        "wiktionary_revision_url": r["revision_url"].strip(),
                        "license": "CC BY-SA 4.0",
                        "review_status": "pending_human_signoff",
                        "reviewed_by": "",
                        "reviewed_at": "",
                    }

    sorted_rows = sorted(
        links.values(),
        key=lambda x: (x["affix_kind"], x["affix_id"], x["word"].lower()),
    )

    fieldnames = [
        "affix_id",
        "affix_form",
        "affix_kind",
        "affix_meaning",
        "affix_wiktionary_url",
        "word_id",
        "word",
        "word_translation",
        "word_has_existing_root",
        "wiktionary_template",
        "wiktionary_components",
        "wiktionary_revision_id",
        "wiktionary_revision_url",
        "license",
        "review_status",
        "reviewed_by",
        "reviewed_at",
    ]
    with open(OUT_CSV, "w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(sorted_rows)

    by_affix: dict[str, list[dict]] = defaultdict(list)
    for row in sorted_rows:
        by_affix[row["affix_id"]].append(row)

    unique_words = {r["word_id"] for r in sorted_rows}
    newly_decomposed = {
        r["word_id"] for r in sorted_rows if r["word_has_existing_root"] == "no"
    }
    prefixes = [s for s in AFFIX_SPECS if s.kind == "prefix" and by_affix[s.affix_id]]
    suffixes = [s for s in AFFIX_SPECS if s.kind == "suffix" and by_affix[s.affix_id]]

    md_lines = [
        "# ET-14 Batch 6 开放许可词缀与构词关系审校包",
        "",
        "> **当前状态**：`pending_human_signoff`（待 `LovMus` 审校签核；签核前不导出、不导入产品种子）。",
        "",
        "## 1. 摘要统计",
        "",
        f"- **精选词缀总数**：**{len(prefixes) + len(suffixes)} 个**（前缀 **{len(prefixes)}** 个 + 后缀 **{len(suffixes)}** 个）",
        f"- **词缀–单词构词关系总计**：**{len(sorted_rows)} 条**",
        f"- **覆盖既有已核验单词**：**{len(unique_words)} 个**（其中 **{len(newly_decomposed)} 个**此前无词根拆解的单词将首次获得经核验的构词拆解；其余 **{len(unique_words) - len(newly_decomposed)} 个**将形成“词根 + 词缀”完整组合拆解！）",
        "- **严格质量与许可门禁**：",
        "  - 100% 来源自本仓已锁定修订号（`oldid`）的 `docs/WIKTIONARY_MORPHOLOGY_CLUES.csv`（English Wiktionary，**CC BY-SA 4.0**）；",
        "  - 仅采纳单词源章节（`Etymology`），自动排除全部 22 个 `docs/MORPHOLOGY_CROSS_SENSE_WARNINGS.csv` 同形跨义警示词；",
        "  - 显式拆分为 `in-（否定）` 与 `in-（向内）` 避免义项混淆，并排除语源不透明的 `regret` / `difficulty` / `awkward` / `happen` / `cereal` / `scenery`；",
        "  - 完整明细见 [ET14_AFFIXES_BATCH6.csv](file:///Users/lovmus/Developer/Etyra/docs/ET14_AFFIXES_BATCH6.csv)。",
        "",
        "## 2. 前缀清单（Prefix）",
        "",
        "| 稳定 ID | 形态 | 核心释义 | 关联词数 | 代表单词 |",
        "| --- | --- | --- | ---: | --- |",
    ]
    for s in prefixes:
        rows = by_affix[s.affix_id]
        samples = ", ".join(r["word"] for r in rows[:6])
        md_lines.append(
            f"| `{s.affix_id}` | **{s.form}** | {s.meaning} | {len(rows)} | {samples} |"
        )

    md_lines += [
        "",
        "## 3. 后缀清单（Suffix）",
        "",
        "| 稳定 ID | 形态 | 核心释义 | 关联词数 | 代表单词 |",
        "| --- | --- | --- | ---: | --- |",
    ]
    for s in suffixes:
        rows = by_affix[s.affix_id]
        samples = ", ".join(r["word"] for r in rows[:6])
        md_lines.append(
            f"| `{s.affix_id}` | **{s.form}** | {s.meaning} | {len(rows)} | {samples} |"
        )

    md_lines += [
        "",
        "## 4. 签核方式",
        "",
        "审校无误后，直接回复 **「签核 Batch 6」**（或指出需调整/剔除的词缀或单词），对话 01 将记录签核时间与审校人 `LovMus`，导出 `assets/seed/etyra_v0_5_affixes_batch6.json`、接入 `seed_bootstrap.dart` 并完成全量 6 包回归验证。",
    ]

    OUT_MD.write_text("\n".join(md_lines) + "\n", encoding="utf-8")
    print(
        f"Generated Batch 6 review: {len(prefixes)} prefixes, {len(suffixes)} suffixes, "
        f"{len(sorted_rows)} links, {len(unique_words)} unique words "
        f"({len(newly_decomposed)} newly decomposed)."
    )


if __name__ == "__main__":
    main()

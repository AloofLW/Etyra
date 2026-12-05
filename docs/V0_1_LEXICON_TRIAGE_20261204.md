# Etyra v0.1 首批词库开放许可审校分诊报告（2026-12-04）

> 本报告基于对本机原件 `outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx`（SHA-256 `98cfd60b18904d9d5d8dd60bfb593c93a083e0a096663683826c2c60e267f88f`）与 `docs/OEWN_SENSE_CANDIDATES.csv` 的**只读分析**生成。
> **未修改原件、未复制任何受限词典正文、未将任何条目自动标记为 `approved`、未导入 SQLite。**
> 逐词元数据分诊清单见 `docs/V0_1_OPEN_TRIAGE_QUEUE.csv`（全部记录保持 `candidate_only`）。

---

## 1. 分诊结论（精准匹配 v0.1 目标）

按 Muse 工作簿 `roots`（109 个词根）的有效关联词数量排序，取前 **50 个高产词根**（均为 `component_type = root`，来源均为 `SRC-WIKTIONARY` CC BY-SA 4.0，无悬空引用、无 `attach_to`、无 `pending_decision`）：

- 共关联 **589 个不重复候选单词**（591 条 `word_components` 关系，0 条空中文释义）。
- 按来源许可、英文义项线索与未决问题分桶如下：

| 分诊桶（`triage_bucket`） | 词数 | 占比 | 含义与处理策略 |
| --- | ---: | ---: | --- |
| **`A_ready_for_human_review`** | **462** | **78.4%** | **v0.1 首批优先审校池**：开放许可候选来源（OEWN 2024/2025、Wiktionary Trans、Kaikki）、在 `OEWN_SENSE_CANDIDATES.csv` 具备英文义项线索、Muse 具备中文释义草稿、非 `exclude`、**0 条高严重度 open issue**。覆盖全部 **50/50 个词根**（每词根 4–23 词）。 |
| `B_open_has_high_issue` | 73 | 12.4% | 开放许可来源，但存在 ≥1 条高严重度未决问题（如选义错位、COW 对齐或构词疑点）；列为第二轮备选，不阻塞首批。 |
| `B_open_needs_en_or_zh_source` | 11 | 1.9% | 开放许可来源，但 `OEWN_SENSE_CANDIDATES.csv` 缺英文义项线索，需补充开放许可英文释义后再审。 |
| `C_blocked_restricted_source` | 33 | 5.6% | **强制隔离（不纳入首批）**：32 词主来源为 `SRC-CAMBRIDGE-ENZH`（版权词典，禁止再分发），1 词（`constantly`）为内部草稿 `SRC-ETYRA-TOTAL-20261122`。须替换开放许可来源后方可进入后续批次。 |
| `D_excluded_candidate` | 10 | 1.7% | Muse 处置为 `exclude`（`solute`、`subtract`、`encompass`、`equivalence`、`footnote`、`dissolve`、`postgraduate`、`inference`、`solvent`、`legible`），暂不纳入首批。 |
| **合计** | **589** | **100%** | — |

> **关键发现**：仅凭 **50 个高产词根 + 462 个 Bucket A 候选词**，即可完全避开 Cambridge 等版权受限来源与全表大部分未决争议，直接落在 v0.1 产品目标（**约 50 词根 + 300–500 关联词**）的核心区间内。

---

## 2. 50 个候选词根清单（来源均为 `SRC-WIKTIONARY`）

`RC-123 sta`、`RC-089 ven`、`RC-006 ced`、`RC-010 fac`、`RC-017 leg`、`RC-040 vid`、`RC-001 act`、`RC-011 fer`、`RC-019 man`、`RC-033 spect`、`RC-056 pon`、`RC-073 sist`、`RC-021 mot`、`RC-054 tend`、`RC-055 vert`、`RC-083 plic`、`RC-101 part`、`RC-008 dic`、`RC-051 pend`、`RC-057 gen`、`RC-066 reg`、`RC-005 cap`、`RC-012 fin`、`RC-016 ject`、`RC-032 script`、`RC-058 grad`、`RC-062 sign`、`RC-064 sens`、`RC-118 equ`、`RC-020 mit`、`RC-027 port`、`RC-034 struct`、`RC-052 press`、`RC-084 serv`、`RC-098 mod`、`RC-109 nat`、`RC-111 sed`、`RC-116 pass`、`RC-127 jur`、`RC-009 duc`、`RC-037 ten`、`RC-039 tract`、`RC-053 solv`、`RC-072 sequ`、`RC-082 pet`、`RC-088 val`、`RC-099 not`、`RC-106 uni`、`RC-114 quest`、`RC-117 lev`。

---

## 3. 距离通过 `SeedPackageLoader`（v1 JSON）还差哪 4 件事？

对照 `lib/features/content_import/data/seed_package_loader.dart`（BE-01/BE-03）与 ADR-025 / ADR-029，将上述 50 词根 + 462 Bucket A 候选转化为可合法导入的 `etyra-seed-package` v1 JSON，需要完成以下 4 项人工审校与字段补齐：

1. **来源许可与署名标准化（ADR-025 & ADR-029）**：
   - 首批涉及的 4–5 个开放许可来源（`SRC-WIKTIONARY`、`SRC-OEWN-2024`、`SRC-OEWN-2025`、`SRC-WIKTIONARY-TRANS`、`SRC-KAIKKI-WIKT`）须统一为**单一规范版本**（解决 Muse 中 `variant_count > 1` 问题），逐项核定许可 URL、固定修订/版本号、非空 `attributionText`（ADR-029 强制校验 CC BY / CC BY-SA 署名），并经你确认标记 `redistributionDecision = "approved_for_redistribution"`。
2. **词根必填字段补齐与复核**：
   - Muse `roots` 表仅含 `form` 与 `meaning_zh`，而 `SeedPackageLoader` 要求每个词根具备 `lemma`、`displayForm`、`language`（如 Latin / Greek）、`meaning`、`verificationStatus = "verified"` 及 `reviewStatus = "approved"`。需对 50 个词根逐条确认语源语言、展示形式与词义。
3. **单词英文释义（OEWN）与中文释义对齐**：
   - Muse 工作簿主表仅含中文释义草稿，而 `SeedPackageLoader` 要求每个单词同时具备非空英文 `definition` 与中文 `translation`。462 个 Bucket A 词均在 `docs/OEWN_SENSE_CANDIDATES.csv` 有英文义项候选，需逐条确认中英文义项语义一致、符合中国高中常用语境。
4. **人工审校签核与可复现导出**：
   - 50 词根 + 462 词（或先按 10 词根 × 5 批分批审校）须由人工审核确认词根—单词构词关系真实可信（`word_components` 无牵强附会），记录 `reviewedBy`、`reviewReference`、`reviewedAt` 后，通过可复现脚本导出 `etyra-seed-package` v1 JSON，经 `SeedPackageLoader` + 隔离 SQLite `SeedImporter` 验证零错误后再打包进应用。

---

## 4. 建议推进方式（小步快跑、零返工）

- **Pilot 批次（推荐第一步）**：先从 50 词根中抽取 **前 5–10 个高频词根（约 60–100 个 Bucket A 词）**，完成来源署名核定 + 中英释义对齐 + 人工审校签核，跑通端到端 `etyra-seed-package` v1 JSON 导出 → `SeedPackageLoader` 校验 → 真机导入体验；确认体验与审校效率后，再按 10 词根/批滚动补齐全部 50 词根（~462 词）。

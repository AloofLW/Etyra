# Etyra v0.1 Pilot 审校核对包（Batch 1：5 词根 + 74 关联词）

> 状态：**待人工审校签核**（所有来源与词条当前均保持 `pending_review` / `candidate_only`，**未导入 SQLite**）。
> 逐词明细表见 `docs/V0_1_PILOT_WORDS_BATCH1.csv`（共 74 行，100% 开放许可候选来源，零 Cambridge/受限词典条目）。

---

## 1. 开放许可规范来源台账（待你确认 `approved_for_redistribution`）

按 ADR-025 与 ADR-029，`SeedPackageLoader` 对 CC BY / CC BY-SA 来源强制校验非空 `attributionText` 且要求同一 `source_id` 唯一规范定义。请核定以下 5 条来源：

| `source_id` | 标题与版本 | 许可（`licenseName`） | 规范署名文本（`attributionText`） | 当前状态 |
| --- | --- | --- | --- | --- |
| `SRC-WIKTIONARY` | English Wiktionary | `CC BY-SA 4.0` | `English Wiktionary contributors (https://en.wiktionary.org/), licensed under CC BY-SA 4.0.` | `pending_user_approval` |
| `SRC-WIKTIONARY-TRANS` | English Wiktionary Translations | `CC BY-SA 4.0` | `English Wiktionary contributors (https://en.wiktionary.org/), licensed under CC BY-SA 4.0.` | `pending_user_approval` |
| `SRC-KAIKKI-WIKT` | Kaikki English (Wiktextract / Wiktionary) | `CC BY-SA 4.0` | `Kaikki.org / English Wiktionary contributors (https://kaikki.org/dictionary/English/), licensed under CC BY-SA 4.0.` | `pending_user_approval` |
| `SRC-OEWN-2024` | Open English WordNet 2024 Edition | `CC BY 4.0` | `Open English WordNet 2024 Edition (https://en-word.net/), licensed under CC BY 4.0; derived from Princeton WordNet.` | `pending_user_approval` |
| `SRC-OEWN-2025` | Open English WordNet 2025 Edition | `CC BY 4.0` | `Open English WordNet 2025 Edition (https://en-word.net/), licensed under CC BY 4.0; derived from Princeton WordNet.` | `pending_user_approval` |

---

## 2. Pilot 5 个词根审校表（待确认必填字段与 `approved`）

| `id` | `lemma`（提案） | `displayForm`（提案） | `language`（提案） | `meaning`（来自 Muse 草稿） | Wiktionary 定位（`source_locator`） | 关联 Bucket A 词数 | 审校决定 |
| --- | --- | --- | --- | --- | --- | ---: | --- |
| `RC-123` | `sta` | `sta- / stat-` | `Latin` | 站立（拉丁 *stāre*） | `https://en.wiktionary.org/wiki/stable` | 23 | `pending_review` |
| `RC-089` | `ven` | `ven- / vent-` | `Latin` | 来（拉丁 *venīre*） | `https://en.wiktionary.org/wiki/adventure` | 14 | `pending_review` |
| `RC-006` | `ced` | `ced- / cess-` | `Latin` | 去；走（拉丁 *cēdere*） | `https://en.wiktionary.org/wiki/precede` | 11 | `pending_review` |
| `RC-010` | `fac` | `fac- / fact- / fic-` | `Latin` | 做；制造（拉丁 *facere*） | `https://en.wiktionary.org/wiki/effect` | 15 | `pending_review` |
| `RC-017` | `leg` | `leg- / lect-` | `Latin` | 读；选择（拉丁 *legere*） | `https://en.wiktionary.org/wiki/legible` | 11 | `pending_review` |

---

## 3. 74 个 Bucket A 关联单词审校清单

完整 74 行见 `docs/V0_1_PILOT_WORDS_BATCH1.csv`，包含以下核对列：
- `root_id` / `root_form`、`word_id` / `headword` / `part_of_speech`
- `oewn_sense_id` / `oewn_en_definition_candidate`（来自开放许可 `docs/OEWN_SENSE_CANDIDATES.csv`）
- `muse_zh_draft`（来自 Muse 工作簿中文草稿）
- `word_source_id` / `component_role` / `component_relation_type` / `component_source_locator`
- `human_review_decision`（默认 `pending_review`）与 `reviewer_note`

### 审校核对要点
1. **中英义项一致**：确认 `oewn_en_definition_candidate` 与 `muse_zh_draft` 表达的是同一常见高中词义（若 OEWN 候选匹配到偏僻义项，可在 `reviewer_note` 标出需换义项或微调）。
2. **构词关系可信**：确认该单词与对应词根存在真实历史词源联系，非牵强拼写巧合。
3. **签核方式**：你可以在审阅完本文件与 `docs/V0_1_PILOT_WORDS_BATCH1.csv` 后，直接回复对话 01：
   - 确认 5 条来源可标记为 `approved_for_redistribution`；
   - 确认 5 个词根与 74 词中需修改/剔除的条目（若有），以及签核人署名（`reviewedBy`，例如你的名字/代号）。
   - 收到你的明确签核后，对话 01 将仅对 `approved` 项生成 `etyra-seed-package` v1 JSON，并用 `SeedPackageLoader` + 隔离 SQLite `SeedImporter` 完成全量校验。

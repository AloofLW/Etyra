# ET-10D Batch 5 延后缺口开放许可补齐审校报告

> 状态：**已人工签核（`approved`，审校人 `LovMus`，时间 `2026-12-12T13:15:35Z`）**；本报告由 `tools/content/build_batch5_gaps_review.py` 只读生成，**0 字复制自 Cambridge 等受限词典**，全部候选均严格溯源至 OEWN 2024/2025（CC BY 4.0）、COW 1.1（CC BY 4.0）或 English Wiktionary / Kaikki（CC BY-SA 4.0）。

## 1. 缺口补齐统计

| 批次 / 分层 | 待签核数 | 说明 |
| --- | ---: | --- |
| 当前已封版基线（v0.3 `main`） | **109 词根 / 5095 词** | 缺少 `X` 首字母词及部分核心虚词（`I`/`he`/`the`/`in`） |
| **Tier A**：补充 OEWN 文件补齐精确英文义项 | **256** | 原 Batch 4 已有开放中文释义，本次关联 `OEWN_SUPPLEMENT / HISTORICAL_2020 / RELATION` 补齐精确英文释义（含 **`x-ray`**，补齐 26/26 A–Z 满格！并人工修正 `garbage`/`idiom`/`jog`/`scissors`/`windy` 5 条精确义项） |
| **Tier C**：基础核心虚词/高频词（含 `I`、`he`、`the`、`in`） | **22** | 来自本地 `CURATED_*_PILOT.csv` 编辑中文草稿 + Kaikki/Wiktionary CC BY-SA 4.0 英文义项 |
| **Tier D**：原 `attach_to` 独立有效词（`biologist`/`math`/`mom` 等） | **14** | 均为独立高频词条，保留各自稳定 ID，不错误合并 |
| **Batch 5 合计新增零污染开放许可词条** | **292** | 签核后总词库达 **109 词根 / 5387 词**，A–Z 26 字母覆盖：**26/26 全满** |
| 仍严格隔离延后项（不导入） | 380 | 含 228 条 Cambridge 来源词（严守不把未审 COW 噪音批量当正式释义的规则）、真正 `exclude` 项及无本地开放中文项 |

### 仍保留隔离的条目原因

- `deferred_cambridge_needs_curated_zh`：228 条
- `deferred_empty_zh_no_curated`：23 条
- `deferred_excluded_disposition`：112 条
- `deferred_local_oewn_sense_mismatch`：2 条
- `deferred_unresolved_tier_a`：15 条

## 2. Tier C 全部基础核心词清单（共 22 条，重点含 `I` / `he` / `the` / `in`）

| 单词 | 词性 | 英文释义（Wiktionary / Kaikki） | 中文释义草稿 | 来源文件 |
| --- | --- | --- | --- | --- |
| **bacteria** | `noun` | plural of bacterium | 细菌 | `curated_pilot:CURATED_UNTRANSLATED_PILOT.csv` |
| **could** | `verb` | conditional of can | 可能 | `curated_pilot:CURATED_MAIN_GAP_PILOT.csv` |
| **else** | `adv` | Otherwise, if not. | 否则 | `curated_pilot:CURATED_COMMON_GAP_PILOT.csv` |
| **everyone** | `pron` | Every individual in a set; every person. | 每个人；所有人 | `curated_pilot:CURATED_FUNCTION_WORD_PILOT.csv` |
| **he** | `pron` | A person who identifies as male, or animal already known or implied. | 他 | `curated_pilot:CURATED_FUNCTION_WORD_PILOT.csv` |
| **him** | `pron` | A masculine pronoun; he as a grammatical object. | 他 | `curated_pilot:CURATED_SUPPLEMENT_FUNCTION_PILOT.csv` |
| **I** | `pron` | The speaker or writer, referred to as the grammatical subject, of a sentence. | 我 | `curated_pilot:CURATED_COMMON_FUNCTION_PILOT.csv` |
| **in** | `prep` | Used to indicate location, inclusion, or position within spatial, temporal or abstract limits. | 在……里面 | `curated_pilot:CURATED_COMMON_FUNCTION_PILOT.csv` |
| **into** | `prep` | To or towards the inside of. | 进入；到……里面 | `curated_pilot:CURATED_FUNCTION_WORD_PILOT.csv` |
| **its** | `det` | Belonging to it. | 它的 | `curated_pilot:CURATED_SUPPLEMENT_FUNCTION_PILOT.csv` |
| **itself** | `pron` | it; A thing as the object of a verb or preposition that also appears as the subject | 它自己 | `curated_pilot:CURATED_COMMON_GAP_PILOT.csv` |
| **might** | `verb` | Used to indicate conditional or possible actions; would perhaps/maybe. | 可能；也许 | `curated_pilot:CURATED_COMMON_GAP_PILOT.csv` |
| **onto** | `prep` | Arriving upon or on top of (speaking of a physical or metaphorical movement). | 到……上面 | `curated_pilot:CURATED_FUNCTION_WORD_PILOT.csv` |
| **shall** | `verb` | Used in questions with the first person singular or plural to suggest a possible future action. | 要不要；好吗 | `curated_pilot:CURATED_MAIN_GAP_PILOT.csv` |
| **the** | `article` | Used before a noun phrase, including a simple noun | 定冠词；表示特指 | `curated_pilot:CURATED_COMMON_GAP_PILOT.csv` |
| **theirs** | `pron` | That or those belonging to them; the possessive case of they, used without a following noun. | 他们的；她们的；它们的 | `curated_pilot:CURATED_SUPPLEMENT_FUNCTION_PILOT.csv` |
| **unless** | `conj` | Except on a specified condition; if not. | 除非；如果不 | `curated_pilot:CURATED_FUNCTION_WORD_PILOT.csv` |
| **upon** | `prep` | alternative to on in most, though not all, prepositional uses. | 在……上 | `curated_pilot:CURATED_COMMON_GAP_PILOT.csv` |
| **whereby** | `adv` | By which. | 借以；凭此 | `curated_pilot:CURATED_MAIN_GAP_PILOT.csv` |
| **whom** | `pron` | What person or people; which person or people. | 谁 | `curated_pilot:CURATED_SUPPLEMENT_FUNCTION_PILOT.csv` |
| **would** | `verb` | A modal verb, the subjunctive of will; usually followed by a bare infinitive. | 愿意……吗 | `curated_pilot:CURATED_MAIN_GAP_PILOT.csv` |
| **yours** | `pron` | That or those belonging to you; the possessive second-person singular pronoun used without a following noun. | 你的 | `curated_pilot:CURATED_SUPPLEMENT_FUNCTION_PILOT.csv` |

## 3. Tier D 全部独立高频词清单（共 14 条）

| 单词 | 词性 | OEWN/Kaikki 英文释义 | 中文释义 | 来源 |
| --- | --- | --- | --- | --- |
| **biologist** | `n` | (biology) a scientist who studies living organisms | 生物学家 | `SRC-WIKTIONARY-TRANS` |
| **criteria** | `n` | A set of criteria. | 标准（criterion 的复数） | `SRC-OEWN-2025` |
| **descendent** | `adj+n` | going or coming down | 下降的 | `SRC-OEWN-2025` |
| **grammatical** | `a` | of or pertaining to grammar | 语法的 | `SRC-OEWN-2024` |
| **id** | `n` | a card or badge used to identify the bearer | 身份证件；身份证明 | `SRC-OEWN-2025` |
| **ma** | `n` | informal terms for a mother | 妈妈 | `SRC-OEWN-2024` |
| **math** | `n` | a science (or group of related sciences) dealing with the logic of quantity and shape and arrangement | 数学 | `SRC-OEWN-2024` |
| **mom** | `n` | informal terms for a mother | 妈妈 | `SRC-OEWN-2024` |
| **morphological** | `a` | relating to or concerned with the morphology of plants and animals | 形态的 | `SRC-OEWN-2024` |
| **mum** | `n` | informal terms for a mother | 妈妈 | `SRC-OEWN-2024` |
| **numeral** | `a` | a symbol used to represent a number | 数字的 | `SRC-WIKTIONARY-TRANS` |
| **pant** | `n` | (usually in the plural) a garment extending from the waist to the knee or ankle, covering each leg separately | 裤子 | `SRC-OEWN-2024` |
| **plow** | `n+v` | a farm tool having one or more heavy blades to break the soil and cut a furrow prior to sowing | 犁 | `SRC-WIKTIONARY-TRANS` |
| **telecommunication** | `n` | (often plural) the branch of electrical engineering concerned with the technology of electronic communication at a distance | 电信；电讯 | `SRC-WIKTIONARY-TRANS` |

## 4. Tier A 非精确 sense ID 回退抽查（仅剩 5 条，其余 251 条均为精确或人工核定 `oewn_sense_id`）

| 单词 | 词性 | 匹配方式 | 英文释义 | 中文释义 |
| --- | --- | --- | --- | --- |
| **infer** | `v` | `oewn_cid_pos` | reason by deduction; establish by deduction | 推断 |
| **liberation** | `n` | `oewn_cid_pos` | the attempt to achieve equal rights or status | 解放 |
| **madam** | `n` | `oewn_cid_pos` | a woman of refinement | 太太；夫人 |
| **mercy** | `n` | `oewn_cid_pos` | leniency and compassion shown toward offenders by a person or agency charged with administering justice | 仁慈 |
| **saying** | `n` | `oewn_cid_pos` | a word or phrase that particular people use in particular situations | 谚语；说法 |

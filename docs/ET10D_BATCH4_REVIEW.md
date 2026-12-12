# ET-10D Batch 4 开放许可高频大词库审校报告（冲刺 5,000+）

> 状态：**已人工签核（`approved`，审校人 `LovMus`，时间 `2026-12-12T12:45:08Z`）**；本报告由 `tools/content/build_batch4_words_review.py` 只读生成，未修改 `outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx`，未导入任何词条。

## 1. 规模与合规统计

| 指标 | 数量 | 说明 |
| --- | ---: | --- |
| 已上线基线（Pilot + Batch 2 + Batch 3） | **109 词根 / 811 词** | 全部由 `LovMus` 签核，100% 开放许可 |
| Muse 剩余未入库候选总计 | 4956 | 扣除已入库 811 词 |
| **Batch 4 待签核纯开放许可新词** | **4284** | 0 条受限词典来源，含中英文释义与完整开放来源 |
| **签核导入后总正式词库规模** | **109 词根 / 5095 词** | 正式跨过 **5,000+ 高中词库目标** |
| 自动剔除 / 延后保留缺口 | 672 | Cambridge/空释义/exclude/attach_to/缺本地开放英文释义，绝不混入正式包 |

### 开放许可来源分布（待签核）

- `SRC-KAIKKI-WIKT`：**75** 条
- `SRC-OEWN-2024`：**3796** 条
- `SRC-OEWN-2025`：**1** 条
- `SRC-WIKTIONARY-TRANS`：**412** 条

### 英文义项匹配精度（待签核）

- `curated_open_sense`：**12** 条
- `exact_kaikki_sense_id`：**14** 条
- `exact_oewn_sense_id`：**4112** 条
- `kaikki_first_fallback`：**2** 条
- `kaikki_pos_match`：**46** 条
- `oewn_usage_note_quoted`：**98** 条

### 自动剔除 / 延后原因明细

- `deferred_attach_to_disposition`：14 条
- `deferred_empty_zh`：44 条
- `deferred_excluded_disposition`：113 条
- `deferred_missing_open_en_def`：273 条
- `deferred_non_open_word_source`：228 条

## 2. 结构性边界检查

- **Batch 4 内部大小写同形词对**：**0** 组（`无`）
- **非 `a-z` 首字母词条**：**0** 条
- **非精确 sense ID 回退匹配总数**：**48** 条（其中 `kaikki_pos_match`: 46、`kaikki_first_fallback`: 2、`oewn_pos_first_fallback`: 0、`wiktionary_usage_note_quoted`: 0）

### 全部非精确回退条目明细（供重点复核）

| 单词 | 词性 | 匹配方式 | 英文释义候选 | 中文释义草稿 |
| --- | --- | --- | --- | --- |
| **against** | `prep` | `kaikki_pos_match` | Contrary to; in conflict with. | 反对；与……对抗 |
| **and** | `conj` | `kaikki_pos_match` | As a coordinating conjunction; expressing two elements to be taken together or in addition to each other. | 和；与 |
| **as** | `prep` | `kaikki_pos_match` | Introducing a basis of comparison, with an object in the objective case. | 作为；以……身份 |
| **beside** | `prep` | `kaikki_pos_match` | Next to; at the side of. | 在……旁边 |
| **café** | `n` | `kaikki_pos_match` | A coffee shop; an establishment selling coffee and sometimes other non-alcoholic beverages, simple meals or snacks, with a facility to consume them on the premises. | 咖啡馆 |
| **circa** | `prep` | `kaikki_pos_match` | Synonym of around, about, approximately, particularly used with historical dating. | 大约 |
| **during** | `prep` | `kaikki_pos_match` | For all of a given time interval; throughout; in; pending. | 在……期间 |
| **for** | `prep` | `kaikki_pos_match` | So (that), in order to. | 给；为了 |
| **from** | `prep` | `kaikki_pos_match` | Used to indicate a starting point or initial reference. | 从；自 |
| **himself** | `pron` | `kaikki_pos_match` | The subject or non-reflexive object of a predicate; he (used of upper-class gentlemen, or sarcastically, of men who imagine themselves to be more important than others) | 他自己；他本人 |
| **how** | `r` | `kaikki_first_fallback` | Used to state that something is in a certain way or state. | 怎样；如何 |
| **if** | `conj` | `kaikki_pos_match` | Supposing that; used with past or past perfect subjunctive to indicate a counterfactual or hypothetical condition. | 如果 |
| **myself** | `pron` | `kaikki_pos_match` | Me, as direct or indirect object the speaker as the object of a verb or preposition, when the speaker is also the subject. | 我自己 |
| **of** | `prep` | `kaikki_pos_match` | Expressing composition, substance. | 的 |
| **or** | `conj` | `kaikki_pos_match` | Used in between two numbers to denote a range between them. | 或者；还是 |
| **per** | `prep` | `kaikki_pos_match` | According to. | 每 |
| **she** | `pron` | `kaikki_pos_match` | The female (typically) person or animal previously mentioned or implied. | 她 |
| **should** | `v（情态）` | `kaikki_first_fallback` | Something that ought to be the case as opposed to already being the case. | 应该；应该会；可能会 |
| **since** | `conj` | `kaikki_pos_match` | From the time that. | 自从……以来 |
| **something** | `pron` | `kaikki_pos_match` | An uncertain or unspecified thing; one thing. | 某事；某物 |
| **than** | `prep` | `kaikki_pos_match` | Introduces a comparison, and is associated with comparatives, and with words such as more, less, and fewer. Typically, it seeks to measure the force of an adjective or similar description between two predicates. | 比 |
| **that** | `pron` | `kaikki_pos_match` | The thing, person, idea, quality, event, action, or time indicated or understood from context, especially if more remote geographically, temporally or mentally than one designated as "this", or if expressing distinction. | 那 |
| **they** | `pron` | `kaikki_pos_match` | The opponents of the side which is keeping score. | 他们 |
| **to** | `prep` | `kaikki_pos_match` | Used more-or-less idiomatically with various verbs: keep to the left, agree to the proposal, attend to the matter, etc. See the individual entries. | 到 |
| **toward** | `prep` | `kaikki_pos_match` | Located close to; near (a time or place). | 朝；向 |
| **until** | `conj` | `kaikki_pos_match` | Before (a condition becoming true). | 直到……为止；直到……时 |
| **via** | `prep` | `kaikki_pos_match` | By way of; passing through. | 经由；途经 |
| **we** | `pron` | `kaikki_pos_match` | Everyone being addressed. | 我们 |
| **what** | `pron` | `kaikki_pos_match` | Anything that; all that; whatever. | 什么 |
| **whenever** | `conj` | `kaikki_pos_match` | Every time that. | 每当；每次……时 |
| **whereas** | `conj` | `kaikki_pos_match` | In contrast; whilst on the contrary; although. | 然而；而 |
| **whether** | `conj` | `kaikki_pos_match` | Indicates doubt between possibilities (usually with correlative or). | 是否 |
| **which** | `pron` | `kaikki_pos_match` | In a restrictive relative clause, referring to a noun previously mentioned. | 哪一个；哪些 |
| **with** | `prep` | `kaikki_pos_match` | Used to add supplemental information, especially to indicate simultaneous happening, or immediate succession or consequence. | 和……一起；同 |
| **without** | `prep` | `kaikki_pos_match` | Not doing or not having done something. | 没有；不具有 |
| **you** | `pron` | `kaikki_pos_match` | The people spoken, or written to, as an object. | 你 |
| **chopsticks** | `n` | `kaikki_pos_match` | plural of chopstick | 筷子 |
| **her** | `det` | `kaikki_pos_match` | Belonging to her (belonging to that female person or animal, or in poetic or old-fashioned language that ship, city, season, etc). | 她的；她 |
| **hers** | `pron` | `kaikki_pos_match` | That or those belonging to her; the possessive case of she, used without a following noun. | 她的 |
| **his** | `det` | `kaikki_pos_match` | Belonging to him. | 他的；他的 |
| **my** | `det` | `kaikki_pos_match` | First-person singular possessive determiner. See Appendix:Possessive#English. | 我的 |
| **ours** | `pron` | `kaikki_pos_match` | That or those belonging to us. | 我们的 |
| **their** | `det` | `kaikki_pos_match` | Belonging to, from, of, or relating to, them (plural). | 他们的；她们的；它们的 |
| **them** | `pron` | `kaikki_pos_match` | Those ones. | 他们；她们；它们 |
| **these** | `det` | `kaikki_pos_match` | plural of this | 这些 |
| **those** | `det` | `kaikki_pos_match` | plural of that | 那些 |
| **whose** | `det` | `kaikki_pos_match` | Of whom, belonging to whom. | 谁的 |
| **your** | `det` | `kaikki_pos_match` | Belonging to you; of you; related to you (singular; one owner). | 你的 |

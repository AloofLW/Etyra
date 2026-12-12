# ET-10D Batch 3 开放许可词根与关联词审校报告

> 状态：**已人工签核（`approved`，审校人 `LovMus`，时间 `2026-12-12T11:32:48Z`）**；本报告由 `tools/content/build_batch3_roots_review.py` 只读生成，未修改 `outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx`，未导入任何词条。

## 1. 规模与合规统计

| 指标 | 数量 | 说明 |
| --- | ---: | --- |
| 已上线 v0.1 基线 | 50 词根 / 446 词 | `pilot_batch1` + `core_batch2`（`LovMus` 已签核） |
| Batch 3 待签核新词根 | **59**（总剩余 59，延后 0） | 全部来自 `SRC-WIKTIONARY`（CC BY-SA 4.0），0 条受限词典链接 |
| Batch 3 待签核关联词（新 59 词根） | **291** | 100% 开放许可（OEWN CC BY 4.0 / Wiktionary CC BY-SA 4.0 / Kaikki） |
| Batch 3 待签核补齐词（已有 50 词根） | **74** | 补齐首批 50 词根中其余开放许可合规派生词 |
| **Batch 3 合计新增（去重词条）** | **59 词根 / 365 词** | 签核导入后总库达 **109 词根 / 811 词** |
| 本批自动剔除/延后条目 | 97 | 含 Cambridge 等受限来源、exclude/attach_to 处置或缺少本地开放英文释义，绝不混入正式包 |

### 英文义项匹配精度（待签核条目）

- `curated_oewn_sense_id`：**9** 条
- `exact_oewn_sense_id`：**332** 条
- `oewn_pos_first_fallback`：**15** 条
- `oewn_usage_note_quoted`：**9** 条

### 自动剔除 / 延后原因明细

- `deferred_attach_to_disposition`：1 条
- `deferred_excluded_disposition`：15 条
- `deferred_missing_open_en_def`：14 条
- `deferred_non_open_component_locator`：18 条
- `deferred_non_open_word_source`：49 条

## 2. 待人工重点复核的非精确义项匹配（Fallback 列表）

共 **33** 条待签核词条未通过精确 `oewn_sense_id` 命中（采用同词性首选或 Kaikki/引用匹配），请重点核对中英文释义是否匹配：

| 范围 | Root | 单词 | 词性 | 匹配方式 | 英文释义候选 | 中文释义草稿 |
| --- | --- | --- | --- | --- | --- | --- |
| new_root | `RC-091` (cult) | **cultivate** | `v` | `curated_oewn_sense_id` | promote the growth of | 培养 |
| new_root | `RC-119` (cur) | **curious** | `a` | `oewn_pos_first_fallback` | eager to investigate and learn or learn more (sometimes about others' concerns) | 好奇的 |
| new_root | `RC-069` (curr) | **currency** | `n` | `curated_oewn_sense_id` | the metal or paper medium of exchange that is presently used | 货币 |
| existing_root_fill | `RC-011` (fer) | **difference** | `n` | `oewn_pos_first_fallback` | the quality of being unlike or dissimilar | 差别 |
| new_root | `RC-069` (curr) | **discourse** | `n` | `oewn_pos_first_fallback` | an extended communication (often interactive) dealing with some particular topic | 话语 |
| new_root | `RC-121` (don) | **donor** | `n` | `oewn_pos_first_fallback` | person who makes a gift of property | 捐赠者 |
| new_root | `RC-093` (flu) | **flux** | `n` | `oewn_pos_first_fallback` | in constant change | 波动 |
| new_root | `RC-094` (habit) | **inhibit** | `v` | `oewn_pos_first_fallback` | prohibit, forbid, or prevent from doing something | 抑制 |
| new_root | `RC-081` (nov) | **innovation** | `n` | `oewn_pos_first_fallback` | the act of starting something for the first time; introducing something new | 创新 |
| new_root | `RC-090` (volv) | **involve** | `v` | `curated_oewn_sense_id` | contain as a part | 涉及 |
| existing_root_fill | `RC-117` (lev) | **leverage** | `v` | `oewn_pos_first_fallback` | provide with leverage | 利用 |
| new_root | `RC-080` (liter) | **literature** | `n` | `curated_oewn_sense_id` | creative writing of recognized artistic value | 文学 |
| new_root | `RC-071` (mater) | **matrix** | `n` | `curated_oewn_sense_id` | (mathematics) a rectangular array of quantities or expressions set out by rows and columns; treated as a single element and manipulated according to rules | 矩阵 |
| new_root | `RC-071` (mater) | **matter** | `n` | `oewn_pos_first_fallback` | that which has mass and occupies space | 物质 |
| new_root | `RC-023` (mort) | **mortality** | `n` | `curated_oewn_sense_id` | the ratio of deaths in an area to the population of that area; expressed per 1000 per year | 死亡率 |
| new_root | `RC-023` (mort) | **mortgage** | `n` | `oewn_pos_first_fallback` | a conditional conveyance of property as security for the repayment of a loan | 抵押贷款 |
| new_root | `RC-068` (nomin) | **nominal** | `a` | `curated_oewn_sense_id` | existing in name only | 名义上的 |
| new_root | `RC-069` (curr) | **occurrence** | `n` | `oewn_pos_first_fallback` | an event that happens | 事件 |
| new_root | `RC-113` (ori) | **orient** | `v` | `curated_oewn_sense_id` | determine one's position with reference to another point | 确定方向 |
| new_root | `RC-115` (put) | **reputation** | `n` | `oewn_pos_first_fallback` | the general estimation that the public has for a person | 名声 |
| existing_root_fill | `RC-064` (sens) | **sensitivity** | `n` | `oewn_pos_first_fallback` | the ability to respond to physical stimuli or to register small physical amounts or differences | 灵敏度 |
| existing_root_fill | `RC-123` (sta) | **station** | `n` | `oewn_pos_first_fallback` | a facility equipped with special equipment and personnel for a particular purpose | 站 |
| new_root | `RC-070` (terr) | **terrace** | `n` | `oewn_pos_first_fallback` | usually paved outdoor area adjoining a residence | 露台 |
| new_root | `RC-070` (terr) | **territory** | `n` | `curated_oewn_sense_id` | the geographical area under the jurisdiction of a sovereign state | 领土 |
| new_root | `RC-002` (aud) | **audible** | `a` | `oewn_usage_note_quoted` | heard or perceptible by the ear | 听得见的 |
| new_root | `RC-063` (civ) | **civilisation** | `n` | `oewn_usage_note_quoted` | a society in an advanced state of social development (e.g., with complex legal and political and religious organizations) | 文明 |
| existing_root_fill | `RC-009` (duc) | **conduce** | `v` | `oewn_usage_note_quoted` | be conducive to | 有助于 |
| new_root | `RC-030` (rupt) | **erupt** | `v` | `oewn_usage_note_quoted` | become active and spew forth lava and rocks | 爆发 |
| new_root | `RC-023` (mort) | **mortal** | `a+n` | `oewn_usage_note_quoted` | subject to death | 终有一死的 |
| new_root | `RC-028` (ped) | **pedestrian** | `n` | `oewn_usage_note_quoted` | a person who travels by foot | 行人 |
| existing_root_fill | `RC-032` (script) | **scribe** | `n` | `oewn_usage_note_quoted` | someone employed to make written copies of documents and manuscripts | 抄写员 |
| new_root | `RC-104` (soci) | **socialism** | `n` | `oewn_usage_note_quoted` | a political theory advocating state ownership of industry | 社会主义 |
| existing_root_fill | `RC-032` (script) | **subscribe** | `v` | `oewn_usage_note_quoted` | receive or obtain regularly | 订阅 |

## 3. 全部 59 个新词根清单

| Root ID | 词根 | 语源 | 核心释义 | 合格关联词数 | Wiktionary 证据定位 | 状态 |
| --- | --- | --- | --- | ---: | --- | --- |
| `RC-002` | `aud-` | 拉丁语 | 听 | 5 | https://en.wiktionary.org/wiki/audible | `pending_human_review` |
| `RC-007` | `cred-` | 拉丁语 | 相信 | 3 | https://en.wiktionary.org/wiki/credit | `pending_human_review` |
| `RC-013` | `form-` | 拉丁语 | 形状；形成 | 8 | https://en.wiktionary.org/wiki/formation | `pending_human_review` |
| `RC-023` | `mort-` | 拉丁语 | 死亡 | 3 | https://en.wiktionary.org/wiki/mortal | `pending_human_review` |
| `RC-028` | `ped-` | 拉丁语 | 足 | 2 | https://en.wiktionary.org/wiki/pedestrian | `pending_human_review` |
| `RC-030` | `rupt-` | 拉丁语 | 破；断裂 | 4 | https://en.wiktionary.org/wiki/interrupt | `pending_human_review` |
| `RC-035` | `tact-` | 拉丁语 | 触 | 2 | https://en.wiktionary.org/wiki/tact | `pending_human_review` |
| `RC-041` | `voc-` | 拉丁语 | 声音；嗓音 | 5 | https://en.wiktionary.org/wiki/vocal | `pending_human_review` |
| `RC-047` | `migr-` | 拉丁语 | 迁移；移动 | 4 | https://en.wiktionary.org/wiki/migrate | `pending_human_review` |
| `RC-059` | `loc-` | 拉丁语 | 地方；处所 | 5 | https://en.wiktionary.org/wiki/location | `pending_human_review` |
| `RC-060` | `memor-` | 拉丁语 | 记住；记忆 | 7 | https://en.wiktionary.org/wiki/memory | `pending_human_review` |
| `RC-061` | `oper-` | 拉丁语 | 工作；运作 | 7 | https://en.wiktionary.org/wiki/operation | `pending_human_review` |
| `RC-063` | `civ-` | 拉丁语 | 公民；市民 | 7 | https://en.wiktionary.org/wiki/civil  /  https://en.wiktionary.org/wiki/civic | `pending_human_review` |
| `RC-065` | `numer-` | 拉丁语 | 数字；数目 | 3 | https://en.wiktionary.org/wiki/numerical  /  https://en.wiktionary.org/wiki/number | `pending_human_review` |
| `RC-067` | `mar-` | 拉丁语 | 海 | 1 | https://en.wiktionary.org/wiki/marine | `pending_human_review` |
| `RC-068` | `nomin-` | 拉丁语 | 名字；提名 | 4 | https://en.wiktionary.org/wiki/nomination  /  https://en.wiktionary.org/wiki/nominate | `pending_human_review` |
| `RC-069` | `curr-` | 拉丁语 | 跑 | 8 | https://en.wiktionary.org/wiki/current | `pending_human_review` |
| `RC-070` | `terr-` | 拉丁语 | 土地 | 2 | https://en.wiktionary.org/wiki/terrain  /  https://en.wiktionary.org/wiki/territory | `pending_human_review` |
| `RC-071` | `mater-` | 拉丁语 | 母亲 | 3 | https://en.wiktionary.org/wiki/maternal | `pending_human_review` |
| `RC-074` | `spir-` | 拉丁语 | 呼吸 | 8 | https://en.wiktionary.org/wiki/spirit | `pending_human_review` |
| `RC-075` | `clud-` | 拉丁语 | 关闭 | 7 | https://en.wiktionary.org/wiki/include | `pending_human_review` |
| `RC-076` | `viv-` | 拉丁语 | 生命 | 7 | https://en.wiktionary.org/wiki/survive | `pending_human_review` |
| `RC-077` | `tempor-` | 拉丁语 | 时间 | 4 | https://en.wiktionary.org/wiki/temporary | `pending_human_review` |
| `RC-078` | `corp-` | 拉丁语 | 身体 | 4 | https://en.wiktionary.org/wiki/corporate | `pending_human_review` |
| `RC-079` | `liber-` | 拉丁语 | 自由 | 2 | https://en.wiktionary.org/wiki/liberty | `pending_human_review` |
| `RC-080` | `liter-` | 拉丁语 | 字母 | 4 | https://en.wiktionary.org/wiki/literature | `pending_human_review` |
| `RC-081` | `nov-` | 拉丁语 | 新 | 4 | https://en.wiktionary.org/wiki/novel | `pending_human_review` |
| `RC-085` | `sum-` | 拉丁语 | 拿取 | 7 | https://en.wiktionary.org/wiki/assume | `pending_human_review` |
| `RC-086` | `test-` | 拉丁语 | 见证 | 3 | https://en.wiktionary.org/wiki/contest | `pending_human_review` |
| `RC-087` | `trib-` | 拉丁语 | 给予；分配 | 7 | https://en.wiktionary.org/wiki/contribute | `pending_human_review` |
| `RC-090` | `volv-` | 拉丁语 | 滚动；转动 | 7 | https://en.wiktionary.org/wiki/evolve | `pending_human_review` |
| `RC-091` | `cult-` | 拉丁语 | 耕种；照料 | 6 | https://en.wiktionary.org/wiki/culture | `pending_human_review` |
| `RC-092` | `doc-` | 拉丁语 | 教 | 4 | https://en.wiktionary.org/wiki/doctor | `pending_human_review` |
| `RC-093` | `flu-` | 拉丁语 | 流动 | 5 | https://en.wiktionary.org/wiki/fluent | `pending_human_review` |
| `RC-094` | `habit-` | 拉丁语 | 居住；持有 | 7 | https://en.wiktionary.org/wiki/habit | `pending_human_review` |
| `RC-095` | `med-` | 拉丁语 | 医治 | 4 | https://en.wiktionary.org/wiki/medical | `pending_human_review` |
| `RC-096` | `medi-` | 拉丁语 | 中间 | 4 | https://en.wiktionary.org/wiki/medium | `pending_human_review` |
| `RC-097` | `merc-` | 拉丁语 | 贸易 | 4 | https://en.wiktionary.org/wiki/commerce | `pending_human_review` |
| `RC-100` | `opt-` | 拉丁语 | 选择 | 4 | https://en.wiktionary.org/wiki/option | `pending_human_review` |
| `RC-102` | `prim-` | 拉丁语 | 第一 | 7 | https://en.wiktionary.org/wiki/primary | `pending_human_review` |
| `RC-103` | `sect-` | 拉丁语 | 切 | 4 | https://en.wiktionary.org/wiki/section | `pending_human_review` |
| `RC-104` | `soci-` | 拉丁语 | 同伴 | 7 | https://en.wiktionary.org/wiki/social | `pending_human_review` |
| `RC-107` | `var-` | 拉丁语 | 不同 | 7 | https://en.wiktionary.org/wiki/various | `pending_human_review` |
| `RC-108` | `vict-` | 拉丁语 | 征服 | 4 | https://en.wiktionary.org/wiki/victory | `pending_human_review` |
| `RC-110` | `junct-` | 拉丁语 | 连接 | 4 | https://en.wiktionary.org/wiki/conjunction | `pending_human_review` |
| `RC-112` | `par-` | 拉丁语 | 准备 | 8 | https://en.wiktionary.org/wiki/compare | `pending_human_review` |
| `RC-113` | `ori-` | 拉丁语 | 升起 | 6 | https://en.wiktionary.org/wiki/origin | `pending_human_review` |
| `RC-115` | `put-` | 拉丁语 | 思考；计算 | 8 | https://en.wiktionary.org/wiki/compute | `pending_human_review` |
| `RC-119` | `cur-` | 拉丁语 | 照料 | 7 | https://en.wiktionary.org/wiki/accurate | `pending_human_review` |
| `RC-121` | `don-` | 拉丁语 | 给予 | 4 | https://en.wiktionary.org/wiki/donate | `pending_human_review` |
| `RC-122` | `flect-` | 拉丁语 | 弯曲 | 3 | https://en.wiktionary.org/wiki/reflect | `pending_human_review` |
| `RC-124` | `text-` | 拉丁语 | 编织 | 6 | https://en.wiktionary.org/wiki/text | `pending_human_review` |
| `RC-125` | `cycl-` | 希腊语 | 圆 | 4 | https://en.wiktionary.org/wiki/cycle | `pending_human_review` |
| `RC-128` | `lingu-` | 拉丁语 | 舌头；语言 | 4 | https://en.wiktionary.org/wiki/bilingual | `pending_human_review` |
| `RC-129` | `cogn-` | 拉丁语 | 知道 | 5 | https://en.wiktionary.org/wiki/recognize | `pending_human_review` |
| `RC-130` | `leg-` | 拉丁语 | 法律 | 8 | https://en.wiktionary.org/wiki/legal | `pending_human_review` |
| `RC-131` | `simil-` | 拉丁语 | 相似 | 4 | https://en.wiktionary.org/wiki/similar | `pending_human_review` |
| `RC-133` | `pop-` | 拉丁语 | 人民 | 3 | https://en.wiktionary.org/wiki/popular | `pending_human_review` |
| `RC-134` | `urb-` | 拉丁语 | 城市 | 3 | https://en.wiktionary.org/wiki/urban | `pending_human_review` |

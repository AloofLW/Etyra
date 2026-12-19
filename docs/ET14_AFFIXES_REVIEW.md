# ET-14 Batch 6 开放许可词缀与构词关系审校包

> **当前状态**：`approved`（已由 `LovMus` 于 `2026-12-19T10:32:45Z` 正式签核，导出为 `assets/seed/etyra_v0_5_affixes_batch6.json`）。

## 1. 摘要统计

- **精选词缀总数**：**50 个**（前缀 **17** 个 + 后缀 **33** 个）
- **词缀–单词构词关系总计**：**413 条**
- **覆盖既有已核验单词**：**409 个**（其中 **327 个**此前无词根拆解的单词将首次获得经核验的构词拆解；其余 **82 个**将形成“词根 + 词缀”完整组合拆解！）
- **严格质量与许可门禁**：
  - 100% 来源自本仓已锁定修订号（`oldid`）的 `docs/WIKTIONARY_MORPHOLOGY_CLUES.csv`（English Wiktionary，**CC BY-SA 4.0**）；
  - 仅采纳单词源章节（`Etymology`），自动排除全部 22 个 `docs/MORPHOLOGY_CROSS_SENSE_WARNINGS.csv` 同形跨义警示词；
  - 显式拆分为 `in-（否定）` 与 `in-（向内）` 避免义项混淆，并排除语源不透明的 `regret` / `difficulty` / `awkward` / `happen` / `cereal` / `scenery`；
  - 完整明细见 [ET14_AFFIXES_BATCH6.csv](file:///Users/lovmus/Developer/Etyra/docs/ET14_AFFIXES_BATCH6.csv)。

## 2. 前缀清单（Prefix）

| 稳定 ID | 形态 | 核心释义 | 关联词数 | 代表单词 |
| --- | --- | --- | ---: | --- |
| `affix.prefix.un` | **un-** | 否定、不、相反（加在形容词、副词或动词前） | 7 | unacceptable, uncertainty, unclear, unfair, unfortunately, unhappy |
| `affix.prefix.in_neg` | **in-（否定）** | 否定、不、非（常见于拉丁词源形容词或名词前） | 5 | incredible, independence, independent, inequality, insufficient |
| `affix.prefix.in_inward` | **in-（向内）** | 向内、进入、在……之中 | 4 | input, inside, insight, intake |
| `affix.prefix.im` | **im-** | 否定、不（in- 在 b/m/p 前的拼写变体） | 1 | impossible |
| `affix.prefix.re` | **re-** | 再次、回、重新 | 6 | react, recall, remind, remove, renew, review |
| `affix.prefix.dis` | **dis-** | 否定、相反、分离、去除 | 4 | disagree, disagreement, discard, dislike |
| `affix.prefix.over` | **over-** | 过度、越过、在……上方 | 4 | overlap, overlook, oversee, overwhelm |
| `affix.prefix.out` | **out-** | 向外、超出、胜过 | 4 | outbreak, outfit, outlet, outrage |
| `affix.prefix.under` | **under-** | 在……下、经历、不足 | 3 | undergo, understand, undertake |
| `affix.prefix.en` | **en-** | 使成为、使处于……之中 | 3 | enable, engage, enjoy |
| `affix.prefix.inter` | **inter-** | 在……之间、相互 | 2 | international, interview |
| `affix.prefix.mis` | **mis-** | 错误地、不当 | 1 | mistake |
| `affix.prefix.co` | **co-** | 共同、一起、互相 | 1 | cooperate |
| `affix.prefix.sub` | **sub-** | 在……之下、次级、近乎 | 1 | suburban |
| `affix.prefix.trans` | **trans-** | 跨越、转移、改变 | 1 | transplant |
| `affix.prefix.super` | **super-** | 超级、在……之上、超过 | 1 | supermarket |
| `affix.prefix.fore` | **fore-** | 在前、预先、事先 | 1 | forecast |

## 3. 后缀清单（Suffix）

| 稳定 ID | 形态 | 核心释义 | 关联词数 | 代表单词 |
| --- | --- | --- | ---: | --- |
| `affix.suffix.ion` | **-ion** | 名词后缀，表示动作、过程或结果 | 50 | abortion, acceleration, accommodation, addiction, affection, association |
| `affix.suffix.ation` | **-ation** | 名词后缀，表示行为、过程或状态 | 30 | adaptation, alteration, civilization, combination, computation, configuration |
| `affix.suffix.tion` | **-tion** | 名词后缀，表示行为、状态或结果 | 4 | absorption, induction, intervention, junction |
| `affix.suffix.ly` | **-ly** | 副词/形容词后缀，表示方式、程度或“具有……特征的” | 48 | absolutely, actively, bodily, briefly, carefully, certainly |
| `affix.suffix.er` | **-er** | 名词后缀，表示施动者、职业或器具 | 31 | container, dancer, defender, driver, engineer, farmer |
| `affix.suffix.or` | **-or** | 名词后缀，表示施动者、身份或器物 | 11 | actor, calculator, inspector, instructor, investigator, operator |
| `affix.suffix.al` | **-al** | 形容词/名词后缀，表示“属于……的、具有……性质的”或行为 | 29 | abdominal, chemical, classical, conditional, digital, ethical |
| `affix.suffix.ity` | **-ity** | 名词后缀，表示性质、状态或程度 | 24 | ability, capability, complexity, density, disability, diversity |
| `affix.suffix.ment` | **-ment** | 名词后缀，表示行为、手段或结果 | 18 | achievement, adjustment, advertisement, apartment, arrangement, commitment |
| `affix.suffix.ful` | **-ful** | 形容词/名词后缀，表示“充满……的”或“一……的量” | 15 | awful, careful, cheerful, colorful, faithful, handful |
| `affix.suffix.less` | **-less** | 形容词后缀，表示“没有……的、无……的” | 2 | endless, homeless |
| `affix.suffix.ive` | **-ive** | 形容词后缀，表示“具有……倾向或性质的” | 9 | administrative, aggressive, attractive, decisive, effective, excessive |
| `affix.suffix.ance` | **-ance** | 名词后缀，表示行为、性质或状态 | 9 | acceptance, accordance, acquaintance, alliance, appearance, assurance |
| `affix.suffix.ence` | **-ence** | 名词后缀，表示性质、状态或过程 | 8 | convergence, dependence, difference, existence, independence, interference |
| `affix.suffix.ness` | **-ness** | 名词后缀，加在形容词后表示性质或状态 | 8 | business, darkness, fitness, kindness, sadness, thickness |
| `affix.suffix.ic` | **-ic** | 形容词后缀，表示“与……有关的、具有……特征的” | 7 | athletic, democratic, demographic, photographic, psychiatric, romantic |
| `affix.suffix.ous` | **-ous** | 形容词后缀，表示“充满……的、具有……特征的” | 7 | dangerous, famous, marvelous, mysterious, nervous, numerous |
| `affix.suffix.ism` | **-ism** | 名词后缀，表示主义、学说、体系或现象 | 6 | capitalism, metabolism, nationalism, optimism, organism, racism |
| `affix.suffix.able` | **-able** | 形容词后缀，表示“能够……的、值得……的” | 5 | acceptable, desirable, profitable, remarkable, understandable |
| `affix.suffix.ize` | **-ize** | 动词后缀，表示“使成为、……化” | 4 | analyze, apologize, criticize, minimize |
| `affix.suffix.en` | **-en** | 动词/形容词后缀，表示“使变得……”或“由……制成的” | 5 | frighten, strengthen, tighten, widen, wooden |
| `affix.suffix.age` | **-age** | 名词后缀，表示集合、行为、结果或状态 | 5 | coverage, leverage, luggage, marriage, package |
| `affix.suffix.cy` | **-cy** | 名词后缀，表示性质、状态或职位 | 5 | accuracy, deficiency, efficiency, emergency, transparency |
| `affix.suffix.ary` | **-ary** | 形容词/名词后缀，表示“与……相关的”或场所/人 | 3 | legendary, revolutionary, secondary |
| `affix.suffix.ant` | **-ant** | 名词/形容词后缀，表示施动者或“处于……状态的” | 3 | accountant, resistant, servant |
| `affix.suffix.ian` | **-ian** | 名词/形容词后缀，表示“从事……的人”或“属于……的” | 3 | civilian, historian, physician |
| `affix.suffix.ship` | **-ship** | 名词后缀，表示身份、关系或状态 | 2 | citizenship, friendship |
| `affix.suffix.dom` | **-dom** | 名词后缀，表示领域、状态或身份 | 2 | freedom, kingdom |
| `affix.suffix.hood` | **-hood** | 名词后缀，表示身份、时期或群体 | 2 | likelihood, neighborhood |
| `affix.suffix.ify` | **-ify** | 动词后缀，表示“使成为、使……化” | 2 | justify, simplify |
| `affix.suffix.logy` | **-logy** | 名词后缀，表示“……学、……论” | 2 | ideology, sociology |
| `affix.suffix.ics` | **-ics** | 名词后缀，表示学科、技艺或理论体系 | 2 | linguistics, mathematics |
| `affix.suffix.ward` | **-ward** | 副词/形容词后缀，表示“朝向……方向” | 3 | afterward, backward, upward |

## 4. 签核方式

审校无误后，直接回复 **「签核 Batch 6」**（或指出需调整/剔除的词缀或单词），对话 01 将记录签核时间与审校人 `LovMus`，导出 `assets/seed/etyra_v0_5_affixes_batch6.json`、接入 `seed_bootstrap.dart` 并完成全量 6 包回归验证。

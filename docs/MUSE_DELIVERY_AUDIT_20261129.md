# Muse 词库总交付检查（2026-11-29）

## 检查结论

收到 `Etyra_总交付_20261129.xlsx`，原文件 SHA-256：`98cfd60b18904d9d5d8dd60bfb593c93a083e0a096663683826c2c60e267f88f`。本次完成全表结构和引用统计，以及重点条目抽查；**未完成逐条词源、释义、课标原件或版权审核，不批准导入或发布**。原件保存在本机 `outputs/etyra-muse-review-20261129/`，未纳入 Git；报告不包含词库正文。

## 已核实数量

| 项目 | 文件实际数量与范围 |
| --- | --- |
| 总词 | `words` 5,767 行，candidate_id 唯一；与现有 5,342 主候选和 425 补充候选的 ID 集合完全一致。该数量是候选集，不是 5,767 个已批准词条。 |
| 释义 | `senses` 5,735 行；`words` 中 5,721 行有中文释义、46 行为空。义项行数不等于单词数。 |
| 词根与关系 | `roots` 109 行；`word_components` 共 912 行、910 个不同单词。其中指向现有 roots 的为 910 行、908 个不同单词；另 2 行目标不存在于 roots。 |
| 412 项处置 | `disposition` 为 include 285、attach_to 14、exclude 113，合计 412；与 `words.disposition` 一致。这只是该 412 项的处置状态。 |
| 来源与问题 | `sources` 43 行；`issues` 2,410 行，其中 `open` 2,385 行、`pending_decision` 7 行。剩余状态为 `decided_by_agent` 10、`decided` 8；未逐条判断其严重程度或是否重复。 |
| 审核状态 | `words` 5,300 `candidate_only`、467 `decided_by_agent`；`senses` 5,334 `candidate_only`、401 `decided_by_agent`；`roots` 105 `unverified`、4 `decided_by_agent`；`word_components` 864 `unverified`、48 `decided_by_agent`。四表均无 `approved`；代理决定不是人工内容与许可批准。 |

## 优先修复项

1. **悬空构词引用**：`word_components!B122` 为 `RC-136`（connect），`word_components!B820` 为 `RC-105`（technical），均不在 `roots.component_id` 中。`issues` 的 `TOT-ISS-03` 已记录；后者提示已有词缀候选 `AC-030`，但具体组件类型、关联和证据仍须核实。不要静默创建词根或导入这两条关系。
2. **常用代词策略**：`words!I7` 将 `I` 标为 `exclude`，但其释义为“我”；`words!E2269` 的 `he` 为空。`issues` 中 `TOT-ISS-09` 也将 `I` 列为待重新决定项目。高中词汇学习的目标要求优先核定基础代词，不能因某一个词典缺少代词义项就直接认定其不应收录。
3. **14 个附加处置并非自动合并指令**：`disposition.attached_to` 使用文本而非稳定目标 ID，且可能有多个候选目标。包括 `biologist→biology`、`grammatical→grammar`、`morphological→morphology`、`numeral→number`、`telecommunication→communication` 等不同词性或含义的词；必须单独确认它们是交叉引用、派生关联，还是允许的同一词条变体。不得根据该列直接合并 ID、替换词义或迁移学习进度。
4. **来源及再分发**：`sources` 的再分发字段包含待定、仅查证或禁止再分发等状态，没有可凭此直接判定整包可分发的结论。`words` 中有 236 行主来源 ID 指向标为 `do_not_redistribute_pending` 的 Cambridge 来源（对应 `senses` 中也有 236 行；不能相加当作 472 个词）。这是来源标记统计，不单独证明是否复制了受保护文本；应逐项核对使用方式、授权、重写和替换来源。
5. **课标覆盖不能验收**：`coverage` 中 3,161 条标为镜像匹配、2,606 条标为未匹配；分母是候选词，不是课标全部条目，不能用作课标覆盖率。来源为未认证的 2025 镜像；表内 `TOT-ISS-07` / `TOT-ISS-11` 还记录镜像提取数与说明数的差异。须核实权威原件、范围、逐项映射和许可。
6. **保留全部未完成问题与来源版本**：问题表仍有大量 open 条目，来源台账存在同一 source_id 多版本及许可字段差异（文件 `stats` 已标 7 个来源 ID）。需核对具体来源版本、原始记录和冲突原因；不能只保留合并后的最新行就视为权利确认。

## 已执行的检查

- 逐表读取、统计状态及空字段，校验 `words`、`senses`、`roots`、`sources`、`issues`、`coverage` 和 `disposition` 的主 ID 唯一性。
- 检查所有单词引用、来源引用、`primary_sense_id` 对应单词；未发现悬空单词、悬空来源或错误主义项引用。检查 `word_components` 时发现上述 2 个悬空组件；`(candidate_id, component_id)` 无重复。
- 复核 412 项处置与 words 的一致性，按文件实际数据重算词根关联口径；全工作簿未见 Excel 公式或错误值。未执行数据修改、导入、构建或逐义项人工全量审校。
- 当前工具 `tools/content/check_muse_delivery.py` 面向七份指定 CSV；本次交付为多工作表、字段不同的 XLSX，不能不经映射直接用该工具声称验收通过。

## 交回 Muse 的修订要求

保留原始数据与稳定 ID，回交独立修订清单：补齐或明确排除两个悬空关系及其证据；重新提出 I/he 等基础功能词的处理方案；为 14 个 attach 记录提供目标稳定 ID 和关系类型，明确不应合并的派生词；列出全部 46 个空释义及处理；为 Cambridge 等受限来源逐项给出许可核验或可合法分发的替代来源；附权威课标逐项覆盖及未决项报告。所有未经确认的状态保持待审核，不要批量改为 approved。

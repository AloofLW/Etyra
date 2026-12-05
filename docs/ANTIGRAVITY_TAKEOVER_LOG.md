# Antigravity 接手进展与词库缺口清单（2026-11-29）

本文件记录 Antigravity 统一接手 Etyra 后的基线核验、独立完成项、词库机器复核结果以及需要用户/Muse 决定的阻塞项。本文件不包含任何词典正文或未授权内容。

## 1. 基线与环境核验

- **工作目录与分支**：`/Users/lovmus/Developer/Etyra`，当前分支 `feat/app-composition`；所有其他历史分支（共 11 个）相对 `feat/app-composition` 均无未合并提交；所有历史 worktree 与未跟踪 `outputs/` 目录均已原样保留。
- **Muse 原件校验**：`outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx` 存在且 SHA-256 为 `98cfd60b18904d9d5d8dd60bfb593c93a083e0a096663683826c2c60e267f88f`，与审计记录一致；未修改原件，未作为正式词库导入。
- **工具链实测**：Flutter `3.47.1` stable、Dart `3.13.1`；`.githooks/post-commit` 自动推送钩子处于启用状态。

## 2. 本轮独立完成项

### 2.1 可复现 XLSX 审计工具
- 新增 `tools/content/audit_muse_xlsx.py`（纯 Python 标准库，只读解析 `.xlsx`，支持 `--json` 输出），弥补现有 `tools/content/check_muse_delivery.py` 仅支持七份 CSV 的缺口。
- 已对 `Etyra_总交付_20261129.xlsx` 独立重算校验和、主表计数、悬空引用、空中文释义、14 项 `attach_to` 目标 ID 解析、43 个来源的再分发状态与多版本来源标记。

### 2.2 v0.1 真实离线学习闭环（Drift / SQLite）
- 新增 `lib/features/study/presentation/study_session_page.dart`：完整接入 `startStudySessionProvider`、`submitAnswerProvider`、`skipItemProvider`、`finishSessionProvider`、`abandonSessionProvider`，支持词根/单词两种模式与指定 `contentIds`，覆盖加载、诚实空态、启动失败重试、回忆/显示答案/反馈/跳过、防重复提交、写入失败保持位置与计数可重试、退出确认放弃会话及学习总结页；绝不回退演示数据，不虚报 FSRS 排程。
- 更新 `lib/features/roots/presentation/root_catalog_page.dart`：
  - 词根列表非空时提供真实 `开始词根学习` 入口；
  - 词根详情接入真实 `getLearningStateProvider`（展示学习阶段与次数，明确“已完成首轮”不代表长期掌握），移除“真实词根学习尚未接入”占位文案，提供 `开始学习此词根`、`学习关联单词` 入口，并支持点击关联单词跳转至 `WordCatalogDetailPage`。
- 更新 `lib/features/words/presentation/word_catalog_page.dart`：
  - 单词列表非空时提供真实 `开始单词学习` 入口；
  - 单词详情接入真实 `getLearningStateProvider` 与 `开始学习此单词` 入口，返回后自动刷新本地进度。
- 保留首屏（Tab 0）ADR-023 视觉基线与演示说明，待正式已审核词库导入后再切换首屏主入口。
- 新增 `test/widget/study_session_test.dart`（隔离内存 SQLite + `SeedImporter` 合成测试包），验证完整词根/单词学习闭环、SQLite 持久化与返回刷新、放弃会话确认、写入失败重试不泄露内部错误键、空库诚实空态、深色模式与 2x 动态字号。

## 3. Muse 词库复核结果与待用户/Muse 决定项

经 `python3 tools/content/audit_muse_xlsx.py` 复核，当前 4 张核心表 `approved` 数量均为 **0**，43 个来源中 **0 个**处于可正式再分发批准状态；以下事项必须由用户或 Muse 明确决定与补齐后方可进入正式导入：

1. **悬空构词引用（2 条）**
   - `word_components` 第 122 行：`connect` (`vocab-candidate-5a638a128ca67348f107`) → `RC-136`（`roots` 无此 ID，原注称 `nect` 暂不收）。
   - `word_components` 第 820 行：`technical` (`vocab-candidate-83e3b78f14e08cc5e0bf`) → `RC-105`（`roots` 无此 ID）。
   - **待决定**：是移除/挂起这两条关系，还是补齐有可靠来源与许可的词根/词缀记录？

2. **基础代词与高频功能词策略**
   - `I` (`vocab-candidate-de7d1b721a1e0632b7cf`) 被 `decided_by_agent` 标为 `exclude`（中文释义为“我”）。
   - 46 个空中文释义词中含大量高中核心功能词/代词/助动词：`he`, `him`, `its`, `yours`, `the`, `an`, `is`, `has`, `in`, `into`, `onto`, `upon`, `could`, `might`, `shall`, `would`, `else`, `everyone`, `itself`, `unless`, `whom`, `theirs` 等；此外 `mine` 当前仅有“矿”义。
   - **待决定**：确认基础代词与功能词全部纳入正式词表，并为 46 个空释义词逐条确认纳入/排除及可再分发来源。

3. **14 条 `attach_to` 处置的目标 ID 与语义分裂**
   - **目标不在 5,767 候选集内（2 条）**：`descendent → descendant`、`plow → plough`（无对应候选 ID）。
   - **目标指向两个独立候选 ID（1 条）**：`math → maths / mathematics`（分别对应 `vocab-candidate-acc017392425439be5e3` 与 `vocab-candidate-c90e097e46db1931c2fb`）。
   - **实为不同词性/词义的派生词（5 条）**：`biologist → biology`、`grammatical → grammar`、`morphological → morphology`、`numeral → number`、`telecommunication → communication`（不得直接合并 ID 或吞并学习记录）。
   - **屈折/缩写/非正式变体（6 条）**：`criteria → criterion`、`id → identification`、`ma/mom/mum → mother`、`pant → pants`。
   - **待决定**：明确哪些保留独立稳定 ID 并建立交叉引用/派生关系，哪些仅作主词条展示变体，以及缺失目标词（`descendant`/`plough`）是否补入候选。

4. **来源许可与再分发阻塞（核心导入门槛）**
   - 43 个来源的 `redistribution_decision` 分布：`do_not_redistribute_pending` 21、`verification_only_pending` 13、`conditional_pending` 3、`citation_only` 3、`verification_only` 1、`internal_crosscheck_only` 1、`do_not_use` 1；且有 **21 个** `source_id` 存在多版本合并（`variant_count > 1`）。
   - `SeedImporter` 按契约强制校验 `approvedForRedistribution`、人工审核人与可追溯许可，目前无法合法导入。
   - **待决定**：优先为 **v0.1 首批目标（约 50 个词根 + 300–500 个关联词）** 选定可离线再分发的合规来源方案（例如仅基于可合规署名/再分发的开放许可来源 + 原创审校中文释义，彻底剥离 Cambridge/Oxford/Etymonline 等受限版权词典正文），先跑通首批正式 seed，再分批推进 5,000+ 全量词库。

5. **7 条 `pending_decision` 词根抽样改判 & 课标原件**
   - `ISS-W2-05` 至 `ISS-W2-11`（`consider`, `casualty`, `compile`, `editor`, `enjoy`, `join`, `safely`）待用户定夺是否采纳新词根/改判（其中 `consider` 词源存在学术争议）。
   - 2025 版高中课标仍仅见未认证镜像，无法作为正式覆盖率验收依据；需明确目标适用课标版本与权威原件获取路径。

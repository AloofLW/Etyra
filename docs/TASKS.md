# 任务清单

> 2026-11-29（ADR-028）：用户决定在 Antigravity 中采用 **三对话协作**（`01 项目管理`、`02 前端`、`03 后端`）。协作边界与验收规则见 `AGENTS.md`、`docs/DEVELOPMENT_RULES.md` 和 `docs/DECISIONS.md`（ADR-028）；当前进度核对与 02/03 首批任务见下文“2026-11-29 进度核对与三对话首批任务”。

## 2026-12-05 进度核对与三对话任务（第一至四批已集成，Pilot 真机验收就绪）

以当前集成分支 `feat/app-composition`（已合并 `FE-01..FE-05`、`BE-01..BE-03`、ADR-029 provider 装配、ADR-030 记忆模型蓝图及 Pilot Batch 1 启动幂等引导导入）实际代码与本轮实测为准，**不沿用历史测试记录**：

### 实际进度核对（区分已实现 / 本轮已测试 / 待真机验收）
- **已实现（代码已落地并合入 `feat/app-composition`）**：
  - 工程与持久化基础：`AppDatabase`（v1 schema、10 张表、显式迁移入口）、`DriftContentRepository`、`DriftStudyRepository`、`DriftLearningStateRepository`、`SeedImporter`（来源/许可/审校人校验、单事务、幂等、拒降级与冲突覆盖）。
  - 离线词库包严格加载门禁（BE-01 / BE-03）：`SeedPackageLoader`（`lib/features/content_import/data/seed_package_loader.dart`）支持 `etyra-seed-package` v1 JSON 严格解析，强制阻断非 `approved` / 非 `verified` / 非 `approved_for_redistribution` / CC BY & CC BY-SA 缺失 `attributionText` / 空释义 / 悬空组件与例句 / 未知字段 / 非 JSON（含 `.xlsx`）；`SeedImporter` 同步兜底。
  - ADR-029 契约与 App 装配（BE-03 + 对话 01）：已实现 `CatalogOverview` / `GetCatalogOverview`、`ResumableSession` / `FindResumableSession` / `AbandonStaleSessions`（单事务幂等 + `finished_at = max(now, started_at)` 时钟回拨保护），并在 `lib/app/composition/providers.dart` 完成统一装配。
  - 真实离线浏览、学习闭环、双态首屏与跨重启恢复 UI（FE-01..FE-05）：Tab 0 已正式切换为 `CatalogHomePage`（`LearnerHomeView`），接入 `getCatalogOverviewProvider`、`abandonStaleSessionsProvider`、`findResumableSessionProvider` 与 `ResumableSessionPrompt`；`RootCatalogPage`、`WordCatalogPage`（含关联词根双向跳转）与 `StudySessionPage`（支持 `ResumableSession` 直接恢复）全线贯通；Tab 3 设置页诚实占位。
  - v0.2 记忆模型蓝图（ADR-030）：[docs/MEMORY_MODEL_SPEC.md](file:///Users/lovmus/Developer/Etyra/docs/MEMORY_MODEL_SPEC.md) 已冻结，按方案 A 排入 v0.2（ET-09）。
  - 完整 v0.1 正式开放许可词库包（均由 `LovMus` 签核，合计 **50 个拉丁词根 + 446 个单词 + 448 条构词关系**）：
    - `assets/seed/etyra_v0_1_pilot_batch1.json`（5 词根 + 73 词，SHA-256 `8f5a24fdd2ae2ce18fe76e3930b787be2deb2b2d5ef4fec120dc8e822b16f2a2`）；
    - `assets/seed/etyra_v0_1_core_batch2.json`（45 词根 + 373 词，SHA-256 `3d2bdf1ba1881c3207ba2510be92bedce5d329a1217e41d3f30837834efb45e8`）；
    - 两者均已声明于 `pubspec.yaml` 并接入 `lib/app/composition/seed_bootstrap.dart`（`ensureBundledV01SeedsImported`）与 `lib/app/etyra_app.dart`，经真实 `SeedPackageLoader`（0 issues）与隔离 SQLite `SeedImporter` 幂等导入实测达到 `CatalogOverview(rootCount: 50, wordCount: 446)`。
  - 内容审校工具：`tools/content/audit_muse_xlsx.py`、`tools/content/export_pilot_seed_v1.py` 与 `tools/content/export_core_batch2_seed_v1.py` 已落地，原件 `outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx` 原样保留未修改。
- **本轮已测试（2026-12-05 第四批集成后全量实测通过）**：
  - `flutter analyze --no-pub`：0 issues。
  - `flutter test --no-pub`：全部 **171 项测试通过**（118 项后端单测 + 53 项前端 Widget 测试，含 Pilot Batch 1 自动导入启动闭环测试）。
  - 全仓 `WARNING (drift)`：**0 条**。
- **待真机验收（尚未在本轮真机执行）**：
  - 包含 Pilot Batch 1 自动导入与 Tab 0 真首屏的最新 `feat/app-composition` 已具备部署至 iPhone 12 Pro（iOS 17.6.1）人工体验的全部条件。
  - 待真机确认：冷启动自动导入后 Tab 0 真首屏、5 词根与 73 单词双向浏览、完整学习与强退重开 `ResumableSessionPrompt` 恢复/放弃闭环、深浅色对比度、2x 动态字体与 VoiceOver。

### 对话 02（前端）首批任务
- **工作树/分支**：从最新 `feat/app-composition` 新建独立 worktree 与分支（如 `feat/frontend-v01-polish`）；只改 `frontend/`、`lib/features/*/presentation/`、`test/widget/`。
- **任务 FE-01：真实学习闭环交互细节与无障碍/外观补齐**
  - 核查并完善 `StudySessionPage`、`RootCatalogPage`、`WordCatalogPage` 的 VoiceOver 语义标签、大字号（动态字体）与深浅色对比度、长释义/多构词关系/多例句滚动与空/错态一致性；确保完全遵循 ADR-023 视觉基线与 `frontend/DESIGN_SPEC.md`，不改动共享 `lib/app/**`。
- **任务 FE-02：首屏（Tab 0）从演示态向真实词库态切换的前端准备**
  - 在不改动 `lib/app/**`、不引入假统计与假 FSRS 的前提下，梳理首屏在“正式词库为空（引导查看/演示）”与“正式词库已导入（真实词根/单词学习入口）”两种状态下的视图组件与状态切换方案，形成面向对话 01 的接入提案（如所需只读 provider 契约）及对应 Widget 测试。
- **依赖条件**：依赖现有冻结契约（`docs/CONTRACTS_V0_1.md`）与 `lib/app/composition/providers.dart`；若 FE-02 需要新的汇总查询（如已导入词根/单词计数或最近学习状态），须先向对话 01 提契约需求，不得私自查询数据库。
- **验收标准**：`flutter analyze --no-pub` 无问题；本轮新增/既有 `test/widget/` 全部实测通过；覆盖浅/深色、2x 动态字体、空库/错误重试/放弃会话路径；交付含改动文件、本轮测试输出及待真机验收清单。

### 对话 03（后端）首批任务
- **工作树/分支**：从最新 `feat/app-composition` 新建独立 worktree 与分支（如 `feat/backend-seed-pipeline`）；只改 `backend/`、`lib/features/*/{domain,application,data}/`、`lib/database/`、`test/unit/backend/`。
- **任务 BE-01：Muse 审校后数据的离线映射契约与隔离入库验证方案（不直接导入未审核原件）**
  - 对照 `docs/MUSE_DELIVERY_AUDIT_20261129.md` 与 `SeedImporter` / `SeedPackage` 契约，设计“已审核通过子集（首批 v0.1 约 50 词根 + 300–500 关联词）→ `SeedPackage` JSON/载荷”的严格校验与加载路径；明确阻断未审核状态（`candidate_only`、`unverified`、`decided_by_agent`）、悬空组件、空释义及未批准再分发来源；在隔离内存/临时 SQLite 单测中验证幂等、冲突拒绝、回滚与不改写 `learning_states`。
- **任务 BE-02：数据库实例生命周期与学习会话恢复/查询缺口核查**
  - 核查并治理后端单测中 Drift 多 `AppDatabase` 实例警告（明确单测隔离做法并确认生产路径仅存在单一实例）；评估跨应用重启未完成学习会话的恢复/清理策略（只出后端契约提案与测试，先由对话 01 决策再改公共契约）。
- **依赖条件**：Muse 正式入库受阻于内容与许可审核（由对话 01 协调用户/Muse 解决 2 条悬空组件、46 条空释义、`I/he` 策略、14 条 `attach_to` 及 43 个来源的再分发许可）；BE-01 须先以合成合规测试包完成代码与测试验证，**严禁将 `outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx` 直接作为正式词库导入**。
- **验收标准**：`flutter analyze --no-pub` 无问题；本轮 `test/unit/backend/` 全量实测通过且消除无谓 Drift 实例警告噪音；验证异常/未审核/悬空引用/冲突载荷均被单事务拒绝且零写入；产出供对话 01 审定的 `SeedPackage` 契约与加载方案。

### 对话 01（项目管理与集成）当前协调重点
- 依据 `docs/MUSE_DELIVERY_AUDIT_20261129.md` 与 `docs/ANTIGRAVITY_TAKEOVER_LOG.md` 协调用户/Muse 处理 5 类阻塞项，优先收敛 v0.1 首批合规词库（约 50 词根 + 300–500 关联词）。
- 受理 02/03 的契约与 provider 变更提案，完成分支集成、全量门禁检查与 iPhone 12 Pro 真机验收安排。

### 跨对话交接看板（对话 01 维护）

| 任务 ID | 负责人 | 建议分支与独立 worktree | 依赖条件 | 当前交接状态 |
| --- | --- | --- | --- | --- |
| `FE-01` | 对话 02（前端） | `feat/frontend-v01-polish`（`/Users/lovmus/Developer/Etyra-fe-v01-polish`） | 基于 `b4661d5`；遵循 ADR-023、`frontend/DESIGN_SPEC.md` | 已完成并集成（`4b447a2` 已合入 `feat/app-composition`，141/141 全量通过；待真机验收） |
| `FE-02` | 对话 02（前端） | 同上 | 仅消费 `docs/CONTRACTS_V0_1.md` 与 `providers.dart` | 已完成并集成（双态首屏与测试已合入；`CatalogOverview` 契约提案待决策） |
| `BE-01` | 对话 03（后端） | `feat/backend-seed-pipeline`（`/Users/lovmus/Developer/Etyra-be-seed-pipeline`） | 基于 `b4661d5`；合成合规包验证，未直导 Muse 原件 | 已完成并集成（`2caf8b7` 已合入 `feat/app-composition`，141/141 全量通过；审校导出策略待决策） |
| `BE-02` | 对话 03（后端） | 同上 | 不改公共契约，会话跨重启恢复先出提案交 01 审定 | 已完成并集成（后端 Drift 警告清零；P1/P2/P3 会话恢复提案待决策） |
| `BE-03` | 对话 03（后端） | `feat/backend-contracts-b2`（`/Users/lovmus/Developer/Etyra-be-contracts-b2`） | 遵循 ADR-029 与 `docs/CONTRACTS_V0_1.md` | 已完成并集成（`9e171ca` 已合入并完成 provider 装配，168/168 全量通过，Drift 警告 0） |
| `FE-03` | 对话 02（前端） | `feat/frontend-recovery-ui`（`/Users/lovmus/Developer/Etyra-fe-recovery-ui`） | 与 `BE-03` 解耦并行 | 已完成并集成（`1b38b1f` 已合入，168/168 全量通过，Drift 警告 0；待真机验收） |
| `FE-04` | 对话 02（前端） | `feat/frontend-recovery-wiring`（`/Users/lovmus/Developer/Etyra-fe-recovery-wiring`） | 依赖 `BE-03` 与对话 01 装配的新 provider | 已完成并集成（`7726b9e` 已合入，170/170 全量通过，Drift 警告 0；待 Tab 0 正式切换与真机验收） |
| `FE-05` | 对话 02（前端） | `feat/frontend-tab0-switch`（已合入并清理 worktree） | 依赖 Pilot 词库启动引导导入 | 已完成并集成（`9cf4cb7` 已合入，171/171 全量通过，Drift 警告 0；待真机验收） |
| `FE-06` | 对话 02（前端） | `feat/frontend-v01-seed-test`（已合入并清理隐藏 worktree） | 依赖完整 50 词根 + 446 单词引导导入 | 已完成并集成（`1264d77` 已合入，171/171 全量通过，Drift 警告 0；v0.1 代码与词库闭环达成） |
| `FE-07` | 对话 02（前端） | `feat/frontend-ia-cleanup`（已合入并清理隐藏 worktree） | 遵循 ADR-023、ADR-031 | 已完成并集成（`0839d22` 已合入，175/175 全量通过，Drift 警告 0；四 Tab 单一职责与设置署名页落地） |
| `FE-08` | 对话 02（前端） | `feat/frontend-list-polish`（已合入并清理隐藏 worktree） | 遵循 ADR-023、ADR-031 | 已完成并集成（`ffba9d3` 已合入，183/183 全量通过，Drift 警告 0；列表去重标题、中文主释义、整卡可点击） |
| `BE-04` | 对话 03（后端） | `feat/backend-word-sort-fsrs-eval`（已合入并清理隐藏 worktree） | 遵循 ADR-004、ADR-030 | 已完成并集成（`9b47f0e` 已合入，183/183 全量通过，Drift 警告 0；单词 A–Z 稳定分页排序 + `backend/ET09A_FSRS_EVALUATION.md` 选型报告交付） |
| `BE-05` | 对话 03（后端） | `feat/backend-et09b-fsrs-core`（已合入并清理隐藏 worktree） | 遵循 ADR-030/032 与 `docs/CONTRACTS_V0_2.md` | 已完成并集成（`087f17f` 已合入并完成 12 个 v0.2 provider 装配，207/207 全量通过，Drift 警告 0；v1→v2 迁移待真机覆盖升级实测） |
| `FE-09` | 对话 02（前端） | `feat/frontend-et09c-review-ui`（已合入并清理隐藏 worktree） | 依赖 `BE-05` 与对话 01 装配的 12 个 v0.2 provider | 已完成并集成（`2791759` 已合入，212/212 全量通过，Drift 警告 0；v0.2 FSRS-6 极简记忆闭环与设置偏好全线贯通，待模拟器/真机验收） |
| `BE-06` | 对话 03（后端） | `feat/backend-word-alpha-index`（已合入并清理隐藏 worktree） | 遵循 `docs/CONTRACTS_V0_2.md` 第 6 节 | 已完成并集成（`dda6aec` 已合入并完成 `wordIndexRepositoryProvider` / `listWordsByInitialProvider` / `listWordInitialLettersProvider` 装配，226/226 全量通过，Drift 警告 0） |
| `FE-10` | 对话 02（前端） | `feat/frontend-word-alpha-bar`（已合入并清理隐藏 worktree） | 依赖 `BE-06` 与对话 01 装配的新 provider | 已完成并集成（`4ce17a4` 已合入，228/228 全量通过，Drift 警告 0；单词 Tab 右侧原生 A–Z 字母索引条、滑动快选、触感反馈与大字号/VoiceOver 适配落地） |
| `BE-07` | 对话 03（后端） | `feat/backend-et09d-backup`（已合入并清理隐藏 worktree） | 遵循 `docs/CONTRACTS_V0_2.md` 第 7 节与 ADR-033 | 已完成并集成（`cb2c0fe` 已合入并完成备份 provider 与原生 iOS Files 桥接装配，241/241 全量通过，Drift 警告 0） |
| `FE-11` | 对话 02（前端） | `feat/frontend-et09d-backup-ui`（已合入并清理隐藏 worktree） | 遵循 ADR-022/023/033 | 已完成并集成（`133d93e` 已合入，241/241 全量通过，Drift 警告 0） |
| `FE-12` | 对话 02（前端） | `feat/frontend-et09d-backup-wiring`（已合入并清理隐藏 worktree） | 依赖 `BE-07`、对话 01 装配的备份 provider 与 `backupFileGatewayProvider` | 已完成并集成（`991ff79` 已合入，246/246 全量通过，Drift 警告 0；ET-09D-1 离线导出/预检/只合并恢复全链路在设置页贯通，模拟器人工体验通过） |
| `FE-13` | 对话 02（前端） | `feat/frontend-cross-tab-refresh`（已合入并清理隐藏 worktree） | 依赖对话 01 在 `providers.dart` 新增的 `studyDataRevisionProvider` | 已完成并集成（`287bd18` 已合入，248/248 全量通过，Drift 警告 0；Tab 0 ↔ Tab 1/2/3 学习与备份变更即时同步） |
| `BE-08` | 对话 03（后端） | `feat/backend-et09d2-fsrs-optimizer`（已合入并清理隐藏 worktree） | 依赖对话 01 已落地的 `native/etyra_fsrs_ffi`、ADR-034 与 `docs/CONTRACTS_V0_2.md` §8 | 已完成并集成（`382afa3` 已合入并完成 4 个优化/激活/回退 provider 装配，256/256 全量通过，Drift 警告 0；跨引擎实测误差已记录） |
| `BE-09` | 对话 03（后端） | `feat/backend-et09d2-backup-compat`（已合入并清理隐藏 worktree） | 基于 `BE-08`；遵循 ADR-033 / ADR-034 | 已完成并集成（`a06c27c` 已合入，263/263 全量通过，Drift 警告 0；备份恢复兼容 `'fsrs-rs'` 参数档与单激活档裁决） |
| `FE-14` | 对话 02（前端） | `feat/frontend-et09d2-optimizer-ui`（已合入并清理隐藏 worktree） | 依赖 `BE-08` 与对话 01 装配的优化 provider | 已完成并集成（`c5df81f` 已合入，263/263 全量通过，Drift 警告 0；设置页离线微调、只读评估对比确认、一键恢复默认参数与 `fsrs-rs` 署名落地） |
| `PM-01` | 对话 01（项目管理） | `feat/app-composition` / `main`（主工作树） | `BE-10` + `FE-15` + ET-10D Batch 3/4 全线通过 265/265 全量测试与 iOS 模拟器验收 | **Etyra v0.3（ET-10D 5,000+ 词库里程碑）已封版合入 `main`**（**109 词根 / 5,095 开放许可单词** + 5,000 词性能加固 + FSRS-6 原生离线优化器 + 离线备份合并恢复） |
| `BE-10` | 对话 03（后端） | `feat/backend-et10d-scale-bench`（已合入并清理隐藏 worktree） | 基于 `9690761`；不改 schema | 已完成并集成（`8db6258` 已合入，265/265 全量通过，Drift 警告 0；5,200 词冷启动导入 483 ms、增量 4,800 词 219 ms、A–Z 检索 1–5 ms、每日队列 55 ms；对话 01 同步补齐 `seed_bootstrap.dart` 二次启动 `< 1 ms` 快路径） |
| `FE-15` | 对话 02（前端） | `feat/frontend-et10d-launch-test`（已合入并清理隐藏 worktree） | 基于 `c8a91a2`；仅更新 `test/widget/app_launch_test.dart` | 已完成并集成（`3c28890` 已合入，265/265 全量通过，Drift 警告 0；`seed_bootstrap.dart` 已正式启用 Batch 3，启动即导入 **109 词根 / 811 单词**） |
| `ET10D-B4` | 对话 01（项目管理） | `feat/app-composition` | `LovMus` 已签核 Batch 4（`2026-12-12T12:45:08Z`） | 已导出 `assets/seed/etyra_v0_3_words_batch4.json`（+4,284 词，SHA-256 `61c1f7db...`）并封版合入 `main`（`8c48595`）；总正式开放许可词库达 **109 词根 / 5,095 单词** |
| `ET10D-B5` | 对话 01（项目管理） | `feat/app-composition` | `LovMus` 已签核 Batch 5（`2026-12-12T13:15:35Z`） | 已导出 `assets/seed/etyra_v0_3_words_batch5.json`（+292 词，SHA-256 `c57ecbdd...`）并封版合入 `main`（`c55a9c0`）；总正式开放许可词库达 **109 词根 / 5,387 单词**，A–Z **26/26 全满覆盖** |
| `BE-11` | 对话 03（后端） | `feat/backend-et10c-content-packages`（已合入并清理隐藏 worktree） | 遵循 ADR-035 与 `docs/CONTRACTS_V0_4.md`；不改 schema（保持 v2） | 已完成并集成（`d67c175` 已合入并完成 4 个词库包 provider 装配，279/279 全量通过，Drift 警告 0） |
| `FE-16` | 对话 02（前端） | `feat/frontend-et10c-package-views`（已合入并清理隐藏 worktree） | 与 `BE-11` 解耦并行；遵循 ADR-023、ADR-035 与 `docs/CONTRACTS_V0_4.md` | 已完成并集成（`398a50b` 已合入，279/279 全量通过，Drift 警告 0；设置页三大词库管理展示组件与 7 组测试就绪） |
| `FE-17` | 对话 02（前端） | `feat/frontend-et10c-package-wiring`（已合入并清理隐藏 worktree） | 依赖 `BE-11`、`FE-16` 与对话 01 装配的 5 个 ET-10C provider | 已完成并集成（`2bbafbb` 已合入，283/283 全量通过，Drift 警告 0；设置 → 词库包管理、只读差异预检、单事务增量导入与四 Tab 实时刷新全线贯通，待模拟器/真机体验） |
| `BE-12` | 对话 03（后端） | `feat/backend-et11-review-stats`（已合入并清理隐藏 worktree） | 遵循 ADR-036 与 `docs/CONTRACTS_V0_4.md` §5；不改 schema（保持 v2） | 已完成并集成（`e045d1d` 已合入并完成 `reviewStatsRepositoryProvider` / `getReviewStatsProvider` 装配，292/292 全量通过，Drift 警告 0） |
| `FE-18` | 对话 02（前端） | `feat/frontend-et11-stats-views`（已合入并清理隐藏 worktree） | 与 `BE-12` 解耦并行；遵循 ADR-023、ADR-036 与 `docs/CONTRACTS_V0_4.md` §5 | 已完成并集成（`2499204` 已合入，292/292 全量通过，Drift 警告 0；四大统计与难点词展示组件及测试就绪） |
| `FE-19` | 对话 02（前端） | `feat/frontend-et11-stats-wiring`（已合入并清理隐藏 worktree） | 依赖 `BE-12`、`FE-18` 与对话 01 装配的 `getReviewStatsProvider` | 已完成并集成（`03825ae` 已合入，295/295 全量通过，Drift 警告 0；Tab 0「学习统计与难点词回顾」入口、`ReviewStatsPage`、近 30 天日历、跨天保留率与难点词直达词根回看全线贯通，待模拟器/真机体验） |
| `BE-13` | 对话 03（后端） | `feat/backend-et13-daily-reminder`（已合入并清理隐藏 worktree） | 遵循 ADR-037 与 `docs/CONTRACTS_V0_4.md` §6；不改 schema（保持 v2） | 已完成并集成（`8a6bb14` 已合入，306/306 全量通过，Drift 警告 0；`StudyPreferences` 提醒偏好与备份双向兼容落地） |
| `FE-20` | 对话 02（前端） | `feat/frontend-et13-reminder-views`（已合入并清理隐藏 worktree） | 与 `BE-13` 解耦并行；遵循 ADR-023、ADR-037 与 `docs/CONTRACTS_V0_4.md` §6 | 已完成并集成（`cefa51e` 已合入，306/306 全量通过，Drift 警告 0；`DailyReminderCard` 展示组件与 7 组测试就绪） |
| `FE-21` | 对话 02（前端） | `feat/frontend-et13-reminder-wiring`（已合入并清理隐藏 worktree） | 依赖 `BE-13`、`FE-20` 与对话 01 装配的 `dailyReminderGatewayProvider` | 已完成并集成（`eb6c09b` 已合入，310/310 全量通过，Drift 警告 0；设置页每日温和提醒授权、调度/改时/关闭与备份恢复静默对齐全线贯通，待模拟器/真机体验） |
| `BE-14` | 对话 03（后端） | `feat/backend-et12-pronunciation-prefs`（已合入并清理隐藏 worktree） | 遵循 ADR-038 与 `docs/CONTRACTS_V0_4.md` §7；不改 schema（保持 v2） | 已完成并集成（`f1a87cd` 已合入，318/318 全量通过，Drift 警告 0；`PronunciationAccent`、发音偏好与 11 键备份双向兼容落地） |
| `FE-22` | 对话 02（前端） | `feat/frontend-et12-pronunciation-views`（已合入并清理隐藏 worktree） | 与 `BE-14` 解耦并行；遵循 ADR-023、ADR-038 与 `docs/CONTRACTS_V0_4.md` §7 | 已完成并集成（`6a597db` 已合入，318/318 全量通过，Drift 警告 0；`WordPronunciationButton` 与 `PronunciationSettingsCard` 组件及测试就绪） |
| `FE-23` | 对话 02（前端） | `feat/frontend-et12-pronunciation-wiring`（已合入并清理隐藏 worktree） | 依赖 `BE-14`、`FE-22` 与对话 01 装配的 `pronunciationGatewayProvider` | 已完成并集成（`df06503` 已合入，322/322 全量通过，Drift 警告 0；单词详情、每日复习、自由学习与设置页离线发音点读/自动播报全线贯通，v0.4 全部四项核心能力齐备封版 `0.4.1+5`） |
| `BE-15` | 对话 03（后端） | `feat/backend-et14-affix-queries`（已合入并清理隐藏 worktree） | 遵循 ADR-039 与 `docs/CONTRACTS_V0_5.md`；不改 schema（保持 v2） | 已完成并集成（`c520818` 已合入并完成 `affixRepositoryProvider` / `listAffixesProvider` / `getAffixDetailProvider` 装配，330/330 全量通过，Drift 警告 0） |
| `FE-24` | 对话 02（前端） | `feat/frontend-et14-affix-views`（已合入并清理隐藏 worktree） | 与 `BE-15` 解耦并行；遵循 ADR-023、ADR-031、ADR-039 与 `docs/CONTRACTS_V0_5.md` | 已完成并集成（`0f926d8` 已合入，330/330 全量通过，Drift 警告 0；`AffixCatalogListView` 与 `AffixDetailView` 及测试就绪） |
| `FE-25` | 对话 02（前端） | `feat/frontend-et14-affix-wiring`（已合入并清理隐藏 worktree） | 依赖 `BE-15`、`FE-24` 与对话 01 装配的 3 个词缀 provider | 已完成并集成（`bf98068` 已合入，334/334 全量通过，Drift 警告 0；Tab 1 词根/词缀切换、词缀详情、单词构词双向跳转与设置页 `affixCount` 全线贯通；待 Batch 6 开放许可词缀包签核导入） |
| `ET14-B6` | 对话 01（项目管理） | `feat/app-composition` / `main` | `LovMus` 已签核 Batch 6（`2026-12-19T10:32:45Z`） | 已导出 `assets/seed/etyra_v0_5_affixes_batch6.json`（50 词缀 + 413 构词关系，SHA-256 `f96d3080...`）并正式启用 6 包冷启动导入；总正式开放许可词库达 **109 词根 · 50 词缀 · 5,387 单词** |
| `FE-26` | 对话 02（前端） | `feat/frontend-et14-launch-test`（已合入并清理隐藏 worktree） | 更新 `test/widget/app_launch_test.dart` 兼容 `overview.affixCount > 0` | 已完成并集成（`282b7db` 已合入，启用 Batch 6 后 334/334 全量通过，Drift 警告 0；v0.5.0+6 / v0.5.1+7 封版合入 `main`） |
| `BE-16` | 对话 03（后端） | `feat/backend-et17-v1-audit`（已合入并清理隐藏 worktree） | 遵循 ADR-040；6 包真库端到端完整性、性能与备份全链路体检 | 已完成并集成（`ef5c62c` 已合入，`backend/V1_RELEASE_AUDIT.md` 交付；6 包真库 0 悬空引用/0 空释义/0 未验证词根词缀，冷启动 719 ms、每日队列 49 ms、统计 8 ms，`Expando` 缓存 FSRS 调度器） |
| `FE-27` | 对话 02（前端） | `feat/frontend-et17-v1-a11y-audit`（已合入并清理隐藏 worktree） | 遵循 ADR-023、ADR-040；设置页版本/署名收口与全页面深浅色/2x/VoiceOver 审计 | 已完成并集成（`3413c7b` 已合入，`frontend/V1_ACCESSIBILITY_AUDIT.md` 交付；设置页接入 `appVersionProvider` 与 `cupertino_icons` 署名，6 组核心页面浅/深色 + 2x 动态字体 0 溢出、WCAG AA ≥ 4.5:1） |
| `REL-1.0` | 对话 01（项目管理） | `main` / tag `v1.0.0` | `BE-16` + `FE-27` + 全部 339 项测试全绿与 Release IPA 校验 | **Etyra v1.0.0+10 正式封版发布**（109 词根 · 50 词缀 · 5,387 单词 · 1,226 构词关系 · 26/26 A–Z · FSRS-6 双引擎 · 离线发音/提醒/统计/备份/手动词库包管理全栈就绪） |

---

## GOAL-01：产品目标确认

- [x] 明确 Etyra 的一句话目标、核心用户和用户问题。
- [x] 明确 v0.1 必须解决的问题与暂不解决的问题。
- [x] 明确“理解词根 → 关联单词 → 主动回忆 → 后续复习”的核心学习闭环。
- [x] 明确首版成功标准和内容可信度原则。
- [x] 由项目管理对话确认目标基线。

## DESIGN-01：功能与设计详细规划

- [x] 拆分 v0.1 功能范围和非目标。
- [x] 定义页面信息架构、核心学习流程和页面状态。
- [x] 定义视觉方向、设计层级、组件边界和可访问性要求。
- [x] 定义跨功能验收标准。
- [x] 确认产品目标与功能/设计规划无冲突。

## ET-01（当前）

详细实施蓝图见 `docs/IMPLEMENTATION_PLAN.md`。执行顺序为 ET-01A 至 ET-01G；平台、系统外观、v0.1 共享契约和 Riverpod/Drift 依赖版本均已确认并解析。

- [x] 记录当前 Flutter/Dart/Xcode 工具链事实：Flutter 3.47.1、Dart 3.13.1、Xcode 16.2。
- [x] 确认最低 iOS 部署版本为 iOS 17.0；指定 iPhone 12 Pro（iOS 17.6）为真机验收设备；支持并验收浅色/深色外观、动态字体和 VoiceOver。
- [x] 将 Riverpod、Drift/SQLite 和代码生成工具加入 `pubspec.yaml`，成功解析并生成有效的 `pubspec.lock`。
- [x] 创建 feature-first 目录、App/Database 组装入口和共享 Riverpod provider 装配点。
- [ ] 定义 Drift 数据库版本、迁移入口、种子导入入口和内容/用户数据分区。
- [ ] 定义 domain 实体、Repository 接口及前端消费用例。
- [x] 冻结 v0.1 领域模型、分页 cursor、错误类型、学习会话命令和返回值；详见 `docs/CONTRACTS_V0_1.md`。
- [x] 冻结 v0.1 构词、可信度、学习阶段、学习模式、反馈和 Session 状态枚举；定义来源许可与署名字段。
- [x] 按官方包资料核对依赖和 Dart SDK 下限，并由 `pubspec.lock` 锁定解析结果。
- [x] 创建 Flutter iOS-only 空工程骨架，记录 SDK 和最低 iOS 部署目标。
- [x] 初始化 Git 主分支（`main`）并创建工程基线提交。
- [x] 建立 feature-first app/database 目录和共享依赖装配点。
- [ ] 按 ADR-025 与 `docs/CONTENT_SOURCE_AUDIT.md` 建立候选审核清单；50 个 root/stem 候选已形成初步来源表（`docs/ROOT_CANDIDATES_V0_1.csv`，均为 candidate_only），已建立 120 个关联单词关系候选（`docs/WORD_CANDIDATES_V0_1.csv`）；继续扩充至 300–500 个，并逐条补齐版本、许可、署名、释义/词源证据和审校状态。候选词根表不等同产品 seed；不得臆造词源。
- [x] 约定测试层：模型/映射/迁移/Repository 单测，关键页面 widget 测试，核心学习流程集成测试。
- [x] 约定分支、worktree、文件所有权和合并检查。

## 并行任务

GOAL-01 确认后，前端可在契约冻结后做静态页面、状态空壳和交互测试；后端可先做实体、表、迁移、Repository 假实现和种子校验。两者都不得改变共享契约而不更新文档。

## 后续数据管理任务（计划）

### ET-10D 高中词库扩充（5000+）

交付关卡、当前候选基线及对话 01/02/03 的具体分工见 `docs/VOCABULARY_DELIVERY_PLAN.md`。候选数量不等于已审核正式词条数。

- [ ] Muse 词库交付已收到并完成初步结构检查：5,767 候选词、109 词根、912 关联行；仍有 2 个悬空组件、46 个空释义、来源许可和课标原件待核，详见 `docs/MUSE_DELIVERY_AUDIT_20261129.md`。待 Muse 修订并复核后，再协调 Antigravity 接手和后端导入。

2026-11-14 主候选审核队列盘点：5342 项均为 `candidate_only`；其中 1049 项在队列任意 `*_drafts` 列有至少一条草稿，4293 项没有草稿。5265 项有 OEWN 义项线索，4819 项有 COW 中文词项关联线索；这些计数允许重叠，均不代表选义准确、获得发布许可或完成审核。优先按来源和语境为无草稿候选准备可审查内容，再逐条核对课标适用性和许可；不得将 COW 同义词线索批量当作已审核释义。

- [x] 联网获取并本地保存有公开再分发许可的通用英语候选及学术英语补充清单；两者精确文本并集 5342 项，来源、版本、校验值和已知限制见 `docs/reference/wordlists/README.md`。
- [x] 合并两份开放许可词表，生成有来源和可重复生成候选 ID 的 `docs/VOCABULARY_CANDIDATES.csv`；词义、词性、课标适用性和词源均待审核。
- [x] 为 5342 个主候选生成 `docs/VOCABULARY_REVIEW_QUEUE.csv`，汇总已有英文义项、中文线索、编辑草稿和部分词源页面定位；队列只用于分诊，所有词项仍待审。
- [x] 将课标缺口、复杂词形、关联词和 2020 历史对照共 425 个补充候选纳入 `docs/SUPPLEMENT_REVIEW_QUEUE.csv`，检查与主清单的候选 ID 不重复；词形和词义仍须审核。
- [ ] 以教育部 2022 年义务教育英语课标原件作为基础阶段对照：已取得并核验扫描 PDF 的摘要及三级词汇表说明页；逐页识别、人工校对、候选匹配和许可仍待完成，不能替代高中课标覆盖验收。详见 `docs/reference/wordlists/README.md`。 分栏 OCR 单页试验已对照原图，但不得推断其他页识别准确。
- [ ] 逐项处理补充候选的不同来源及词形归并问题，特别是 85 行复杂课标镜像原文、缩写及大小写歧义。已按未认证镜像原页核对全部 85 行的标点结构与候选对应，见 `docs/COMPLEX_CURRICULUM_VISUAL_REVIEW.csv`；权威版本、义项、归并策略及许可仍待核验。
- [ ] 对两版简单拼写试算发现的 264 个星号差异及双方未匹配项逐页复核；2025 镜像尚未认证，不得将差异直接当作现行课标调整或词条增删。
- [ ] 复核 `docs/CURRICULUM_STAR_VISUAL_REVIEW.csv` 中 200 个星号差异：已对照 2020 官方文件与未认证 2025 镜像原页，仍需查验 2025 权威原文、课程等级和许可；另外 64 个差异尚未纳入视觉复核。
- [ ] 审查 `docs/HISTORICAL_2020_GAP_CANDIDATES.csv` 的 39 个历史对照候选、110 条英文义项、82 条 COW 中文线索，以及 `docs/CURATED_HISTORICAL_2020_PILOT.csv` 的 5 条编辑中文草稿；核对原页、现行版本、国籍/族群歧义、词形和词义，不能视为正式词库。
- [ ] 复核 `docs/CURATED_HISTORICAL_COW_PILOT.csv` 的 34 条序数词、地名和名词草稿，尤其区分顺序义、分数义、地名范围和其他词性；`Britain`、`Indian` 的义项歧义、词源与课程适用性仍未确认。
- [x] 对 85 行复杂镜像提取做整行精确匹配分诊，定位 2 条主候选、12 条补充候选；其余 71 行及全部课程等级和语义仍待逐行审核，统计不代表正式覆盖。
- [ ] 审查 `docs/INFLECTION_REVIEW_PILOT.csv` 四条 `be`/`have` 动词形式关系，决定词条展示与稳定 ID 策略；不得自动合并学习记录或忽视其他词性。
- [ ] 审查 `docs/SPELLING_REVIEW_PILOT.csv` 四组英美拼写线索及对应词性、专名、展示与稳定 ID 策略，不自动合并学习记录。
- [x] 以 OEWN 2024 建立候选拼写的词典入口索引，记录词条 ID、候选词性和义项数量；具体义项和内容许可仍须逐项审校。
- [ ] 审查 77 个未匹配 OEWN 词头的候选：已从同版词典的 Form 找到 `criteria`、`media` 两条待审词形线索，其余 75 项继续查找有许可的来源；不要据词形匹配自动归并词义或学习记录。
- [ ] 审查 Wiktextract/Kaikki 对 77 个 OEWN 未匹配候选提供的英文义项线索：五类虚词 64 个候选、450 条义项，另外 13 个候选的单词页提供 101 条义项；核对来源、词性、变形和许可，勿将 `multi`、`trans` 的单词义项当作词缀义项。
- [ ] 审查 Kaikki 为 27 个补充候选提供的 120 条英文义项线索，尤其核对后 7 个候选的词性、短语、标点变体和真实语境。
- [ ] 审查 `docs/CURATED_SUPPLEMENT_FUNCTION_PILOT.csv` 的 17 条补充虚词义项草稿，尤其复核代词的指代范围、语境、翻译及许可。
- [ ] 审查 `docs/KAIKKI_TRANSLATION_CANDIDATES.csv` 中 33 个候选的 118 条中文翻译线索，逐条核对来源义项、繁简、上下文及许可；不可将翻译框标签当作经过确认的义项 ID。
- [ ] 审查 `docs/KAIKKI_COMMON_GAP_TRANSLATIONS.csv` 中 26 个候选的 154 条中文线索；4 个快照未提取到中文，后续需核对来源、词性与语境。
- [ ] 复核 `docs/CURATED_COMMON_GAP_PILOT.csv` 的 30 条常用词义草稿；其中 6 条为基于英文义项的编辑中文，`upon` 的具体搭配及原始翻译线索的语言标签也需检查。
- [ ] 审查镜像标星且原先缺中文线索的 53 个候选：47 个取得 138 条翻译线索，6 个在快照中未找到中文翻译；全部须核对义项、课标和许可。
- [ ] 复核 `docs/CURATED_UNTRANSLATED_PILOT.csv` 中 6 条依据英文义项自主编写的中文草稿，尤其检查 `bacteria` 复数词形和 `statistic` 的语境。
- [ ] 复核 `docs/CURATED_GAP_TRANSLATION_PILOT.csv` 中 45 条根据英文 gloss 和中文翻译线索编辑的草稿；语义对应为编辑判断，不可自动视为来源确认，另核查 `somehow`、`prior` 的线索歧义。
- [ ] 审查 `docs/CURATED_MAIN_GAP_PILOT.csv` 中 15 个词的 19 条义项草稿；来源无 sense ID，按词性、原 gloss 和标签联合定位，特别核对 `while` 的时间、让步和对比语境及 `website`、`poem` 的定义范围。
- [ ] 复核 `docs/CURATED_FUNCTION_WORD_PILOT.csv` 中 28 条虚词义项的选义、编辑中文草稿和用法范围；选取的义项不代表完整用法，未通过复核不得进入产品词库。
- [ ] 审查 `docs/COW_CASE_REVIEW.csv` 中 62 个包含大小写不同 COW 关联的候选（其中 6 个全部不同）；化学元素和字母义不能直接用于虚词，已补充 7 个高频词的词性线索。
- [ ] 复核 `docs/CURATED_COMMON_FUNCTION_PILOT.csv` 的 7 条高频虚词草稿，包括词性、语境、中文表达和许可。
- [x] 提取 OEWN 英文义项至 `docs/OEWN_SENSE_CANDIDATES.csv`，保留原始词形和义项出处；按高中语境选义、中文释义与内容入库仍待完成。
- [ ] 复核 `docs/CURATED_COMMON_SENSE_GAPS_PILOT.csv` 中 asset、infinity、curriculum、nominee 的 4 条独立常用义项草稿，核对语境、词典固定修订与许可，并保留原 COW 草稿及其义项边界。
- [ ] 复核 `docs/CURATED_COMMON_POLYSEMY_PILOT.csv` 中 348 个常用词的 377 条多义词中文草稿，核验词性、选义、语境和许可，并补充未覆盖的常见义项；不得直接入库。
- [ ] 审查 `docs/SINGLE_OEWN_REVIEW_BATCH.csv` 的 521 个单条 OEWN 索引候选；逐项核对词性、遗漏用法、英文定义、中文线索、课程范围与许可，不能把单一索引误作唯一词义。
- [ ] 复核 `docs/CURATED_SINGLE_OEWN_PILOT.csv` 的 474 条选义草稿，检查词性、中文语境、时效性、其他常用义和许可；`salary` 已增加独立草稿，`classmate` 已找到同班用法参考，两者原 OEWN 对齐仍需复核，草稿不代表审核通过。
- [ ] 复核 `financial` 的释义范围：OEWN 所选定义使用同词根词汇；[Cambridge Dictionary](https://dictionary.cambridge.org/dictionary/english/financial) 可作独立参考，提示涉及金钱与管理，不应只按金融行业理解。仅作外部核验线索，不复制词典内容或认定 OEWN 对齐已完成。
- [ ] 审查 `docs/CURATED_SALARY_KAIKKI_PILOT.csv` 的独立薪金义草稿及 Kaikki 快照、词性和许可；不要把替代来源当成原 OEWN 义项已获确认。
- [x] 为现有 120 条词根—单词关系候选记录 Wiktionary 页面固定修订；词源章节存在性仅为定位检查，关系与许可仍须逐项审校。
- [ ] 为主清单 5342 个候选定位词源来源：`docs/WIKTIONARY_BULK_SOURCE_INDEX.csv` 已记录全部 5342 个候选的页面固定修订及词源标题检测状态（5321 个有标题、21 个未检测到）；21 个仍须人工核对来源或寻找替代来源。标题只提供定位线索，不证明词源关系。
- [ ] 按 `docs/MORPHOLOGY_CROSS_SENSE_WARNINGS.csv` 检查 `peer`、`remember`、`number`、`humble`、`singer`、`beer`、`banker`、`poster`、`sole`、`lever`、`cell`、`outer`、`left`、`purely`、`forward`、`chill`、`flower`、`drawer`、`mandate`、`irony`、`bullet`、`letter` 的同形词跨词源误配；22 个对应固定修订章节已核对，证据见 `docs/MORPHOLOGY_WARNING_REVISION_CHECKS.csv`，完整义项及许可证仍须复核，不得将警示当成已批准的构词关系。
- [ ] 逐条审查 `docs/NUMBERED_ETYMOLOGY_REVIEW_QUEUE.csv`：现有模板线索中 38 条位于第二或更靠后的编号词源章节（37 个候选词），其中 20 条有既有上下文草稿、22 条有跨义项警示；逐条核对固定修订、对应义项和许可证。章节编号只是排序线索，第一词源或未编号章节也可能出现义项错配。
- [ ] 复核 `docs/WIKTIONARY_HEADING_ABSENT_REVIEW.csv` 中 21 个无标题页面的拼写、缩略、屈折、定义链接、大小写对照及外部词源线索与目标固定修订；尤其区分 `descendent`、`gym`、`founded`、`goods`、`graphics` 和 `TRUE/FALSE` 的词性或义项。`memorize` 的外部词源线索与许可仍须独立复核。线索不授权合并词条或学习进度。
- [ ] 对 `docs/WIKTIONARY_MORPHOLOGY_CLUES.csv` 的 850 条显式构词模板线索逐条复核原页面语境、词根/词缀边界、语义与许可；模板及现代分析不自动形成词根关系。 已对 321 个词的 337 条模板完成固定修订上下文初读，见 `docs/MORPHOLOGY_CONTEXT_REVIEW_PILOT.csv`；仍须专家与许可复核。 组件级提示与初读状态汇总见 `docs/MORPHOLOGY_COMPONENT_CONTEXT_QUEUE.csv`；初读不代表组件关系已批准。 已建立 `docs/MORPHOLOGY_COMPONENT_REVIEW_INDEX.csv`：1708 个组件位置中 885 个可精确定位同拼写候选，匹配不证明组件角色或词源关联。
- [ ] 审查 `docs/CURATED_WORD_PILOT.csv` 的 95 条编辑草稿，核对课标适用性、释义语境、词根边界和再分发义务；复核 `portable`、`supporter` 跨词网义项疑似错位，以及新增五条的词义范围和间接词源。
- [ ] 复核 `submission` 的 COW 线索：OEWN `1.26.00` 表示屈从控制的状态，不能直接按中文词项“提交”当成文件递交义；按目标义项另找来源。
- [ ] 复核 `docs/CURATED_SUBMISSION_KAIKKI_PILOT.csv` 的独立递交行为义草稿、词源关系、课标适用性和来源许可；该替代草稿不更改原有 COW 对齐。
- [ ] 复核 `docs/CURATED_ADDITIONAL_ROOT_OEWN_PILOT.csv` 中 10 条基于 OEWN 的独立编辑中文草稿，逐条验证选义、用法范围、词根间接关联、课标适用性与许可；不可仅凭固定修订存在即批准关系。
- [ ] 审查 `docs/CURATED_PORT_KAIKKI_PILOT.csv` 的 `supporter`、`portfolio` 两条替代来源草稿，核对义项、翻译及对应词源；不覆盖原 COW 线索。
- [ ] 审查 `docs/CURATED_PORTABLE_PILOT.csv` 的一般携带义草稿及其词源关联、课标适用性和许可；另保留 COW 船外发动机义项对照疑点，不自动认定原因。
- [ ] 复核 `docs/CURATED_STRUCT_OEWN_PILOT.csv` 三条编辑中文草稿，区分普通重建活动与历史专名；核查 OEWN 义项、词源及许可。
- [ ] 复核 `docs/CURATED_ACT_OEWN_PILOT.csv` 的 `actively` 编辑中文草稿、词源关联及许可；“积极地”等译法须结合上下文。
- [ ] 审查 `docs/CURATED_TRACT_KAIKKI_PILOT.csv` 的 `distract`“使分心”草稿，核对使动语境、词源和许可；不覆盖原 COW 义项。
- [ ] 审查 `docs/CURATED_SPECT_KAIKKI_PILOT.csv` 的 `respective`、`spectacular` 两条替代来源草稿，核对语义、历史关联与许可。
- [x] 为 11 个此前不在候选词表内的词根关联词补充 OEWN 词头和英文义项；其中 5 个词找到 COW 中文义项线索，所有词条仍待审。
- [x] 以 CILI 将 OEWN 义项与 Chinese Open Wordnet 1.1 对照，形成 `docs/COW_SENSE_CANDIDATES.csv` 中文词项候选；人工选义、翻译准确性和最终词库导入仍待完成。
- [x] 为 348 个 OEWN 补充候选提取英文义项，并为其中 272 个候选建立中文词项线索；大小写、词性、课标适用性和中文表达均待审。
- [ ] 获得适用的 2025 版高中课标权威原文及完整附录，核实版本、实施范围与可使用权限；安康学院公开 PDF 与既有第三方镜像摘要一致，但转载链与官方原件一致性仍待验证，第三方整理词表存在可见差异；2020 版作为历史对照。详见 `docs/reference/wordlists/README.md`。
- [ ] 查阅高教社 2026 年课标解读书和《中小学外语教学》2026 年第 7 期王生军词汇变动研究全文，核实原文出处、逐词增删调级方法及使用许可；两项书目信息见 `docs/reference/wordlists/README.md`，当前摘要不能作为逐词验收证据。
- [ ] 复核《当代外语研究》2026 年第 3 期俞希、王守仁论文网页或原文中的新增词汇示例；现仅按检索索引做过 72 个不同示例的精确拼写试算，未核验词义、学段或授权，不能作为完整课标覆盖验收。
- [ ] 利用上海外国语大学列出的修订组作者、解读文章期刊与页码信息追查权威原文或出版渠道；文章摘要不能替代课标原文和词汇附录。
- [ ] 依据课标逐项比对候选词表，保存精确匹配、待复核、缺失和歧义结果；解决所有必学项的覆盖及词形映射。
- [ ] 审查 `docs/CURRICULUM_GAP_CANDIDATES.csv` 中 274 个 OEWN 缺口候选、`docs/WIKTIONARY_GAP_CANDIDATES.csv` 中 18 个 Wiktionary 候选、`docs/COMPLEX_FORM_CANDIDATES.csv` 中 74 个 OEWN 复杂片段候选及 `docs/COMPLEX_WIKTIONARY_CANDIDATES.csv` 中 9 个 Wiktionary 复杂片段候选；核查 BCE 展开形式，逐行核对全部 85 个复杂形式、权威原件和各版本等级。
- [ ] 使用 `docs/COMPLEX_CURRICULUM_REVIEW_INDEX.csv` 逐行审查 85 条镜像复杂形式的页码、提取、候选匹配、大小写、词义及课程等级；该索引只提供定位，不是覆盖或许可证明。
- [ ] 筛选并审核至少 5000 个正式词条的词形、词性、释义、来源和许可；词源关系单独验证，不强制为每词虚构词根。
- [ ] 生成正式离线词库包并验证词条数量、课标覆盖、数据来源及导入后可学习；词库更新保留用户进度。

### ET-09B 学习进度导出/导入（v0.2）

- [ ] 列出备份包含/排除字段：学习状态、学习 Session/事件、FSRS 复习记录与参数版本、用户偏好；明确不包含词库正文、缓存音频和日志。
- [ ] 冻结备份格式版本、应用/schema 兼容规则、内容包依赖标识、校验值算法及未来升级/降级行为。
- [ ] 定义只合并恢复契约：新增记录、重复相同记录、同 ID 不同载荷冲突、缺少对应词库内容、未知字段和不支持版本的结果。
- [ ] 定义 application/domain 预检结果、导出命令、导入命令及稳定错误类别；前端不依赖文件字节解析或 Drift 类型。
- [ ] 后端实现 DTO/mapper、事务导入、幂等收据和失败回滚；确认恢复事件与派生 LearningState/FSRS 状态的一致性策略。
- [ ] 前端实现系统文件选择/导出、导入预览、确认/取消、进度/错误/完成摘要和隐私说明。
- [ ] 验收空包、损坏包、不支持版本、重复导入、冲突、缺失内容、导入中断/回滚、应用重启后恢复；真机验证文件访问权限与流程。

**验收标准：** 全程离线；用户可将文件保存到 Files 并从文件恢复；预检失败不写库；成功导入为单一事务；同一文件重复导入不重复计数/记录；失败后库状态与导入前一致；进度不依赖备份内含词库正文。

### ET-10C 手动词库导入/更新（v1.0）

- [ ] 定义 `.etyra` 包容器、manifest/content schema、格式版本和兼容范围；载荷不含程序代码。
- [ ] 冻结稳定 ID、package/version/修订关系、同版本冲突、增量/完整包语义和退役策略。
- [ ] 建立来源与许可审核清单；每个可分发条目、构词关系、释义及例句均能追溯，未知内容标记待校验。
- [ ] 设计导入预检/差异摘要、文件校验、引用完整性检查、事务 upsert、导入收据和失败回滚。
- [ ] 定义 application/domain 导入预检与应用契约，以及前端文件选择、包信息、差异预览、确认、进度和结果状态。
- [ ] 验收新增/更新/退役、重复包、同版本不同载荷、非法来源许可、坏校验值、断裂引用、未知格式、数据库失败回滚；验证任何词库变更均不修改学习/复习状态。

**验收标准：** 词库数据不依赖网络；同一包可重复导入且结果稳定；所有校验在事务提交前完成；失败不产生部分更新；变更摘要与实际变化一致；稳定 ID 关联的学习记录保留。

## 下一执行批次

1. **对话 01 / ET-01G 人工验收**：自动验收已完成：文件 SQLite 空库创建/关闭/重开/schema 版本保持、真实 Drift provider 空态且不混入 fixture；全套 70 项测试和静态分析通过。新版已部署并启动于 iPhone 12 Pro（iOS 17.6.1）。待用户检查真机交互、深浅色、动态字体和 VoiceOver。`lib/main.dart`、`lib/app/**` 和根 `ProviderScope` 仍由对话 01 独占维护（ADR-018）。
2. **单词浏览 / 详情（已实现，待真机体验）**：当前分支实现了 `WordDetail(word, roots, affixes, components, examples)`、`WordRepository.getWordDetail(id)`、application 用例、Drift 显式关系查询和 provider 装配；单词 Tab 接入真实列表/详情页面，支持 loading/empty/error retry/cursor pagination、稳定 ID 导航、来源/构词关系/例句。无来源依据时不推断词源、不伪造发音；正式空数据库不混入 fixture。全套 70 项测试、`flutter analyze --no-pub` 通过；待 iPhone 12 Pro 人工体验。
3. **对话 03 / ET-01E 后续**：DriftStudyRepository 已实现真实会话/答题/跳过/结束/放弃事务，并有重启、并发重复提交和回滚测试；当前没有按 Session ID 恢复未完成界面的 application 查询契约，跨重启恢复需求先由对话 01 决策后再扩展。
4. **对话 01 / 内容来源**：许可策略和选材基线已由用户确认并记录为 ADR-025。初始 root 表与词缀候选表分别见 `docs/ROOT_CANDIDATES_V0_1.csv`、`docs/AFFIX_CANDIDATES_V0_1.csv`；完成初始候选清理：20 项重分类为词缀、1 项重复合并；新增 21 项有词源页面线索的 root/stem 候选，约 50 项有效候选池已建立。所有记录仍为 candidate_only，不是产品内容；下一阶段逐词核验高中范围、释义、构词关系和许可。继续逐项核实高中适用性、词源证据及许可；OEWN/Princeton WordNet 仅辅助词义，Wiktionary 逐条核验并落实许可/署名义务，Oxford API 无单独许可不用于离线包。未通过审核的候选不进入产品 seed。

## ET-01 验收标准

- 新开发者能仅凭文档知道三个对话的边界和启动顺序。
- 工程能在锁定的本地版本上创建、分析和运行测试；本阶段不要求完整产品页面。
- 数据库能从空库迁移到当前版本，内容导入可重复执行且不重置用户状态。
- 前端只消费稳定的 domain/application 接口；后端没有 UI 依赖。
- 词源数据有来源、校验状态和审计记录；未知内容不会被当作确定事实。
- 关键决策写入 `docs/DECISIONS.md`，遗留问题有负责人和下一步。

## 2026-11-01 ET-01 执行状态

- 当前集成分支 `feat/app-composition`：ET-01G 自动验收和单词浏览/详情实现已集成；`flutter test --no-pub` 70 项通过，`flutter analyze --no-pub` 无问题。新版已重新部署并启动于 iPhone 12 Pro（iOS 17.6.1）；核心交互、外观和无障碍仍待用户真机体验。本分支尚未合入 `main`。
- 用户已确认 Bundle ID `com.lovmus.etyra`；应用当前已安装并启动于 iPhone 12 Pro（iOS 17.6.1），待人工体验核心学习流程。
- 新应用图标已生成并替换 iOS AppIcon 全部尺寸；从已部署真机取回图标确认生效。图标母图位于 `assets/branding/etyra-app-icon-1024.png`。
- 前端首屏已重设计为学习者入口；状态模拟和故障注入移至“预览工具”，演示数据及不保存记录均有明确说明。列表/详情减少重复面板，学习卡片增加进度层级。2026-11-01 用户已确认首屏视觉与底部导航基线（ADR-023）；词根、单词 Tab 已接入真实 provider，真机核心交互与无障碍设备验收仍待完成。
- ET-01F App composition 已建立：`lib/app/composition/providers.dart` 提供单一惰性 `AppDatabase` 生命周期、Root/Word 共享内容 Repository、Study/LearningState Repository 及对应 application 用例 providers；首页仍为明确标注的 fixture，词根 Tab 使用真实 provider。
- 词根与单词列表/详情均已接真实 provider；首页/学习演示路径继续使用 fixture。词根和单词的正式 SQLite 内容目前为空，尚无经来源/许可审核的产品词库。
- `DriftStudyRepository` 已持久化学习 session 与事件，关键事务/重启行为通过 SQLite 测试；没有 schema 变更。全套测试输出存在 Drift “同一 QueryExecutor 多个数据库实例”诊断警告，但测试通过；须在稳定 app composition 阶段核对数据库实例生命周期，避免生产环境重复构造。
- 首轮学习转换、Session 关闭、未知枚举、内容包更新和共享入口所有权由 ADR-014..018 收口。

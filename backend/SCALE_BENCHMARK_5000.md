# Etyra 5,200 词规模后端性能基准报告（BE-10 / ET-10D 前置压测）

## 1. 测试环境与数据集说明

> 所有数据均为本机 macOS 宿主实测结果（非 iOS 真机实测，未推算或编造真机数值）。

- **工具链**：Flutter 3.47.1 stable / Dart 3.13.1 / Drift + SQLite3（真实临时文件数据库 `NativeDatabase(File)`，非纯内存省略磁盘开销）
- **基线提交**：`feat/app-composition` @ `96907611ad4f710c161d7eae380f540510a612bf`
- **基准用例**：`test/unit/backend/scale_5000_words_test.dart`
- **合成合规词库规模**：
  - 全量包：`110` 词根 + `5,200` 单词（均匀分布 `a..z`，含约 1% `act` 子串）+ `900` 条构词关系（合计 `6,210` 行），通过 `SeedPackageLoader` 严格格式与 CC0 / CC BY-SA 4.0 署名校验；JSON 原始体积 **`1,714,667` bytes（约 `1.64 MiB`）**，入库后 SQLite 文件体积 **`6,508,544` bytes（约 `6.21 MiB`）**。
  - 增量包：在已有 `50` 词根 + `446` 单词 + `50` 条 `learning_states` + `50` 条 `review_logs` 的文件库上，增量导入 `60` 新词根 + `4,800` 新单词 + `800` 新构词关系（最终 `110` 词根 / `5,246` 单词）。
  - 学习与备份负载：`300` 条 `learning_states`（`280` 单词含到期/困难词/远期 + `20` 锚定词根）+ `500` 条 `review_logs`（导出备份 JSON 体积 `414,747` bytes ≈ `405 KiB`）。

## 2. 六项实测耗时对比（优化前 vs 优化后）

| # | 压测项 | 目标阈值 | 优化前（ms） | 优化后（ms） | 提升倍数 | 关键正确性验证 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| 1 | 冷启动解析 `SeedPackageLoader.load` | — | 109 | 113 | — | 严格门禁未放宽 |
| 1 | 冷启动入库 `SeedImporter.importPackage` | — | **1,653** | **370** | **4.47×** | 单事务原子落库 `6,210` 行 |
| 1 | **冷启动总耗时（解析 + 首次入库）** | `< 2,000` | **1,762** | **483** | **3.65×** | 远低于 2,000 ms 阈值 |
| 2 | **二次启动幂等跳过（`importPackage`）** | `< 500` | **787（超标）** | **162** | **4.86×** | `alreadyImported == true`，`payload_json` 字节级一致 |
| 3 | **增量导入 4,800 新词（解析 + 入库）** | `< 2,000` | **1,213**（53 + 1,160） | **219**（49 + 170） | **5.54×**（入库 6.82×） | 既有 50 条 `learning_states` 与 50 条 `review_logs` 100% 无损 |
| 4 | A–Z 索引 `listWordInitialLetters()` | `< 50` | 2 | 2 | — | `EXPLAIN QUERY PLAN` 命中 `idx_words_normalized_id` |
| 4 | A–Z 前缀首页/翻页 `startsWith: 'S'`（30条） | `< 50` | 5 / 1 | 5 / 1 | — | 命中 `idx_words_normalized_id`，跨页零重复 |
| 4 | 关键词搜索 `query: 'act'` / 无命中 | `< 50` | 3 / 3 | 3 / 5 | — | `LIMIT 31` 早停，全库 5,200 词无卡顿 |
| 5 | **每日队列规划 `buildDailyStudyPlan`** | `< 200` | 62 | **55** | 1.13× | 5,200 词 + 110 根 + 300 学习态，排序与队列逻辑等价 |
| 6 | **离线备份导出 / 只读预检** | 可控 | 86 / 57 | 107 / 57 | — | 0 词库正文泄漏，0 冲突，0 缺失词条 |

## 3. 瓶颈根因与针对性优化（100% 逻辑等价、零放宽门禁）

### 3.1 `SeedImporter`（核心优化，将导入提速 4.5×–6.8×）
定位到三处明确瓶颈：
1. **N+1 SQL 查询与逐行写入**：原 `_insertUnchangedOrNew` 对 `6,210` 条记录逐条执行 `SELECT * WHERE <pk>` 与单行 `INSERT`（共 `12,420` 次 SQLite 往返）。
   - **优化**：在原单事务内按表一次预加载既有记录至主键 `Map`（仅 5 次 `SELECT`），完成逐字段冲突校验（变更即抛 `seed.existing_content_changed`）后，对新增记录按 SQLite 绑定参数上限（≤ 900 参数/句，如 `words` 每批 112 行）做分块多行 `INSERT INTO ... VALUES (...), (...)`，将 `12,420` 次 SQL 往返压缩至约 `60` 次，事务原子性与回滚语义完全不变。
2. **`_rows()` 中 `O(N log N)` 重复 `jsonEncode` 排序**：原 `values.toList()..sort((a, b) => jsonEncode(a).compareTo(jsonEncode(b)))` 在 5,200 词上触发约 `130,000+` 次 `jsonEncode`，导致二次幂等启动单独耗时 `787 ms`。
   - **优化**：采用 Schwartzian 变换（先对每行 `jsonEncode` 一次缓存排序键，再按字符串排序），并按对象身份缓存单来源 `sourcesToJson`。生成的结果顺序与 `seed_imports.payload_json` 与原实现**字节级完全一致**。
3. **`_validate()` 中重复序列化相同 `SourceRef` 实例**：6,210 条记录共享 2 个不可变 `SourceRef` 对象，原实现重复做 6,210 次 `jsonEncode` 与正则署名校验。
   - **优化**：以 `Set<SourceRef>.identity()` 记录已通过完整校验的不可变对象实例；若调用方传入同 ID 的不同实例，仍走完整校验与冲突比对。

### 3.2 `DefaultDailyQueuePlanner` & `DriftReviewRepository.buildDailyStudyPlan`
1. `DailyPlanCandidateWord` 在 `verifiedRootIds` 为空时直接复用 `const []`，省去每次规划约 4,300 次 `List.unmodifiable` 分配。
2. `DefaultDailyQueuePlanner.buildPlan` 对已按 `(normalized_word ASC, id ASC)` 排好序的 `newWords` 做一次 `O(N)` 预检查，已排序时跳过 `O(N log N)` 重排（若外部传入未排序列表仍自动排序，保持 100% 确定性）。
3. `DriftReviewRepository.buildDailyStudyPlan` 在循环外复用不可变 `initialCardState`，仅对存在 `learning_states` 的记录调用 `_engine.retrievability()`。

## 4. 面向 5,000+ 正式词库上线的风险提示与建议

1. **资源 JSON 体积与 SQLite 膨胀系数**：
   - 5,200 词标准 JSON 约 `1.64–2.2 MiB`（取决于释义、例句与构词关系密度）；因 `words.source_refs` 展开及 `seed_imports.payload_json` 留存整包审计快照，入库后 SQLite 体积约为原 JSON 的 `3.5–4×`（约 `6–9 MiB`，在 iOS 本地完全可控）。
2. **建议采用“基础包 + 分批增量包”而非单一巨包（优先推荐）**：
   - 保持现有 v0.1（`50` 词根 / `446` 词）为独立首包，将 ET-10D Batch 3 / Batch 4 按独立 `packageId`（例如 `etyra-core-b3`、`etyra-core-b4`）分包增量导入：
     - 避免破坏已有安装设备上的 `v0.1` 包审计回执与版本不可变约束；
     - 降低单次解析峰值内存与单条 `seed_imports.payload_json` 记录尺寸；
     - 实测 4,800 词增量导入总耗时仅 `219 ms`，且 100% 无损保留既有用户学习状态与复习日志。
3. **热启动重复解析优化建议（供对话 01 在 `lib/app/**` 评估）**：
   - 尽管本次优化已将二次启动 `SeedImporter.importPackage` 降至 `162 ms`，若每次 App 冷/热启动仍从 Asset 读取 `1.7 MB` JSON 并完整走 `SeedPackageLoader.load`（`~113 ms`）+ `SeedImporter.importPackage`（`~162 ms`），每次启动仍有约 `~275 ms`（macOS）的纯校验开销。
   - 建议在 `lib/app/` 的内置词库引导层中，先做一次轻量只读查询 `SELECT version FROM seed_imports WHERE package_id = ? AND version = ?`（`< 1 ms`），若内置清单版本已入库则直接跳过重复加载大 JSON（或在后台低优先级校验），可把 5,000+ 词规模下的二次启动导入耗时降至接近 `0 ms`。

# Repository 与前端消费契约

Repository 是 domain 定义的抽象，返回领域模型或不可变结果，不返回 Drift 行、SQL 或数据库连接。

## 最小接口意图

- `RootRepository`: `listRoots(query, cursor)`、`getRoot(id)`、`getRelatedWords(rootId)`。
- `WordRepository`: `getWord(id)`、`getWordDetail(id)`、`listWords(filter, cursor)`、`getExamples(wordId)`。
- `StudyRepository`: `createSession(mode)`、`nextItem(sessionId)`、`recordAnswer(input)`、`skipItem(sessionId, itemId)`、`finishSession(sessionId)`、`abandonSession(sessionId)`。
- `LearningStateRepository`: `getState(contentId)`、`upsertState(state)`、`listDueStates(asOf)`。
- `SettingsRepository`: `read(key)`、`write(key, value)`、`exportData()`、`importData(payload)`。

## v0.1 消费契约冻结条件

实际 Dart 类型落地前，统一遵守以下边界：

- 内容 ID 使用稳定、不可变的字符串；用户生成记录 ID 由数据层生成。
- 分页使用不透明的可空 `cursor` 与正整数 `limit`；无更多数据返回 `nextCursor = null`。
- 查询结果包含不可变 `items`、`nextCursor` 和必要的 `isFromCache` 信息；UI 不依赖数据库分页细节。
- 异步命令统一返回成功结果或领域错误；错误至少区分 `NotFound`、`Validation`、`Storage`、`Conflict`、`Unsupported`。
- `startStudySession` 返回 session 标识和首个学习项；`submitAnswer` 返回本次答题结果及下一项或结束标记；`finishSession` 返回只读总结。
- 跳过属于学习事件但不计为答对；退出结束当前 session 但不删除已记录事件；重复提交由 session/item 状态拒绝并返回 `Conflict`。
- `skipItem` 记录跳过事件并返回下一项或 session 完成状态；跳过不能映射成“答对”或 FSRS 评分。
- `abandonSession` 将 session 标记为已放弃并返回总结；已写入的学习事件保留。
- `unverified` 是内容可信度的显式状态，前端可以展示提示但不得当作已验证词源。

接口命名和参数以实际 Dart 类型落地时再冻结；错误统一为 `NotFound`、`Validation`、`Storage`、`Conflict`、`Unsupported` 等可处理类别。分页使用 cursor/limit，不用 UI 依赖的 SQL offset。

前端允许依赖的内容：加载状态、不可变模型、领域错误、命令结果和事件；禁止依赖表名、SQL、DTO、迁移版本和 FSRS 内部字段。

## ET-01D 实际 Dart 入口

以上“最小接口意图”为早期规划；本轮以 `docs/CONTRACTS_V0_1.md` 的命令命名为准，不为旧命名增加重复接口。

- `features/roots/domain/root_repository.dart`：`listRoots({query, cursor, limit = 30})`、`getRootDetail(rootId)`。
- `features/words/domain/word_repository.dart`：`getWord(id)`、`getWordDetail(id)`、`listWords({query, cursor, limit = 30})`、`getExamples(wordId)`；详情返回 `WordDetail(word, roots, affixes, components, examples)`。
- `features/study/domain/study_repository.dart`：`startStudySession(mode, {contentIds})`、`submitAnswer(input)`、`skipItem(sessionId, itemId)`、`finishSession(sessionId)`、`abandonSession(sessionId)`；只读 `LearningStateRepository.getState(contentType, contentId)` 使用复合身份避免 root/word ID 冲突。
- 所有异步返回 `Future<Result<T>>`。`Success<T>.value` 表示成功；`Failure<T>.error` 包含 `FailureKind` 和稳定 `messageKey`，不包含 SQL 文本或原始异常。错误类别采用 Dart lowerCamelCase：`notFound/validation/storage/conflict/unsupported`。
- `features/shared/domain/page.dart`：`items` 防御性复制并不可修改，`nextCursor` 不透明；`isFromCache` 在本地事实来源和 fake 中均为 false。
- `application/` 提供 `ListRoots`、`GetRootDetail`、`GetWord`、`GetWordDetail`、`ListWords`、`GetExamples`、`StartStudySession`、`SubmitAnswer`、`SkipItem`、`FinishSession`、`AbandonSession`、`GetLearningState`，通过 `call` 调用。
- 前端开发可注入 `InMemoryContentRepository` 和 `InMemoryStudyRepository`。它们不含默认词条，数据重启即丢失；不得当作真实持久化。fake 对不存在的显式 ID 返回 NotFound，对重复/非当前卡片提交返回 Conflict；跳过不增加 studyCount。
- fake 在最后一次处理卡片时结束 session；`finishSession` 可重复读取已完成总结，未完成时返回 Conflict；重复 abandon 保留首次结束时间，已完成 session 不能再 abandon。此行为已由 ADR-015 接受。
- `DriftContentRepository` 提供读取实现；`DriftLearningStateRepository` 提供只读状态映射。`DriftStudyRepository` 使用现有 v1 Schema：开始会话在事务中持久化有序卡片快照；答题或跳过在同一事务内写日志、计数和结束状态，非跳过答题同步学习状态。重复/乱序提交返回 Conflict；SQLite 暂时锁定时有限重试整个事务，超过重试上限返回 Storage。
- 学习阶段按 ADR-014，完成/放弃按 ADR-015；未知已存学习阶段或会话/内容枚举返回 Unsupported 并保留原值。v0.1 写入不触及 FSRS 字段或到期时间。
- **BE-03（ADR-029 落地）**：
  - `features/shared/domain/catalog_overview.dart`：`CatalogOverview(rootCount, wordCount)` 与独立只读接口 `CatalogOverviewRepository.getCatalogOverview()`，由 `DriftContentRepository`（单条 SQL `COUNT(*)` 聚合）与 `InMemoryContentRepository` 实现；application 用例为 `features/shared/application/get_catalog_overview.dart` 中的 `GetCatalogOverview`。
  - `features/study/domain/study_models.dart`：`ResumableSession(session, currentCard, completedCount, skippedCount, totalCount)`。
  - `features/study/domain/study_repository.dart`：新增独立接口 `StudySessionRecoveryRepository`（`findResumableSession()`、`abandonStaleSessions({Duration olderThan = const Duration(hours: 24)})`），由 `DriftStudyRepository` 与 `InMemoryStudyRepository` 实现（拆分为独立接口以保持既有 `StudyRepository` 测试装饰器源码兼容）；application 用例为 `features/study/application/study_commands.dart` 中的 `FindResumableSession` 与 `AbandonStaleSessions`。
  - 会话结束/放弃（`submitAnswer` 末卡、`skipItem` 末卡、`abandonSession`、`abandonStaleSessions`）统一写入 `finished_at = max(now, started_at)`，避免设备时钟回拨导致约束失败。
- **BE-04（单词 A–Z 稳定分页排序）**：
  - `DriftContentRepository.listWords` 与 `InMemoryContentRepository.listWords` 统一按 `(normalized_word ASC, id ASC)` 稳定升序排序，并通过 `CursorCodec.encodeComposite/decodeComposite`（v2 复合 keyset 令牌）确保相同或相邻 `normalized_word` 及带 `query` 过滤跨页均不漏项、不重复。
  - v0.2（ET-09A）FSRS 选型评估与契约/迁移草案见 `backend/ET09A_FSRS_EVALUATION.md`（已由 ADR-032 采纳）。
- **BE-05 / ET-09B（v0.2 记忆模型后端核心，遵循 `docs/CONTRACTS_V0_2.md`）**：
  - `features/review/domain/`：不可变领域模型与抽象边界（`ReviewRatingMode`、`FsrsRating`、`FsrsMemoryState`、`PlannedCardReason`、`FsrsEngineInfo`、`FsrsParameters`、`FsrsCardState`、`FsrsScheduleOutcome`、`StudyPreferences`、`PlannedStudyItem`、`DailyStudyPlan`、`FsrsEngineAdapter`、`LocalFsrsOptimizerAdapter`、`DailyQueuePlanner`、`DefaultDailyQueuePlanner`、`ReviewRepository`、`StudyPreferencesRepository`），严格零 `package:fsrs` 依赖。
  - `features/review/data/`：`DartFsrsEngineAdapter`（隔离封装 `package:fsrs` 2.0.1 FSRS-6 21 权重）、`UnavailableFsrsOptimizerAdapter`（`isAvailable = false`, `minimumReviewCount = 400`）、`DriftReviewRepository`（单事务写 `review_logs` + 更新 `learning_states` + Leech 判定/解除 + 同族词错峰 + 默认档案初始化 + 未知版本 fail-closed）、`DriftStudyPreferencesRepository`（白名单读写与范围校验）。
  - `features/review/application/review_use_cases.dart`：`GetDailyStudyPlan`、`SubmitReviewRating`、`GetReviewCardState`、`GetActiveFsrsProfile`、`GetValidReviewLogCount`、`GetStudyPreferences`、`UpdateStudyPreferences`。
- **BE-06（单词首字母前缀索引与首字母列表，遵循 `docs/CONTRACTS_V0_2.md` §6）**：
  - `features/words/domain/word_repository.dart`：新增 `normalizeWordInitial(String)` 与独立接口 `WordIndexRepository`（`listWordsByInitial({query, startsWith, cursor, limit = 30})`、`listWordInitialLetters()`），由 `DriftContentRepository` 与 `InMemoryContentRepository` 实现（保持既有 `WordRepository` 测试桩源码兼容）。
  - `DriftContentRepository` 使用 `normalized_word >= ? AND normalized_word < ?`（`'z'` 上界为 `'{'`）命中 v2 索引 `idx_words_normalized_id` 做前缀范围扫描，并将 `startsWith` 编入复合 cursor scope（`words:<letter>`）防止跨字母/无前缀 cursor 混用；`listWordInitialLetters()` 仅扫描 `normalized_word` 索引返回已排序大写 ASCII 列表 `['A', ...]`。
  - `features/words/application/word_queries.dart`：`ListWords` 兼容支持可选 `startsWith` 参数，并新增独立用例 `ListWordsByInitial` 与 `ListWordInitialLetters`。
- **BE-07 / ET-09D-1（离线学习进度备份与幂等合并恢复，遵循 `docs/CONTRACTS_V0_2.md` §7 与 ADR-033）**：
  - `features/backup/domain/study_backup_models.dart` & `study_backup_repository.dart`：不可变模型 `StudyBackupCounts`、`StudyBackupIssue`、`StudyBackupMergePreview`、`StudyBackupExportResult`、`StudyBackupInspection`、`StudyBackupImportReceipt` 与纯字符串接口 `StudyBackupRepository`（`exportBackup()`、`inspectBackup(json)`、`importBackup(json)`）。
  - `features/backup/data/drift_study_backup_repository.dart`：仅导出 7 张用户表 + `seed_imports(package_id, version)` 轻量引用，严禁携带任何词库正文；以 `package:crypto` 计算规范载荷 SHA-256；`inspectBackup` 全程只读零写入；`importBackup` 在单 SQLite 事务内执行只合并恢复（不可变记录幂等跳过/冲突拒绝、`learning_states` 单调进展合入/分叉拒绝/未知调度 fail-closed、`study_preferences` 白名单按较新 `updated_at` 合入、缺失词条保留进度并统计 `missingContentCount`）。
  - `features/backup/application/study_backup_use_cases.dart`：`ExportStudyBackup`、`InspectStudyBackup`、`ImportStudyBackup`。
- **BE-08 / ET-09D-2（`fsrs-rs 6.6.2` 本地离线 FFI 优化器、参数档激活与一键回退，遵循 `docs/CONTRACTS_V0_2.md` §8 与 ADR-034）**：
  - `features/review/domain/fsrs_optimization_repository.dart`：新增独立接口 `FsrsOptimizationRepository`（`loadTrainingItems()`、`previewOptimization()`、`activateOptimizedParameters(optimization)`、`rollbackToDefaultParameters()`），不破坏既有 `ReviewRepository` 与 `FsrsEngineAdapter` 签名。
  - `features/review/application/fsrs_optimization_use_cases.dart`：`PreviewFsrsOptimization`、`ActivateFsrsOptimization`、`RollbackFsrsParameters`。
  - `features/review/data/ffi_local_fsrs_optimizer_adapter.dart`：`FfiLocalFsrsOptimizerAdapter`（唯一允许引入 `dart:ffi` / `package:ffi` 的文件），通过 `DynamicLibrary.process()`（iOS）或 `ETYRA_FSRS_FFI_LIB` / 宿主相对路径（macOS 单测）探测 `etyra_fsrs_version_json` 并在库缺失时诚实降级为 `isAvailable == false`；所有 `optimize` / `evaluate` / `queryNextStates` 重计算均在独立 `Isolate.run` 中执行并在 `try/finally` 内释放全部原生内存（`etyra_fsrs_free_string` + `calloc.free`）。
  - `features/review/data/drift_fsrs_optimization_repository.dart`：`DriftFsrsOptimizationRepository`，严格只读构造按卡片时间序前缀训练样本、`previewOptimization()` 执行 400 条有效 `review_logs` 门槛且零写库；`activateOptimizedParameters()` 先用运行时调度器校验 21 权重合法性，再于单 SQLite 事务内置旧档 `is_active = 0` 并写入激活新档（`eval_metric_json` 持久化评估摘要，绝不篡改 `review_logs` / `learning_states`）；`rollbackToDefaultParameters()` 单事务幂等切回 `is_default = 1` 默认档并保留历史自定义档记录。
  - `DriftReviewRepository._decodeProfile` 同步允许读取由 `fsrs-rs` 产出的 21 权重 FSRS-6 参数档，对未知调度引擎继续 fail-closed 返回 `Unsupported`。
- **BE-09（学习备份恢复兼容 `fsrs-rs` 参数档与单激活档合并规则）**：
  - `DriftStudyBackupRepository` 将 `fsrs_parameter_profiles.engine_name` 白名单扩展为 `{'dart-fsrs', 'fsrs-rs'}` 并校验 21 维有限 `weightsJson` 及合法 `evalMetricJson`（对未知引擎如 `sm2-legacy` 保持 fail-closed 返回 `Unsupported`，对非法权重或备份内多激活档返回 `Validation`，`learning_states` / `review_logs` 保持仅接受运行时引擎 `dart-fsrs` + `fsrs-6`）。
  - 跨设备合并 `fsrs_parameter_profiles` 时，`is_active` 作为可变激活指针单独按单激活档不变量裁决（双端同 ID 不可变参数仍严格比对，不一致返回 `Conflict`；默认档忽略 `created_at` 与 `is_active` 避免跨设备误冲突）；合并后始终保证表内恰好 1 条 `is_active = 1`（自定义档优先于仅默认档，双自定义档取较新 `created_at`，旧默认备份不回退本机活跃自定义档），且重复导入保持 100% 幂等（`alreadyApplied == true`）。
- **BE-11 / ET-10C（手动词库包清单、只读差异预检与单事务增量导入，遵循 `docs/CONTRACTS_V0_4.md` 与 ADR-035）**：
  - `features/content_import/domain/content_package_models.dart` & `content_package_repository.dart`：纯 Dart 不可变模型 `ContentPackageStatus`、`ContentPackageIssue`、`ContentPackageSourceSummary`、`ContentPackageDiffSummary`、`ContentPackageInspection`、`ContentPackageImportReceipt`、`InstalledContentPackage` 与接口 `ContentPackageRepository`（`listInstalledPackages()`、`inspectPackageJson(rawJson)`、`importPackageJson(rawJson)`）。
  - `features/content_import/application/content_package_use_cases.dart`：`ListInstalledContentPackages`、`InspectContentPackage`、`ImportContentPackage`。
  - `features/content_import/data/drift_content_package_repository.dart`：复用 `SeedPackageLoader` 严格格式/审核/许可/署名/引用门禁与 `SeedImporter` 规范序列化及分块批量写入；基于规范载荷以 `package:crypto` 计算 64 位小写 SHA-256；`inspectPackageJson` 全程只读零写库，精确返回 `newPackage`/`upgrade`/`alreadyImported`/`versionPayloadConflict`/`downgradeRejected`/`contentConflict`/`invalid` 与逐表差异/冲突定位；`importPackageJson` 在单 SQLite 事务内原子应用新增行与 `seed_imports` 收据，任何校验/冲突/写入异常完整回滚，且绝不触碰任何用户学习表。
- **BE-12 / ET-11（复习统计与难点词回顾只读聚合，遵循 `docs/CONTRACTS_V0_4.md` §5 与 ADR-036）**：
  - `features/review/domain/review_stats_models.dart` & `review_stats_repository.dart`：纯 Dart 不可变模型 `MasteryBreakdown`、`DailyStudyActivity`、`RetentionSummary`、`LeechReviewItem`、`ReviewStatsSnapshot` 与只读接口 `ReviewStatsRepository`（`getReviewStats({DateTime? now})`）。
  - `features/review/application/get_review_stats.dart`：`GetReviewStats`。
  - `features/review/data/drift_review_stats_repository.dart`：全程只读零写库；基于 `StudyPreferences.learningDayStartHour` 与 `computeLearningDay` 聚合连续 30 天本地学习日历；通过 `LEFT JOIN` / `INNER JOIN` 词库主表过滤孤儿 `learning_states` 并按 `stability >= 21.0` 互斥划分 `learning`/`reviewing`/`stable`；仅以 30 天内 `elapsed_days > 0` 跨天记录计算 `observedRetention`（无样本返回 `null`）；难点词按 `lapses DESC, last_studied_at DESC, content_id ASC` 排序，单词主词根锚点仅从已验证 `roots` 解析，绝不臆造词根。
- **BE-13 / ET-13（`StudyPreferences` 每日提醒偏好扩展与备份双向兼容，遵循 `docs/CONTRACTS_V0_4.md` §6 与 ADR-037）**：
  - `features/review/domain/review_models.dart`：`StudyPreferences` 向后兼容新增 `dailyReminderEnabled`（默认 `false`）、`dailyReminderHour`（`0..23`，默认 `20`）与 `dailyReminderMinute`（`0..59`，默认 `0`），同步更新 `isValid`、`copyWith`、`==` 与 `hashCode`。
  - `features/review/data/drift_study_preferences_repository.dart`：新增白名单键 `daily_reminder_enabled`、`daily_reminder_hour`、`daily_reminder_minute`；老库缺少这 3 键时自动回退默认值 `false / 20:00`，遇到损坏类型/越界值返回 `Storage` 错误，继续忽略未来未知键。
  - `features/backup/data/drift_study_backup_repository.dart`：将上述 3 键纳入 `_allowedPreferenceKeys` 与 `_validPrefValue` 严格范围校验（`true`/`false`、`0..23`、`0..59`）；非法值在预检与导入阶段 fail-closed 拒绝且零写库；不含这 3 键的旧版 v1 6 键备份继续无损合并导入。
- **BE-14 / ET-12（`StudyPreferences` 发音口音与自动播报偏好扩展及备份双向兼容，遵循 `docs/CONTRACTS_V0_4.md` §7 与 ADR-038）**：
  - `features/review/domain/review_models.dart`：新增 `PronunciationAccent` 枚举（`enUs('en-US')`、`enGb('en-GB')`、`bcp47Tag`、`fromStorage`）；`StudyPreferences` 向后兼容新增 `pronunciationAccent`（默认 `PronunciationAccent.enUs`）与 `autoPlayPronunciation`（默认 `false`），同步更新 `copyWith`、`==` 与 `hashCode`。
  - `features/review/data/drift_study_preferences_repository.dart`：新增白名单键 `pronunciation_accent` 与 `auto_play_pronunciation`；未知口音返回 `Unsupported`（`review.unknown_pronunciation_accent`），非法布尔返回 `Storage`（`storage.invalid_preferences`）；旧库缺键回退 `en-US / false`，继续忽略未来未知键。
  - `features/backup/data/drift_study_backup_repository.dart`：同步将 `pronunciation_accent` 与 `auto_play_pronunciation` 纳入 11 键白名单与 `_validPrefValue` 校验；含未知口音或非法布尔的备份 fail-closed 拒绝且零写库；旧版 6/9 键备份无损恢复。
- **BE-15 / ET-14（词缀检索分页、`AffixDetail` 与 `CatalogOverview.affixCount`，遵循 `docs/CONTRACTS_V0_5.md` 与 ADR-039）**：
  - `features/shared/domain/catalog_overview.dart`：`CatalogOverview` 向后兼容新增 `affixCount = 0`（默认 0，同步更新 `==`/`hashCode`/`toString`）；`DriftContentRepository` 与 `InMemoryContentRepository` 的 `getCatalogOverview()` 返回真实 `affixCount`。
  - `features/roots/domain/root.dart` & `affix_repository.dart`：新增不可变 `AffixDetail(affix, words, roots, components)` 与独立只读接口 `AffixRepository`（`listAffixes({query, kind, cursor, limit = 30})`、`getAffixDetail(affixId)`），保持既有 `RootRepository` 零破坏。
  - `features/roots/application/affix_queries.dart`：`ListAffixes`、`GetAffixDetail`。
  - `features/shared/data/drift_content_repository.dart` & `in_memory_content_repository.dart`：均实现 `AffixRepository` 并保证结果集、cursor 与错误码完全一致；`listAffixes` 按 `id ASC` 分页，cursor scope 为 `'affixes'` / `'affixes:${kind.name}'`，拒绝 `limit <= 0`（`pagination.invalid_limit`）、`AffixKind.unknown`（`affix.invalid_kind`）与跨 scope/跨 query/损坏 cursor（`pagination.invalid_cursor`）；`getAffixDetail` 单事务聚合按 `normalized_word ASC, id ASC` 排序的关联单词、全部构词组件及按 `id ASC` 排序的关联词根，不存在返回 `affix.not_found`。
- 本轮未开放任意 `upsertState`、设置、备份、FSRS 调度和到期列表接口；这些不属于冻结的 v0.1 前端命令。

## 后续离线导入导出契约规划（未冻结 Dart 签名）

具体类型在 v0.2/v1.0 开工前分别补入共享消费契约；以下只冻结职责边界和语义：

- v0.2 `ProgressBackupService`：`exportProgress(destination)` 生成用户显式保存的版本化备份；`inspectProgressBackup(source)` 只读解析并返回兼容性、日期、记录数、缺失内容和冲突摘要；`importProgressBackup(source, previewToken)` 仅应用已预检的同一文件，并返回 inserted/skipped/restored counts。
- v0.2 导入默认为幂等合并，不开放全量替换。preview token 必须绑定文件摘要，避免确认另一份文件；摘要失效或文件变化须重新预检。前端消费 `BackupPreview` 和 `ImportSummary`，不读取 payload DTO。
- v1.0 `VocabularyPackageService`：`inspectPackage(source)` 返回 manifest、来源/许可状态、兼容性及新增/修改/退役计数；`applyPackage(source, previewToken)` 在确认后原子应用并返回导入结果。内容 Repository 仍提供只读查询；导入写入专用 application 命令，不开放任意 UI upsert。
- 文件解析/编码、摘要算法和 package DTO 属 data 层；事务/导入收据属 database/data；状态和展示模型属 domain/application；文件选择器、预览和确认 UI 属 presentation。
- `unsupported`、`validation`、`conflict`、`storage` 错误通过现有 Result 错误边界映射；损坏文件/格式错误不得泄露底层解析异常或 SQL。
- 不执行部分导入。词库导入只能更改内容包拥有的内容记录；进度备份导入只能更改用户数据范围。

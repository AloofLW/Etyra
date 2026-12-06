# Etyra v0.2 共享消费与记忆模型契约（ET-09）

> 状态：已冻结（2026-12-05，对应 ADR-030、ADR-032 与 `docs/MEMORY_MODEL_SPEC.md`）。
> 本文件在完全兼容 `docs/CONTRACTS_V0_1.md` 的前提下，冻结 v0.2 记忆模型（FSRS-6 调度、词根语义锚点解锁、难点词联动召回、同族词错峰、每日温和队列与本地偏好）的领域模型与适配层边界。**严禁向 presentation 或 domain 暴露任何 `package:fsrs` 第三方类型或 Drift 表结构。**

---

## 1. 核心原则与兼容底线

- **算法隔离（ADR-004）**：第三方 `fsrs: ^2.0.1` 仅允许在 `lib/features/review/data/` 中由 `DartFsrsEngineAdapter` 引用；domain 与 presentation 只依赖本契约定义的不可变模型与抽象接口。
- **v1 无损升级**：`roots`、`affixes`、`words`、`word_components`、`examples`、`seed_imports` 6 张内容表保持原样；v1 `study_logs` 保留供历史审计，v0.2 FSRS 复习事件写入只追加不可变 `review_logs`。v1 `learning_states` 已有记录原样保留，不伪造历史稳定性或到期时间。
- **未知版本 fail-closed**：读取到未来未知的 `scheduler_engine`、`scheduler_version` 或 `fsrs_state` 时返回 `Unsupported`，不静默覆写原始磁盘数据。

---

## 2. 枚举与值对象

```text
enum ReviewRatingMode {
  threeKey, // 默认：忘了(again) / 模糊(hard) / 记得(good)
  twoKey,   // 极简：需巩固(again) / 记得(good)
}

enum FsrsRating {
  again, // 1
  hard,  // 2
  good,  // 3
  easy,  // 4（内部保留兼容，默认 UI 不暴露）
}

enum FsrsMemoryState {
  newCard,
  learning,
  review,
  relearning,
}

enum PlannedCardReason {
  leechRootAnchorRecall, // 优先级 1：难点词触发的关联词根语义锚点回看卡
  dueReview,             // 优先级 2：到期复习卡（超软上限按 R / 逾期抢救排序）
  anchoredNewWord,       // 优先级 3a：词根已锚定的关联新词（同词族 2–4 词成组）
  newRootAnchor,         // 优先级 3b：前置新词根（每批 1–2 个）
  unanchoredNewWord,     // 优先级 3c：无已验证词根关系的常规新词
}
```

---

## 3. FSRS 适配层与离线优化器契约（纯领域抽象）

```text
FsrsEngineInfo {
  String engineName        // 如 'dart-fsrs'（未来 ET-09D 可支持 'fsrs-rs'）
  String engineVersion     // 如 '2.0.1'
  String algorithmVersion  // 如 'fsrs-6'
}

FsrsParameters {
  String profileId
  String paramsVersion     // 如 'fsrs-6-default' / 'fsrs-6-opt-YYYYMMDD'
  List<double> weights     // FSRS-6 锁定 21 个权重
  double desiredRetention  // 默认 0.90，允许安全范围 [0.85, 0.92]
  bool isDefault
}

FsrsCardState {
  FsrsMemoryState state
  double? stability
  double? difficulty
  int reps
  int lapses
  int? scheduledDays
  DateTime? dueAtUtc
  DateTime? lastReviewAtUtc
  int consecutiveLapses
  int consecutiveGoodAfterLeech
  bool isLeech
  String? buriedUntilDay   // 本地切日 'YYYY-MM-DD'，仅延后展示不改 FSRS 参数
}

FsrsScheduleOutcome {
  FsrsCardState nextState
  int elapsedDays
  int scheduledDays
  String stateBeforeJson
  String stateAfterJson
}

FsrsEngineAdapter {
  FsrsEngineInfo get info
  FsrsParameters defaultParameters({double desiredRetention = 0.90})
  FsrsCardState initialState()
  Result<FsrsScheduleOutcome> schedule({
    required FsrsCardState current,
    required FsrsRating rating,
    required DateTime reviewedAtUtc,
    required FsrsParameters parameters,
  })
  double? retrievability({
    required FsrsCardState state,
    required DateTime asOfUtc,
    required FsrsParameters parameters,
  })
  Result<Map<FsrsRating, FsrsScheduleOutcome>> preview({
    required FsrsCardState current,
    required DateTime reviewedAtUtc,
    required FsrsParameters parameters,
  })
}
```

`LocalFsrsOptimizerAdapter`（ET-09B 先由 `UnavailableFsrsOptimizerAdapter` 诚实实现 `isAvailable = false`，ET-09D 接入 `fsrs-rs` 薄 C-FFI）：

```text
LocalFsrsOptimizerAdapter {
  bool get isAvailable
  int get minimumReviewCount // 400（遵循 Anki / fsrs-rs 官方门槛）
  FsrsEngineInfo? get info
  Future<Result<FsrsOptimizationResult>> optimize(...)
  Future<Result<FsrsEvaluationMetrics>> evaluate(...)
}
```

---

## 4. 每日队列与偏好模型

```text
StudyPreferences {
  int dailyNewLimit             // 默认 15，范围 [5, 50]
  int dailyReviewSoftCap        // 默认 100，范围 [20, 300]
  double desiredRetention       // 默认 0.90，范围 [0.85, 0.92]
  ReviewRatingMode ratingMode   // 默认 threeKey
  bool siblingBuryingEnabled    // 默认 true
  int learningDayStartHour      // 默认 4（本地凌晨 04:00 切日），范围 [0, 6]
}

PlannedStudyItem {
  ContentType contentType
  String contentId
  PlannedCardReason reason
  String? anchorRootId
  double? retrievability
}

DailyStudyPlan {
  String learningDay            // 本地时区切日后的 'YYYY-MM-DD'
  List<PlannedStudyItem> items
  int totalDueCount
  int plannedReviewCount
  int plannedNewCount
  int buriedSiblingCount
  bool backlogRecoveryRecommended
}

DailyQueuePlanner {
  DailyStudyPlan buildPlan(DailyPlanInput input)
}
```

### 规则冻结（ET-09B 必测）
1. **Leech 判定与解除**：跨天复习中连续 2 次 `again` 或累计 `lapses >= 4` 标记 `isLeech = true`；若该词存在已验证 `WordComponent(root)`，下一次队列首位插入关联词根的 `leechRootAnchorRecall` 卡；后续连续 2 次跨天 `good` 自动解除 `isLeech = false`。
2. **词根锚点解锁**：词根完成首轮有效回忆（至少 1 次 `good`）后，其经 `WordComponent` 显式关联的派生词进入 `anchoredNewWord` 优先新词池（按词族 2–4 词成组）；无已验证词根关系的词进入 `unanchoredNewWord`，绝不臆造词源。
3. **同族词错峰**：`siblingBuryingEnabled == true` 时，同一学习日完成某词根关联的复习词后，同根其他非紧急到期派生词写入 `buriedUntilDay = nextLearningDay`（不改动其 FSRS 稳定性/难度）；初学成组新词不触发错峰。
4. **断学防崩盘**：当 `totalDueCount > dailyReviewSoftCap` 时，置 `backlogRecoveryRecommended = true`，优先按当前可提取性接近目标保留率 / 相对逾期度适中的条目抢救，并允许调用方通过 `pauseNewWordsForCatchUp = true` 专注消化复习。

---

## 5. 数据库 Schema `v1 → v2` 演进契约

详见 `backend/ET09A_FSRS_EVALUATION.md` 第 5 节，本契约冻结以下结构变化（单调递增 `schemaVersion: 1 → 2`）：
- 内容表（6 张）：结构与数据 **0 变动**；新增 2 个只读性能索引（`idx_words_normalized_id`、`idx_word_components_target`）。
- `learning_states`：增量 `ALTER TABLE ADD COLUMN` 扩展版本化 FSRS 列（`scheduler_engine`、`params_profile_id`、`fsrs_state`、`stability`、`difficulty`、`reps`、`lapses`、`scheduled_days`、`consecutive_lapses`、`consecutive_good_after_leech`、`is_leech`、`buried_until_day`）及索引 `idx_learning_states_due`。
- 新增 3 张用户表：`review_logs`、`fsrs_parameter_profiles`、`study_preferences`。
- 保留 `study_logs` 供 v1 历史审计；任何导入/更新词库操作不得修改上述用户记忆表。

---

## 6. 单词表右侧 A–Z 字母表快速定位契约（2026-12-06 补充）

为支持 446 词及未来 5,000+ 词库下的零卡顿 A–Z 快速定位（利用 v2 索引 `idx_words_normalized_id` 做前缀范围扫描，不把全表拉入内存）：

```text
WordRepository.listWords({
  String? query,
  String? startsWith, // 可选单个 ASCII 字母 'a'..'z'（大小写不敏感，非法值返回 Validation）
  String? cursor,
  int limit = 30,
}) -> Result<Page<Word>>

WordRepository.listWordInitialLetters() -> Result<List<String>>
// 返回本地词库中实际存在的已排序大写首字母列表，如 ['A', 'B', 'C', ...]；空库返回空列表。
```

- `startsWith` 参与 cursor keyset 校验（不同 `startsWith` 的 cursor 互拒），与 `query` 可单独或联合使用。
- Application 层同步暴露 `ListWords(..., startsWith: ...)` 与 `ListWordInitialLetters` 用例。

---

## 7. 离线学习进度备份与幂等合并恢复契约（ET-09D-1，ADR-033）

遵循 ADR-022 与 `backend/FSRS_SPEC.md`，学习进度备份与词库内容包彻底隔离，全程离线，不携带任何词库正文。

### 7.1 备份文件格式（`etyra-study-backup` v1 JSON）

```text
{
  "format": "etyra-study-backup",
  "formatVersion": 1,
  "schemaVersion": 2,
  "appVersion": "0.2.0",
  "exportedAtUtc": "2026-12-06T05:00:00.000Z",
  "checksumAlgorithm": "sha256",
  "payloadSha256": "<lowercase 64-hex SHA-256 of canonical JSON of payload>",
  "contentPackageRefs": [
    { "packageId": "etyra-v0.1-pilot-batch1", "version": 1 }
  ],
  "payload": {
    "learningStates": [ ... ],
    "studySessions": [ ... ],
    "studySessionItems": [ ... ],
    "studyLogs": [ ... ],
    "reviewLogs": [ ... ],
    "fsrsParameterProfiles": [ ... ],
    "studyPreferences": [ ... ]
  }
}
```

- **包含边界**：仅含上述 7 张用户学习/记忆/偏好表，以及已安装词库包的 `(packageId, version)` 轻量依赖元数据。
- **严禁包含**：`roots`、`affixes`、`words`、`word_components`、`examples`、`seed_imports.payload_json`、音频缓存与诊断日志。
- **不加密说明**：v0.2 备份采用明文 JSON + SHA-256 完整性校验；SHA-256 仅防损坏/篡改，**不得向用户宣称已加密**。

### 7.2 领域模型与用例接口（纯 Dart，不依赖文件系统或 UI）

```text
StudyBackupCounts {
  int learningStates
  int studySessions
  int studySessionItems
  int studyLogs
  int reviewLogs
  int fsrsParameterProfiles
  int studyPreferences
}

StudyBackupIssue {
  String path   // 如 '$.payloadSha256' 或 '$.payload.reviewLogs[2]'
  String code   // 稳定错误码，不含用户隐私或词库正文
}

StudyBackupMergePreview {
  int newLearningStates
  int updatedLearningStates
  int newReviewLogs
  int newStudySessions
  int newStudySessionItems
  int newStudyLogs
  int newProfiles
  int updatedPreferences
  int skippedIdentical
  int conflictCount
  int missingContentCount    // 备份引用的 contentId 在本机词库中尚未安装的数量（仍会保留进度）
  int unknownSchedulerCount  // 含未知 scheduler_engine / scheduler_version / fsrs_state 的记录数
}

StudyBackupExportResult {
  String json
  String payloadSha256
  DateTime exportedAtUtc
  StudyBackupCounts counts
}

StudyBackupInspection {
  bool isValid
  String? payloadSha256
  DateTime? exportedAtUtc
  StudyBackupCounts incomingCounts
  StudyBackupMergePreview preview
  List<StudyBackupIssue> issues
}

StudyBackupImportReceipt {
  String payloadSha256
  DateTime importedAtUtc
  StudyBackupMergePreview applied
  bool alreadyApplied  // 全部记录均为 skippedIdentical（无新写入）时为 true
}

abstract interface class StudyBackupRepository {
  Future<Result<StudyBackupExportResult>> exportBackup();
  Future<Result<StudyBackupInspection>> inspectBackup(String json);
  Future<Result<StudyBackupImportReceipt>> importBackup(String json);
}
```

Application 层对应提供：`ExportStudyBackup`、`InspectStudyBackup`、`ImportStudyBackup`。

### 7.3 只合并恢复与 Fail-Closed 规则（必测）
1. **预检零写入**：`inspectBackup(json)` 只读计算校验值与合并差异摘要，绝不写库。
2. **格式与完整性门禁**：非法 JSON、未知 `format` / 不支持 `formatVersion` / 不支持 `schemaVersion`、`payloadSha256` 校验失败或未知顶层/记录字段一律拒绝（返回 `Validation` 或 `Unsupported`），零写入。
3. **不可变记录幂等与冲突保护**（`review_logs`、`study_logs`、`study_sessions`、`study_session_items`、`fsrs_parameter_profiles`）：
   - 主键不存在 → 新增；
   - 主键存在且载荷完全一致 → 跳过（`skippedIdentical`）；
   - 主键存在但载荷不一致 → 记为冲突（`conflictCount > 0`），`importBackup` 返回 `Conflict` 并整体拒绝，绝不静默覆写。
4. **可变记录只合并规则**：
   - `learning_states`（主键 `(content_type, content_id)`）：新增直接写入；完全一致跳过；若一方严格更新（例如更高 `reps` / `study_count` 或更晚 `last_studied_at` 且不回退已掌握/已学习状态、调度版本兼容）则合入较新状态；若本机与备份状态分叉不可自动归并则返回 `Conflict`；若包含未知 `scheduler_engine` / `scheduler_version` / `fsrs_state` 则返回 `Unsupported`（fail-closed，不静默重算或覆盖）。
   - `study_preferences`（白名单 key）：仅接受白名单 key，完全一致跳过，较新 `updated_at` 覆盖旧值。
5. **缺失词库内容容错**：备份中引用了本机尚未安装的 `content_id` 时，仍完整保留学习进度与复习记录，绝不丢弃，并在 `missingContentCount` 中诚实统计提示。
6. **单事务原子性与重复导入幂等**：`importBackup` 在单个 SQLite 事务内完成全部写入；任何中途故障完整回滚至导入前状态；重复导入同一备份文件不重复计数、不产生重复日志（返回 `alreadyApplied: true`）。

---

## 8. 本地离线 FSRS-6 参数微调与回退契约（ET-09D-2，ADR-034）

### 8.1 原生 C-FFI 边界（已由对话 01 落地）
- 原生 crate：`native/etyra_fsrs_ffi/`（锁定 `fsrs = "=6.6.2"`，BSD-3-Clause，FSRS-6 21 权重）
- 头文件：`native/etyra_fsrs_ffi/include/etyra_fsrs_ffi.h`
- 导出符号（所有返回 `char*` 必须调用 `etyra_fsrs_free_string` 释放）：
  - `etyra_fsrs_version_json() -> char*`
  - `etyra_fsrs_evaluate_json(const char* request_json) -> char*`
  - `etyra_fsrs_optimize_json(const char* request_json) -> char*`
  - `etyra_fsrs_next_states_json(const char* request_json) -> char*`（供跨引擎一致性单测校验 `dart-fsrs 2.0.1` vs `fsrs-rs 6.6.2`）
  - `etyra_fsrs_free_string(char* ptr) -> void`
  - `etyra_fsrs_keep_symbols() -> uintptr_t`（由 `ios/Runner/AppDelegate.swift` 调用防止死代码裁剪）
- 加载策略：iOS 运行时通过 `DynamicLibrary.process()`；macOS 宿主单测优先读取环境变量 `ETYRA_FSRS_FFI_LIB`，回退至相对路径 `native/etyra_fsrs_ffi/target/release/libetyra_fsrs_ffi.dylib`。若当前宿主库不可用，适配器须诚实返回 `isAvailable == false` 而非崩溃。

### 8.2 Domain Repository 与 Application 用例（独立接口，不破坏既有 `ReviewRepository`）

```text
abstract interface class FsrsOptimizationRepository {
  /// 从有效 review_logs（excluded_from_training == 0 且 rating in 1..4）按卡片时间序构造训练样本。
  Future<Result<List<FsrsTrainingItem>>> loadTrainingItems();

  /// 只读运行后台 Isolate 离线优化并返回基线 vs 优化后评估对比；不写库。
  /// 有效复习条数低于 adapter.minimumReviewCount（默认 400）时返回
  /// Failure(validation, 'fsrs.not_enough_data')。
  Future<Result<FsrsOptimizationResult>> previewOptimization();

  /// 单事务持久化并激活新的个性化 FSRS-6 参数档（将原激活档置为非激活；
  /// 不改写历史 review_logs 或既有 learning_states）。
  Future<Result<FsrsParameters>> activateOptimizedParameters(
    FsrsOptimizationResult optimization,
  );

  /// 单事务回退并激活官方 FSRS-6 默认参数档（保留历史自定义档记录，不改写 review_logs）。
  /// 若当前已是默认档则幂等返回默认参数。
  Future<Result<FsrsParameters>> rollbackToDefaultParameters();
}
```

Application 层提供 3 个用例（`lib/features/review/application/fsrs_optimization_use_cases.dart`）：
- `PreviewFsrsOptimization`
- `ActivateFsrsOptimization`
- `RollbackFsrsParameters`

### 8.3 强制约束（必测）
1. **后台线程隔离**：`FfiLocalFsrsOptimizerAdapter` 必须在 `Isolate.run` 内打开原生库并执行优化/评估，严禁在主 UI Isolate 直接运行计算；任何异常路径均须在 `finally` 中释放原生返回的 C 字符串。
2. **400 条官方门槛**：默认 `minimumReviewCount = 400`；有效日志不足时拒绝优化并返回 `Failure(validation, 'fsrs.not_enough_data')`，零写库。
3. **只读预览 → 显式激活 → 一键回退**：`previewOptimization()` 绝不写入 `fsrs_parameter_profiles`；`activateOptimizedParameters()` 与 `rollbackToDefaultParameters()` 均在单事务内保证至多一条 `is_active = 1`，且永不篡改 `review_logs`。
4. **跨引擎一致性验证**：后端单测须对照 `DartFsrsEngineAdapter`（`dart-fsrs 2.0.1`）与原生 `fsrs-rs 6.6.2`（`etyra_fsrs_next_states_json`）验证 FSRS-6 默认权重与核心状态转移一致性。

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

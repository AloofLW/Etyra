# ET-09A：v0.2 开源 FSRS 引擎与本地离线优化器选型评估报告

> 状态：后端技术预研报告（BE-04，2026-12-05），供对话 01 裁定 FSRS 选型 ADR 并冻结 `docs/CONTRACTS_V0_2.md`。
> 遵循约束：**ADR-004**（绝不自创公式与优化算法）、**ADR-022**（内容/进度分离与版本化备份）、**ADR-030**（`docs/MEMORY_MODEL_SPEC.md` 四层记忆模型）、**`backend/FSRS_SPEC.md`**。
> 本轮未修改 `pubspec.*`、未引入依赖、未改数据库 schema。

---

## 1. 需求与硬约束摘要

根据 `docs/MEMORY_MODEL_SPEC.md` 与 `backend/FSRS_SPEC.md`，v0.2 记忆引擎必须同时满足：

1. **标准 FSRS 跨天调度**：可复现上游官方公式与测试向量；默认目标保留率 `desiredRetention = 0.90`（允许 `0.85–0.92` 调节）；3 键默认映射 `忘了/模糊/记得 → Again(1)/Hard(2)/Good(3)`，2 键映射 `需巩固/记得 → Again(1)/Good(3)`。
2. **本地离线个人参数微调（Personal Optimizer）**：完全离线、在后台 Isolate / FFI 异步执行，不上传数据、不阻塞 UI；遵循官方样本门槛（默认 **≥ 400 条有效复习记录**）；输出验证指标（log loss / RMSE）对比并支持一键回退官方默认权重。
3. **四层模型解耦**：词根锚点解锁、难点词（Leech）联动召回、同族词错峰（Sibling Burying）、凌晨 04:00 学习日边界与断学防崩盘均位于 Etyra 自有 `DailyQueuePlanner`，**不篡改 FSRS 内部公式**。
4. **工程与发布约束**：适配 Flutter `3.47.1` / Dart `3.13.1` / Xcode `16.2` / iOS `17.0+`（真机 iPhone 12 Pro iOS 17.6.1 & iPhone 17）；开源许可证须兼容离线分发；适配层隔离第三方类型，持久化状态必须携带 `scheduler_engine`、`scheduler_version`、`params_profile_id`。
5. **本机工具链实测现状（2026-12-05）**：当前开发机已装 Flutter 3.47.1 / Dart 3.13.1 / Xcode 16.2，**未安装 `rustc` / `cargo`**。

---

## 2. 主流开源 FSRS 候选方案对比

| 评估维度 | 方案 A：纯 Dart `fsrs`（`open-spaced-repetition/dart-fsrs`） | 方案 B：官方 Rust `fsrs-rs` + 薄 C-FFI（`dart:ffi` / XCFramework） | 方案 C：社区 FFI 包 `fsrs_dart`（`pusk.software`，Dart Native Assets） | 方案 D：原生 Swift `swift-fsrs` + Platform Channel |
| --- | --- | --- | --- | --- |
| **仓库与来源** | `open-spaced-repetition/dart-fsrs`（pub.dev: `fsrs` `2.0.x`） | `open-spaced-repetition/fsrs-rs`（crates.io: `fsrs` `7.0.0`，Anki 同源核心） | pub.dev: `fsrs_dart`（`0.2.x`，封装 `fsrs-rs`） | `open-spaced-repetition/swift-fsrs` |
| **算法版本** | **FSRS-6**（21 权重）调度器 | **FSRS-6**（21 权重，稳定推荐）与 **FSRS-7**（34 权重，最新） | FSRS-6 / FSRS-7（随底层 `fsrs-rs`） | FSRS-5（19 权重）/ FSRS-6（21 权重） |
| **开源许可证** | **MIT**（商业/离线分发友好） | **BSD-3-Clause**（保留版权声明即可商业/离线分发） | **MIT**（封装层）+ **BSD-3-Clause**（`fsrs-rs`） | **MIT** |
| **官方测试向量可复现性** | 优：官方组织维护，对照上游 FSRS-6 规范与测试向量 | **最优（基准真值）**：Anki 生产参考实现，自带完整调度与优化器单测 | 高：复用 `fsrs-rs` 核心，但受限于第三方封装版本滞后与接口映射 | 良：对照 `ts-fsrs` 维护 |
| **Dart 3.13 / Flutter 3.47 / iOS 17+ 构建复杂度** | **极低**：纯 Dart，零原生编译链路，`flutter test` 与 Xcode 归档零改动 | **中**：需安装 Rust 工具链与 `aarch64-apple-ios` / `aarch64-apple-ios-sim` 目标，编写极简 C-FFI 壳（约 150–250 行）并配置静态库 `.a` / XCFramework（无需 `flutter_rust_bridge` 额外 codegen 栈） | **中高（风险项）**：依赖 Dart Native Assets + `native_toolchain_rust` 构建钩子，仍为 `0.x` 个人/小团队维护，对离线构建与 Xcode Archive 签名链路存在耦合风险 | **中**：仅限 iOS，宿主机 `flutter test` 无法直接执行 MethodChannel，单测与 CI 隔离成本高 |
| **iOS 包体增量** | **极小**（纯 Dart，约数十 KB，可忽略） | **可控（显著优于旧版）**：新版 `fsrs-rs` 已**移除重型 `burn` 深度学习框架**，改用原生标量 + SIMD 核（`wide`）；配合 `opt-level='z'`、`lto=true`、`panic='abort'`、`strip=true` 与 Xcode `DEAD_CODE_STRIPPING` 可大幅裁剪（**具体 MB 数值须在 PoC 实测，不预先臆测**） | 与方案 B 同源，但裁剪粒度受上游 `Cargo.toml` 限制 | 极小（纯 Swift） |
| **本地离线参数微调（Optimizer）** | **不支持**（scheduler-only；可载入外部权重，无法端侧训练） | **原生支持**：内置优化器（支持 `compute_parameters_from_card_prefixes` 线性内存训练 + `evaluate` 输出 log loss / RMSE），天然匹配 Anki 400 条复习门槛与 `NotEnoughData` 校验 | **原生支持**：暴露 `FsrsOptimizer` | **不支持**（需外部 Python `fsrs-optimizer`） |
| **Isolate / 线程隔离** | 调度微秒级，可直接在常规异步路径运行 | 调度与优化均通过 `Isolate.run` / 后台 Isolate 调用 `dart:ffi`，绝不阻塞主线程 UI | 同方案 B，经 FFI + Isolate 调用 | 依赖主线程 Platform Channel 编解码再派发 Swift 后台队列 |

### 关键技术事实核验说明
1. **`fsrs-rs` 已移除 Burn 依赖**：早期评估常担心 `fsrs-rs` 依赖 Rust `burn` 深度学习框架导致 iOS 包体暴涨和编译缓慢；实查最新 `open-spaced-repetition/fsrs-rs` 已彻底移除 `burn`，改用手写原生标量 + SIMD 核（`wide`）完成前向预测与解析梯度优化，并支持线性内存复杂度的 `compute_parameters_from_card_prefixes`，这使 **iOS 端纯离线运行官方 FSRS 优化器在工程上完全可行**。
2. **FSRS-6 vs FSRS-7 版本选择**：虽然 `fsrs` crate 已发布 `7.0.0`（支持 34 权重 FSRS-7），但当前跨语言参考实现（`dart-fsrs` / `swift-fsrs` / `ts-fsrs` / Anki 成熟基线）以 **FSRS-6（21 权重）** 最成熟稳定；同时 v0.2 数据库按 `scheduler_version` + `weights_json` 存储，未来升级至 FSRS-7 只需新增参数档案版本，不破坏既有 `review_logs`。
3. **离线优化样本门槛与耗时**：
   - 遵循 Anki / `fsrs-rs` 官方约定：默认门槛 **≥ 400 条有效跨天复习日志**（过滤首轮无效异常项后若仍不足，`fsrs-rs` 返回 `FSRSError::NotEnoughData`，UI 诚实提示继续积累学习记录，绝不强行拟合过拟合参数）。
   - iOS 本地耗时与内存峰值：基于原生 SIMD 核，数百至数千条复习记录预期为秒级完成，但**具体 iPhone 12 Pro（A14）与 iPhone 17 实测耗时与内存占用须在 ET-09D PoC 实测记录，本报告不编造基准数字**。

---

## 3. 推荐选型方案（两阶段渐进融合）

综合 ADR-004、ADR-030 方案 A、本机无 Rust 工具链现状以及长期维护成本，**推荐采用“统一适配层 + FSRS-6 基线 + 两阶段落地”方案**（同时保留单核直上备选）：

### 推荐主方案：统一适配层 + 阶段 1 纯 Dart `fsrs`（调度）+ 阶段 2 `fsrs-rs` 薄 C-FFI（离线优化器）
- **ET-09B / ET-09C（先跑通完整调度与每日队列闭环）**：
  - 锁定算法模型为 **FSRS-6（21 权重）**。
  - `FsrsEngineAdapter` 首发绑定纯 Dart 官方包 `fsrs`（`open-spaced-repetition/dart-fsrs` `2.x`，MIT），在 `test/unit/backend/` 写入上游 FSRS-6 官方测试向量逐项断言（初始卡、Again/Hard/Good 评分、跨天衰减、连错重学、边界保留率）。
  - `LocalFsrsOptimizerAdapter` 在此阶段注入诚实的 `UnavailableFsrsOptimizerAdapter`（`isAvailable = false`，不伪造优化结果）。
  - **收益**：零原生编译阻塞，不依赖 Rust 工具链即可立即并行推进 ET-09B/ET-09C 与 iPhone 12 Pro 真机验收；全量单测在毫秒级运行。
- **ET-09D（接入本地离线参数微调）**：
  - 引入官方 `open-spaced-repetition/fsrs-rs`（BSD-3-Clause，锁定 FSRS-6 21 权重优化接口），采用 **薄 C-FFI 静态库 / XCFramework + `dart:ffi` + 后台 `Isolate`** 实现 `LocalFsrsOptimizerAdapter`（而非依赖不成熟的 `0.x` 第三方 `fsrs_dart` 封装或重型 `flutter_rust_bridge`）。
  - 同步建立 **跨引擎一致性测试套件**：使用同一组 FSRS-6 测试向量与真实复习序列，验证 `dart-fsrs` 调度输出与 `fsrs-rs` 调度输出误差在严格容差内（如 `|ΔS| < 1e-5`, `|ΔD| < 1e-5`, 间隔天数完全一致）；若团队此时已完成稳定 Rust iOS 构建流，亦可将 `FsrsEngineAdapter` 统一切换为 `fsrs-rs` 单核（通过 `scheduler_engine` 字段平滑标识，无需改 UI 或业务层）。

### 备选方案：ET-09B 直接单核采用 `fsrs-rs` 薄 C-FFI
- 若对话 01 与用户决定在 ET-09B 开工前完成本机 Rust iOS 工具链安装与 `fsrs-rs` XCFramework PoC（实测包体、归档签名与单测链路），则可直接单核使用 `fsrs-rs` 同时实现 `FsrsEngineAdapter` 与 `LocalFsrsOptimizerAdapter`，彻底免除两套实现的一致性核对成本。
- **明确不推荐**：方案 C（直接押注 `0.x` 社区 `fsrs_dart` 而不做隔离评估）与方案 D（`swift-fsrs` + Platform Channel，无优化器且破坏跨平台单测）。

---

## 4. 供对话 01 冻结 `docs/CONTRACTS_V0_2.md` 的后端抽象接口草案

所有类型位于 `lib/features/review/domain/` 与 `lib/features/review/application/`，纯 Dart、不可变、时间统一 UTC，绝不暴露第三方包类型或 Drift 行。

### 4.1 `FsrsEngineAdapter`（调度引擎适配层）

```dart
enum FsrsCardPhase { newCard, learning, review, relearning }

/// UI 3 键暴露 again/hard/good，2 键暴露 again/good；保留 easy 仅作协议完备与未来扩展。
enum FsrsRating { again, hard, good, easy }

final class FsrsEngineInfo {
  const FsrsEngineInfo({
    required this.engineName,    // e.g. 'dart-fsrs' | 'fsrs-rs'
    required this.engineVersion, // e.g. '2.0.1' | 'fsrs-rs-7.0.0'
    required this.modelVersion,  // e.g. 'fsrs-6'
    required this.parameterCount, // 21 for FSRS-6
  });
  final String engineName;
  final String engineVersion;
  final String modelVersion;
  final int parameterCount;
}

final class FsrsParameters {
  FsrsParameters({
    required this.profileId,
    required this.modelVersion,
    required Iterable<double> weights,
    required this.desiredRetention,
    this.maximumIntervalDays = 36500,
    this.enableFuzz = false,
  }) : weights = List.unmodifiable(weights);
  final String profileId;
  final String modelVersion;
  final List<double> weights;
  final double desiredRetention;
  final int maximumIntervalDays;
  final bool enableFuzz;
}

final class FsrsCardState {
  FsrsCardState({
    required this.phase,
    this.stability,
    this.difficulty,
    required this.reps,
    required this.lapses,
    this.scheduledDays,
    DateTime? dueAt,
    DateTime? lastReviewAt,
    required this.engineName,
    required this.modelVersion,
    required this.paramsProfileId,
  }) : dueAt = dueAt?.toUtc(),
       lastReviewAt = lastReviewAt?.toUtc();
  final FsrsCardPhase phase;
  final double? stability;
  final double? difficulty;
  final int reps;
  final int lapses;
  final int? scheduledDays;
  final DateTime? dueAt;
  final DateTime? lastReviewAt;
  final String engineName;
  final String modelVersion;
  final String paramsProfileId;
}

final class FsrsScheduleOutcome {
  const FsrsScheduleOutcome({
    required this.nextState,
    required this.elapsedDays,
    required this.scheduledDays,
    required this.retrievabilityBefore,
  });
  final FsrsCardState nextState;
  final int elapsedDays;
  final int scheduledDays;
  final double? retrievabilityBefore;
}

abstract interface class FsrsEngineAdapter {
  FsrsEngineInfo get info;
  FsrsParameters defaultParameters({double desiredRetention = 0.90});
  FsrsCardState initialState({required String paramsProfileId});

  Result<FsrsScheduleOutcome> schedule({
    required FsrsCardState current,
    required FsrsRating rating,
    required DateTime reviewedAtUtc,
    required FsrsParameters parameters,
  });

  /// 返回当前时刻可提取性 R ∈ [0, 1]；未进入 review 的新卡返回 null。
  double? retrievability({
    required FsrsCardState state,
    required DateTime asOfUtc,
    required FsrsParameters parameters,
  });

  /// 只读预览各档位下次间隔（可选供设置/调试，不写入数据库）。
  Result<Map<FsrsRating, FsrsScheduleOutcome>> preview({
    required FsrsCardState current,
    required DateTime reviewedAtUtc,
    required FsrsParameters parameters,
  });
}
```

### 4.2 `LocalFsrsOptimizerAdapter`（本地离线参数优化适配层）

```dart
final class FsrsTrainingReview {
  const FsrsTrainingReview({
    required this.rating,
    required this.deltaDays,
  });
  final FsrsRating rating;
  final int deltaDays;
}

final class FsrsTrainingItem {
  FsrsTrainingItem({required Iterable<FsrsTrainingReview> reviews})
    : reviews = List.unmodifiable(reviews);
  final List<FsrsTrainingReview> reviews;
}

final class FsrsEvaluationMetrics {
  const FsrsEvaluationMetrics({
    required this.logLoss,
    required this.rmseBins,
    required this.sampleCount,
  });
  final double logLoss;
  final double rmseBins;
  final int sampleCount;
}

final class FsrsOptimizationResult {
  FsrsOptimizationResult({
    required this.engineInfo,
    required Iterable<double> optimizedWeights,
    required this.baselineMetrics,
    required this.optimizedMetrics,
    required this.improvedOverBaseline,
    required this.elapsedMilliseconds,
  }) : optimizedWeights = List.unmodifiable(optimizedWeights);
  final FsrsEngineInfo engineInfo;
  final List<double> optimizedWeights;
  final FsrsEvaluationMetrics baselineMetrics;
  final FsrsEvaluationMetrics optimizedMetrics;
  final bool improvedOverBaseline;
  final int elapsedMilliseconds;
}

abstract interface class LocalFsrsOptimizerAdapter {
  bool get isAvailable;
  int get minimumReviewCount; // 默认 400（遵循 Anki / fsrs-rs 官方门槛）
  FsrsEngineInfo? get info;

  /// 在独立 Isolate / 原生 FFI 异步执行；样本不足返回 Validation('fsrs.insufficient_reviews')。
  Future<Result<FsrsOptimizationResult>> optimize({
    required List<FsrsTrainingItem> items,
    required FsrsParameters baselineParameters,
    void Function(double progress)? onProgress,
  });

  Future<Result<FsrsEvaluationMetrics>> evaluate({
    required List<FsrsTrainingItem> items,
    required FsrsParameters parameters,
  });
}
```

### 4.3 `DailyQueuePlanner`（每日队列与负荷编排纯领域服务）

```dart
enum PlannedCardReason {
  leechRootAnchorRecall, // 优先级 1：难点词触发的关联词根语义锚点回看卡
  dueReview,             // 优先级 2：到期复习卡（超软上限按 R / 逾期抢救排序）
  anchoredNewWord,       // 优先级 3a：词根已锚定的关联新词（同词族 2–4 词成组）
  newRootAnchor,         // 优先级 3b：前置新词根（每批 1–2 个）
  unanchoredNewWord,     // 优先级 3c：无已验证词根关系的常规新词
}

final class PlannedStudyItem {
  const PlannedStudyItem({
    required this.contentType,
    required this.contentId,
    required this.reason,
    this.anchorRootId,
    this.retrievability,
  });
  final ContentType contentType;
  final String contentId;
  final PlannedCardReason reason;
  final String? anchorRootId;
  final double? retrievability;
}

final class DailyStudyPlan {
  DailyStudyPlan({
    required this.learningDay, // 本地时区 04:00 切日后的 'YYYY-MM-DD'
    required Iterable<PlannedStudyItem> items,
    required this.totalDueCount,
    required this.plannedReviewCount,
    required this.plannedNewCount,
    required this.buriedSiblingCount,
    required this.backlogRecoveryRecommended, // 断学防崩盘温和提示标志
  }) : items = List.unmodifiable(items);
  final String learningDay;
  final List<PlannedStudyItem> items;
  final int totalDueCount;
  final int plannedReviewCount;
  final int plannedNewCount;
  final int buriedSiblingCount;
  final bool backlogRecoveryRecommended;
}

abstract interface class DailyQueuePlanner {
  /// 纯确定性计算（给定相同输入与时钟，产出完全一致队列），100% 单元测试覆盖。
  DailyStudyPlan buildPlan(DailyPlanInput input);
}
```

> 说明：`DailyPlanInput` 聚合学习日偏好（`dailyNewLimit` 默认 15、`dailyReviewSoftCap` 默认 100、`siblingBuryingEnabled` 默认 true、`learningDayStartHour` 默认 4、`pauseNewWordsForCatchUp`）、当前所有候选内容与状态快照、显式 `WordComponent` 词根关系及当日已完成记录，不直接访问数据库。

---

## 5. 数据库 `v1 → v2` 增量迁移草案（零破坏、v1 数据无损兼容）

遵循 `backend/DATABASE_SCHEMA.md` 原则：**单调递增 `schemaVersion: 1 -> 2`，仅增量 `ALTER TABLE` / `CREATE TABLE` / `CREATE INDEX`，绝不修改或删除 6 张内容表，绝不重置既有用户记录**。

### 5.1 内容表（完全不变，仅补只读性能索引）
- `roots`、`affixes`、`words`、`word_components`、`examples`、`seed_imports` **表结构与数据 0 变动**。
- 建议顺带新增 2 个只读索引以支撑 5,000+ 词库性能：
  - `CREATE INDEX IF NOT EXISTS idx_words_normalized_id ON words (normalized_word, id);`
  - `CREATE INDEX IF NOT EXISTS idx_word_components_target ON word_components (component_type, component_id, word_id);`

### 5.2 既有 `learning_states` 表增量扩列（兼容 v1 预留槽位）
v1 已存在列：`(content_type, content_id) PK`、`stage`、`last_studied_at`、`study_count`、`due_at`、`fsrs_state_json`、`fsrs_due_at`、`fsrs_version`。
v2 仅通过 `ALTER TABLE learning_states ADD COLUMN ...` 增量新增可空/带默认值列：
- `scheduler_engine TEXT NULL`（如 `'dart-fsrs'` / `'fsrs-rs'`）
- `params_profile_id TEXT NULL`（关联 `fsrs_parameter_profiles.id`）
- `fsrs_state TEXT NULL`（`'new'` / `'learning'` / `'review'` / `'relearning'`；不设 SQL CHECK 以向前兼容未来枚举）
- `stability REAL NULL`
- `difficulty REAL NULL`
- `reps INTEGER NOT NULL DEFAULT 0`
- `lapses INTEGER NOT NULL DEFAULT 0`
- `scheduled_days INTEGER NULL`
- `consecutive_lapses INTEGER NOT NULL DEFAULT 0`（用于连续 2 次 `Again` 判定 Leech）
- `consecutive_good_after_leech INTEGER NOT NULL DEFAULT 0`（用于连续 2 次跨天 `Good` 自动解除 Leech）
- `is_leech INTEGER NOT NULL DEFAULT 0`
- `buried_until_day TEXT NULL`（同族词错峰目标学习日 `'YYYY-MM-DD'`，不改动 FSRS 状态）
- 索引：`CREATE INDEX IF NOT EXISTS idx_learning_states_due ON learning_states (due_at, content_type);`

**v1 存量记录无损兼容规则**：
- v1 中已有的 `stage = 'learning' | 'learned'`、`study_count`、`last_studied_at` **全部原样保留**，所有新增 FSRS 列为 `NULL` / `0`，**不伪造历史稳定性或到期时间**。
- 首次进入 v0.2 复习时，若 `scheduler_engine IS NULL`，由 `FsrsEngineAdapter.initialState()` 建卡并写入首条 `review_logs`，`study_count` 连续递增不归零。
- 若读取到未来未知的 `scheduler_engine` / `fsrs_version` / `fsrs_state`，遵循 `backend/FSRS_SPEC.md` 返回 `Unsupported` 并原样保留磁盘记录，不静默覆写。

### 5.3 新增 3 张用户表（只增不删）
1. **`review_logs`（只追加、不可变复习事件表）**
   - `id TEXT PRIMARY KEY`
   - `session_id TEXT NOT NULL REFERENCES study_sessions(id)`
   - `content_type TEXT NOT NULL`
   - `content_id TEXT NOT NULL`
   - `rating TEXT NOT NULL`（`'again'` / `'hard'` / `'good'` / `'easy'`）
   - `used_hint INTEGER NOT NULL DEFAULT 0`
   - `response_ms INTEGER NULL CHECK (response_ms IS NULL OR response_ms >= 0)`
   - `reviewed_at INTEGER NOT NULL`（UTC Unix ms）
   - `learning_day TEXT NOT NULL`（本地时区切日后的 `'YYYY-MM-DD'`）
   - `elapsed_days INTEGER NOT NULL CHECK (elapsed_days >= 0)`
   - `scheduled_days INTEGER NOT NULL CHECK (scheduled_days >= 0)`
   - `scheduler_engine TEXT NOT NULL`
   - `scheduler_version TEXT NOT NULL`
   - `params_profile_id TEXT NOT NULL`
   - `state_before_json TEXT NOT NULL`
   - `state_after_json TEXT NOT NULL`
   - 索引：`(content_type, content_id, reviewed_at)`、`(learning_day)`、`(session_id)`。
   - 保留原有 v1 `study_logs` 表不迁移、不删除，避免混淆 v0.1 普通学习反馈与 v0.2 FSRS 复习日志。
2. **`fsrs_parameter_profiles`（版本化参数档案表）**
   - `id TEXT PRIMARY KEY`
   - `engine_name TEXT NOT NULL`
   - `engine_version TEXT NOT NULL`
   - `params_version TEXT NOT NULL`（如 `'fsrs-6-default'` / `'fsrs-6-opt-20261220'`）
   - `weights_json TEXT NOT NULL`
   - `desired_retention REAL NOT NULL CHECK (desired_retention > 0 AND desired_retention < 1)`
   - `sample_count INTEGER NOT NULL DEFAULT 0 CHECK (sample_count >= 0)`
   - `eval_metric_json TEXT NULL`
   - `is_default INTEGER NOT NULL DEFAULT 0`
   - `is_active INTEGER NOT NULL DEFAULT 0`
   - `created_at INTEGER NOT NULL`（UTC Unix ms）
3. **`study_preferences`（本地学习偏好白名单 KV 表）**
   - `key TEXT PRIMARY KEY`
   - `value TEXT NOT NULL`
   - `value_type TEXT NOT NULL`（`'int'` / `'double'` / `'bool'` / `'string'`）
   - `updated_at INTEGER NOT NULL`（UTC Unix ms）
   - 应用层严格白名单：`daily_new_limit`（15）、`daily_review_soft_cap`（100）、`desired_retention`（0.90）、`rating_mode`（`three_key` / `two_key`）、`sibling_burying_enabled`（true）、`learning_day_start_hour`（4）。

### 5.4 迁移测试门禁（ET-09B 必测项）
- 空库新建 v2 校验全部 13 张表、外键开启、索引存在。
- 预构造真实 v1 文件 SQLite（含已导入词库、`learning_states`、`study_sessions`、`study_session_items`、`study_logs`），关闭后以 v2 打开执行 `onUpgrade(1 -> 2)`，验证所有 v1 行逐字段无损保留且 `PRAGMA user_version == 2`。
- 注入升级中途异常验证事务回滚，`user_version` 仍为 1 且无残留半成品列/表。
- 重复关闭/重开 v2 文件库幂等无副作用；模拟未知 `scheduler_version` 读/写 fail-closed 不覆写原值。

---

## 6. 需对话 01 裁定的关键决策点

1. **ET-09 引擎路线裁定**：采用推荐的**两阶段渐进方案**（ET-09B 先用纯 Dart `fsrs` 2.x 跑通 FSRS-6 调度与队列，ET-09D 再接入 `fsrs-rs` 薄 C-FFI 离线优化器），还是先投入本机 Rust iOS 工具链与 XCFramework PoC、从 ET-09B 起直接单核用 `fsrs-rs`？
2. **模型版本锁定**：v0.2 首批锁定 **FSRS-6（21 权重）** 作为稳定基线（预留字段支持未来平滑升级 FSRS-7），是否同意？
3. **`review_logs` 与 `study_logs` 职责分离**：v0.2 保留 v1 `study_logs` 供历史审计与 v0.1 会话回放，FSRS 复习统一写只追加 `review_logs`（单事务同步更新 `learning_states` 与会话计数），是否确认？
4. **本地优化器应用策略**：优化生成新 `fsrs_parameter_profiles` 并验证 `logLoss` 优于默认参数后，默认仅对**后续新复习**生效（不改写历史 `review_logs`），还是同步提供可选的“按新参数只读重算未来 `due_at`”按钮？
5. **契约与依赖授权**：上述草案获批后，由对话 01 冻结 `docs/CONTRACTS_V0_2.md`、更新 `pubspec.yaml`（授权引入 `fsrs` 依赖）并派发 ET-09B（含授权执行 Drift `build_runner` schema v2 代码生成）。

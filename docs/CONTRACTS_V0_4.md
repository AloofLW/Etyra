# Etyra v0.4 共享契约（ET-10C 手动词库包管理与增量导入）

本契约基于 `docs/CONTRACTS_V0_1.md`、`docs/CONTRACTS_V0_2.md`、`docs/FEATURE_PLAN.md`（“手动词库导入与更新边界”）与 **ADR-035** 冻结，供对话 01（项目管理与集成）、对话 02（前端）与对话 03（后端）共同遵守。

---

## 1. 架构边界与铁律

1. **格式与来源门禁零降级**：
   - 手动导入仅接受严格合规的 `etyra-seed-package` v1 UTF-8 JSON 文件（支持 `.json` 或 `.etyra` 扩展名；严禁 `.xlsx`、二进制压缩包或可执行代码）。
   - 完整复用 `SeedPackageLoader` 的全部审核/许可/引用/未知字段门禁：仅允许 `reviewStatus == "approved"`、词根/词缀 `verificationStatus == "verified"`、`redistributionDecision == "approved_for_redistribution"`、CC BY/BY-SA 非空 `attributionText`、非空释义与完整内部引用。
   - **SHA-256 完整性校验**：后端基于规范化包载荷计算 SHA-256 摘要供用户核对文件是否损坏或被中途改动；前端须诚实说明“校验值仅用于发现文件损坏，不代表发布者身份认证”。
2. **内容与用户进度绝对隔离**：
   - 手动词库导入/预览**严禁写入或修改任何用户表**（`learning_states`、`study_sessions`、`study_session_items`、`study_logs`、`review_logs`、`fsrs_parameter_profiles`、`study_preferences` 100% 保持原样）。
   - 保持现有 `AppDatabase.schemaVersion == 2` 不变，无需数据库迁移或 `build_runner`。
3. **只读预检 + 单事务原子增量应用（Fail-Closed）**：
   - 预检（`inspectPackageJson`）**零写入数据库**，准确计算新增数、完全相同跳过数、冲突数、版本状态与来源许可摘要。
   - 首版延续 `SeedImporter` 的安全增量策略：允许全新 `packageId` 或更高 `version` 的增量包；重复相同 `(packageId, version)` 且载荷字节一致时 100% 幂等跳过；相同 `(packageId, version)` 但载荷变更（`seed.version_payload_changed`）、版本降级（`seed.downgrade_rejected`）或同稳定 ID 字段变化（`seed.existing_content_changed`）一律在预检和事务阶段阻断，绝不静默覆盖或部分写入。
4. **分层与文件归属**：
   - 后端（对话 03）拥有 `lib/features/content_import/{domain,application,data}/`（纯 Dart，不依赖 Flutter UI 或平台文件选择器）与 `test/unit/backend/`。
   - 平台文件选择网关 `ContentPackageFileGateway` 由对话 01 维护于 `lib/app/composition/content_package_file_gateway.dart` 与 `ios/Runner/AppDelegate.swift`。
   - 前端（对话 02）仅消费 `domain`/`application` 契约与 `lib/app/composition/providers.dart` 暴露的 provider，不直接解析词库包 JSON 或访问数据库。

---

## 2. 冻结领域模型（`lib/features/content_import/domain/content_package_models.dart`）

### 2.1 `ContentPackageStatus`

```dart
enum ContentPackageStatus {
  /// 全新 packageId，校验通过且无冲突，可导入。
  newPackage,

  /// 已有同 packageId 且 version 高于当前已安装最高版本，无冲突，可增量导入。
  upgrade,

  /// 相同 (packageId, version) 且规范载荷完全一致，幂等跳过（无新增）。
  alreadyImported,

  /// 相同 (packageId, version) 但载荷不同，拒绝导入。
  versionPayloadConflict,

  /// 已有同 packageId 且 version 低于已安装最高版本，拒绝降级。
  downgradeRejected,

  /// 包内至少一条记录与库中同稳定 ID 既有记录字段不一致，拒绝静默覆盖。
  contentConflict,

  /// JSON、格式版本、审核状态、许可、署名、释义或引用校验失败。
  invalid,
}
```

### 2.2 `ContentPackageIssue`

```dart
final class ContentPackageIssue {
  const ContentPackageIssue({required this.path, required this.code});

  /// 精确 JSON/记录定位（如 `words[3].translation`、`root:root.act`、`$`），不含正文内容。
  final String path;

  /// 稳定错误码（如 `seed.malformed_json`、`seed.unapproved_record`、`seed.existing_content_changed`）。
  final String code;
}
```

### 2.3 `ContentPackageSourceSummary`

```dart
final class ContentPackageSourceSummary {
  const ContentPackageSourceSummary({
    required this.sourceName,
    required this.licenseName,
    this.attributionText,
  });

  final String sourceName;
  final String licenseName;
  final String? attributionText;
}
```

### 2.4 `ContentPackageDiffSummary`

```dart
final class ContentPackageDiffSummary {
  const ContentPackageDiffSummary({
    this.newRoots = 0,
    this.unchangedRoots = 0,
    this.newAffixes = 0,
    this.unchangedAffixes = 0,
    this.newWords = 0,
    this.unchangedWords = 0,
    this.newComponents = 0,
    this.unchangedComponents = 0,
    this.newExamples = 0,
    this.unchangedExamples = 0,
    this.conflictCount = 0,
  });

  final int newRoots;
  final int unchangedRoots;
  final int newAffixes;
  final int unchangedAffixes;
  final int newWords;
  final int unchangedWords;
  final int newComponents;
  final int unchangedComponents;
  final int newExamples;
  final int unchangedExamples;
  final int conflictCount;

  int get totalNewItems =>
      newRoots + newAffixes + newWords + newComponents + newExamples;

  int get totalUnchangedItems =>
      unchangedRoots +
      unchangedAffixes +
      unchangedWords +
      unchangedComponents +
      unchangedExamples;

  int get totalPackageItems => totalNewItems + totalUnchangedItems + conflictCount;
}
```

### 2.5 `ContentPackageInspection`（只读预检结果）

```dart
final class ContentPackageInspection {
  ContentPackageInspection({
    required this.status,
    required this.diff,
    Iterable<ContentPackageSourceSummary> sources = const [],
    Iterable<ContentPackageIssue> issues = const [],
    this.packageId,
    this.version,
    this.installedVersion,
    this.reviewedBy,
    this.reviewReference,
    DateTime? reviewedAt,
    this.payloadSha256,
  }) : reviewedAt = reviewedAt?.toUtc(),
       sources = List.unmodifiable(sources),
       issues = List.unmodifiable(issues);

  final ContentPackageStatus status;
  final ContentPackageDiffSummary diff;
  final List<ContentPackageSourceSummary> sources;
  final List<ContentPackageIssue> issues;

  final String? packageId;
  final int? version;

  /// 若本机已安装过同一 packageId，记录当前本机已安装的最高版本号；否则为 null。
  final int? installedVersion;

  final String? reviewedBy;
  final String? reviewReference;
  final DateTime? reviewedAt;

  /// 基于规范化载荷计算的 64 位小写十六进制 SHA-256（仅格式解析有效时非空）。
  final String? payloadSha256;

  /// 允许提交导入（含幂等重入；前端对 `alreadyImported` 可给出明确幂等提示）。
  bool get canImport =>
      issues.isEmpty &&
      diff.conflictCount == 0 &&
      (status == ContentPackageStatus.newPackage ||
          status == ContentPackageStatus.upgrade ||
          status == ContentPackageStatus.alreadyImported);
}
```

### 2.6 `ContentPackageImportReceipt`（单事务导入回执）

```dart
final class ContentPackageImportReceipt {
  const ContentPackageImportReceipt({
    required this.packageId,
    required this.version,
    required this.payloadSha256,
    required this.appliedDiff,
    required this.alreadyImported,
  });

  final String packageId;
  final int version;
  final String payloadSha256;
  final ContentPackageDiffSummary appliedDiff;
  final bool alreadyImported;
}
```

### 2.7 `InstalledContentPackage`（已导入词库包清单项）

```dart
final class InstalledContentPackage {
  InstalledContentPackage({
    required this.packageId,
    required this.version,
    required this.reviewedBy,
    required this.reviewReference,
    required DateTime reviewedAt,
    required DateTime importedAt,
    required this.itemCount,
  }) : reviewedAt = reviewedAt.toUtc(),
       importedAt = importedAt.toUtc();

  final String packageId;
  final int version;
  final String reviewedBy;
  final String reviewReference;
  final DateTime reviewedAt;
  final DateTime importedAt;
  final int itemCount;
}
```

---

## 3. 仓储与用例契约

### 3.1 `ContentPackageRepository`（`lib/features/content_import/domain/content_package_repository.dart`）

```dart
abstract interface class ContentPackageRepository {
  /// 按 `imported_at DESC, package_id ASC, version DESC` 返回全部已导入词库包。
  Future<Result<List<InstalledContentPackage>>> listInstalledPackages();

  /// 纯只读预检：解析、严格门禁校验、计算规范 SHA-256、与本机内容库逐行比对差异与冲突。
  /// 严禁写入任何表。
  Future<Result<ContentPackageInspection>> inspectPackageJson(String rawJson);

  /// 单事务导入：复核全部校验与冲突，原子写入新增内容与 `seed_imports` 收据；
  /// 任一失败自动回滚，绝不触碰任何用户学习表。
  Future<Result<ContentPackageImportReceipt>> importPackageJson(String rawJson);
}
```

### 3.2 Application 用例（`lib/features/content_import/application/content_package_use_cases.dart`）

- `ListInstalledContentPackages(ContentPackageRepository)` → `Future<Result<List<InstalledContentPackage>>> call()`
- `InspectContentPackage(ContentPackageRepository)` → `Future<Result<ContentPackageInspection>> call(String rawJson)`
- `ImportContentPackage(ContentPackageRepository)` → `Future<Result<ContentPackageImportReceipt>> call(String rawJson)`

---

## 4. 平台文件网关与 Provider 装配（对话 01 维护）

### 4.1 `ContentPackageFileGateway`（`lib/app/composition/content_package_file_gateway.dart`）

```dart
enum ContentPackageFileStatus { completed, cancelled, failed }

final class ContentPackageFilePickOutcome {
  const ContentPackageFilePickOutcome({
    required this.status,
    this.content,
    this.fileName,
    this.errorCode,
  });

  final ContentPackageFileStatus status;
  final String? content;
  final String? fileName;
  final String? errorCode;
}

abstract interface class ContentPackageFileGateway {
  Future<ContentPackageFilePickOutcome> pickPackageFile();
}
```

- 原生 iOS `MethodChannel` 复用 `com.lovmus.etyra/backup_files` 通道的新增方法 `pickContentPackageFile`，调用 `UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json, UTType.plainText, UTType.data], asCopy: true)` 以兼容 `.json` 与 `.etyra` 文件；限制最大体积 `25 MB` 并校验 UTF-8 文本解码。

### 4.2 稳定错误码

| 类别 | 错误码 | 含义 |
| --- | --- | --- |
| 文件选择网关 | `content_import.file_picker_busy` | 文件选择器已打开，禁止并发重入 |
| 文件选择网关 | `content_import.file_picker_unavailable` | 当前运行环境不支持原生文件选择器 |
| 文件选择网关 | `content_import.no_presenter` | 无法获取当前 iOS 顶层视图控制器 |
| 文件选择网关 | `content_import.file_too_large` | 词库包文件超过 25 MB 上限 |
| 文件选择网关 | `content_import.invalid_utf8` | 文件不是有效的 UTF-8 文本（如误选 `.xlsx` / `.zip` 等二进制文件） |
| 文件选择网关 | `content_import.file_read_failed` | 读取所选文件失败 |
| 包格式与审核门禁 | `seed.malformed_json` / `seed.unsupported_format` / `seed.unsupported_format_version` / `seed.record_not_approved` / `seed.record_not_verified` / `seed.source_not_redistributable` / `seed.attribution_required` / `seed.dangling_component` / `seed.dangling_example` / `seed.unknown_field` 等 | 完整沿用 `SeedPackageLoader` 与 `SeedImporter` 冻结错误码 |
| 版本与冲突 | `seed.version_payload_changed` / `seed.downgrade_rejected` / `seed.existing_content_changed` | 同版本载荷变更、降级或同稳定 ID 字段冲突 |
| 存储 | `seed.import_failed` / `storage.read_failed` | SQLite 读写失败（写入失败已自动回滚） |

### 4.3 后续 Provider 装配（待 `BE-11` 合入后由对话 01 在 `lib/app/composition/providers.dart` 启用）

- `contentPackageFileGatewayProvider`（对话 01 先行就位）
- `contentPackageRepositoryProvider` → `DriftContentPackageRepository(ref.watch(appDatabaseProvider))`
- `listInstalledContentPackagesProvider` → `ListInstalledContentPackages(...)`
- `inspectContentPackageProvider` → `InspectContentPackage(...)`
- `importContentPackageProvider` → `ImportContentPackage(...)`

---

## 5. ET-11：复习统计与难点词回顾（ADR-036）

### 5.1 原则与边界

1. **只读诚实统计，零焦虑、零虚构**：
   - 所有指标均由本地 SQLite（`roots`、`words`、`word_components`、`learning_states`、`review_logs`、`study_preferences`）只读聚合生成，**零写入数据库**，不修改 schema（保持 `schemaVersion == 2`）。
   - 遵循 `docs/MEMORY_MODEL_SPEC.md` 与 ADR-023：展示温和活跃天数（近 30 天活跃天数），不展示惩罚性断签红字；无跨天复习样本时 `observedRetention == null`，绝不虚构 0% 或 100%；难点词无已验证词根时 `anchorRootId == null`，绝不臆造词源（ADR-005）。
   - 仅统计仍在当前词库表中存在的条目，不将备份恢复产生的孤儿进度误计入词库总数。
2. **学习日边界一致性**：
   - 近 30 天学习日历严格按 `StudyPreferences.learningDayStartHour`（默认 `04:00`）与 `computeLearningDay(now, learningDayStartHour)` 倒推连续 30 个本地学习日（含今日，按 `learningDay` 升序排列，无记录日 `reviewCount == 0`）。
3. **分层归属**：
   - 后端（对话 03）：`lib/features/review/domain/review_stats_models.dart`、`domain/review_stats_repository.dart`、`application/get_review_stats.dart`、`data/drift_review_stats_repository.dart`、`test/unit/backend/review_stats_test.dart`（纯 Dart，不依赖 Flutter UI）。
   - 前端（对话 02）：`lib/features/review/presentation/review_stats_views.dart`（`FE-18` 预制组件）、`ReviewStatsPage` 与 Tab 0 入口接线（`FE-19`）。
   - 对话 01：在 `BE-12` 合入后于 `lib/app/composition/providers.dart` 装配 `reviewStatsRepositoryProvider` 与 `getReviewStatsProvider`。

### 5.2 冻结领域模型（`lib/features/review/domain/review_stats_models.dart`）

```dart
/// 词根或单词的互斥掌握阶段分布。
final class MasteryBreakdown {
  const MasteryBreakdown({
    required this.totalCount,
    required this.learningCount,
    required this.reviewingCount,
    required this.stableCount,
    required this.leechCount,
  });

  /// 本机词库中该类型的总条目数。
  final int totalCount;

  /// 初学/重学中：`fsrs_state IN ('learning', 'relearning')`，或仅 v1 `stage == 'learning'`。
  final int learningCount;

  /// 巩固复习中：`fsrs_state == 'review'` 且 `(stability == null || stability < 21.0)`，或仅 v1 `stage == 'learned'`。
  final int reviewingCount;

  /// 长期稳定：`fsrs_state == 'review'` 且 `stability >= 21.0`（FSRS 21 天成熟阈值）。
  final int stableCount;

  /// 当前标记为难点词（`is_leech == true`）的数量（与阶段分布正交）。
  final int leechCount;

  int get studiedCount => learningCount + reviewingCount + stableCount;
  int get unstudiedCount => (totalCount - studiedCount).clamp(0, totalCount);
}

/// 单个学习日（遵循 learningDayStartHour 切日）的复习活跃统计。
final class DailyStudyActivity {
  const DailyStudyActivity({
    required this.learningDay,
    required this.reviewCount,
    required this.recalledCount,
    required this.againCount,
  });

  /// `YYYY-MM-DD` 本地学习日标识。
  final String learningDay;
  final int reviewCount;
  final int recalledCount;
  final int againCount;
}

/// 近 30 天跨天复习（`elapsed_days > 0`）的真实保留率摘要。
final class RetentionSummary {
  const RetentionSummary({
    required this.crossDayReviewCount,
    required this.crossDayRecalledCount,
    required this.targetRetention,
  });

  final int crossDayReviewCount;
  final int crossDayRecalledCount;
  final double targetRetention;

  /// 无跨天样本时为 null，绝不虚构 0% 或 100%。
  double? get observedRetention => crossDayReviewCount == 0
      ? null
      : crossDayRecalledCount / crossDayReviewCount;
}

/// 难点词（`is_leech == true`）清单项，可选附带已验证主词根锚点。
final class LeechReviewItem {
  LeechReviewItem({
    required this.contentType,
    required this.contentId,
    required this.displayText,
    required this.meaning,
    required this.lapses,
    required this.reps,
    DateTime? lastStudiedAt,
    this.anchorRootId,
    this.anchorRootDisplayForm,
    this.anchorRootMeaning,
  }) : lastStudiedAt = lastStudiedAt?.toUtc();

  final ContentType contentType;
  final String contentId;
  final String displayText;
  final String meaning;
  final int lapses;
  final int reps;
  final DateTime? lastStudiedAt;

  /// 仅当该单词存在已验证的 `word_components(root)` 时非空；无词根时不臆造。
  final String? anchorRootId;
  final String? anchorRootDisplayForm;
  final String? anchorRootMeaning;

  bool get hasAnchorRoot => anchorRootId != null && anchorRootId!.isNotEmpty;
}

/// 只读学习统计与难点词回顾完整快照。
final class ReviewStatsSnapshot {
  ReviewStatsSnapshot({
    required DateTime generatedAt,
    required this.todayLearningDay,
    required this.rootMastery,
    required this.wordMastery,
    required this.retention,
    required this.totalReviewCount,
    required this.todayReviewCount,
    required Iterable<DailyStudyActivity> recent30Days,
    required Iterable<LeechReviewItem> leechItems,
  }) : generatedAt = generatedAt.toUtc(),
       recent30Days = List.unmodifiable(recent30Days),
       leechItems = List.unmodifiable(leechItems);

  final DateTime generatedAt;
  final String todayLearningDay;
  final MasteryBreakdown rootMastery;
  final MasteryBreakdown wordMastery;
  final RetentionSummary retention;
  final int totalReviewCount;
  final int todayReviewCount;

  /// 固定 30 天，按 `learningDay` 升序（末尾为 `todayLearningDay`）。
  final List<DailyStudyActivity> recent30Days;

  /// 按 `lapses DESC, last_studied_at DESC, content_id ASC` 排序。
  final List<LeechReviewItem> leechItems;

  int get activeDaysLast30 =>
      recent30Days.where((day) => day.reviewCount > 0).length;
}
```

### 5.3 仓储与用例契约

- `ReviewStatsRepository`（`lib/features/review/domain/review_stats_repository.dart`）：
  ```dart
  abstract interface class ReviewStatsRepository {
    /// 只读聚合当前学习统计快照；`now` 省略时取本地当前时间。
    Future<Result<ReviewStatsSnapshot>> getReviewStats({DateTime? now});
  }
  ```
- `GetReviewStats`（`lib/features/review/application/get_review_stats.dart`）：
  ```dart
  final class GetReviewStats {
    const GetReviewStats(this.repository);
    final ReviewStatsRepository repository;

    Future<Result<ReviewStatsSnapshot>> call({DateTime? now}) =>
        repository.getReviewStats(now: now);
  }
  ```
- 后续 Provider 装配（待 `BE-12` 合入后由对话 01 在 `lib/app/composition/providers.dart` 启用）：
  - `reviewStatsRepositoryProvider` → `DriftReviewStatsRepository(ref.watch(appDatabaseProvider))`
  - `getReviewStatsProvider` → `GetReviewStats(ref.watch(reviewStatsRepositoryProvider))`

---

## 6. ET-13：本地每日温和复习提醒（ADR-037）

### 6.1 原则与边界

1. **纯本地离线、反焦虑、零第三方插件**：
   - 仅使用 iOS 原生 `UserNotifications`（`UNUserNotificationCenter` + `UNCalendarNotificationTrigger`）实现每日固定时间重复本地提醒，不引入第三方通知插件、不依赖网络推送、不申请角标红点（仅申请 `.alert` 与 `.sound`，不申请 `.badge`）。
   - **默认关闭、按需授权**：冷启动绝不主动弹出系统通知权限窗；仅当用户在「设置 → 每日复习提醒」主动开启开关时才请求系统授权。
   - **固定覆盖标识**：使用唯一请求 ID `com.lovmus.etyra.daily_review_reminder`；修改时间自动覆盖旧计划，关闭立即取消计划，避免通知重复堆积。
   - **权限诚实降级**：系统权限为 `denied` 时不伪装已开启，明确提示用户并可跳转系统设置；非 iOS 或缺少原生通道时诚实返回 `unavailable`。
2. **零 Schema 变动与备份双向兼容**：
   - 保持 `AppDatabase.schemaVersion == 2` 不变，复用现有 `study_preferences` 白名单表与 `StudyPreferences` 模型新增 3 个向后兼容字段：
     - `dailyReminderEnabled`（键名 `daily_reminder_enabled`，`bool`，默认 `false`）
     - `dailyReminderHour`（键名 `daily_reminder_hour`，`int`，范围 `0..23`，默认 `20`）
     - `dailyReminderMinute`（键名 `daily_reminder_minute`，`int`，范围 `0..59`，默认 `0`）
   - `DriftStudyBackupRepository` 同步允许导出/校验/合并恢复这 3 个偏好键；不含这 3 个键的旧版 v1 备份文件继续无损导入并回退默认值。

### 6.2 `StudyPreferences` 增量字段（`lib/features/review/domain/review_models.dart`）

```dart
// 在既有 StudyPreferences 上向后兼容新增（全部带默认值，不破坏既有构造调用）：
static const defaultDailyReminderEnabled = false;
static const defaultDailyReminderHour = 20;
static const minDailyReminderHour = 0;
static const maxDailyReminderHour = 23;
static const defaultDailyReminderMinute = 0;
static const minDailyReminderMinute = 0;
static const maxDailyReminderMinute = 59;

final bool dailyReminderEnabled;
final int dailyReminderHour;
final int dailyReminderMinute;
```

- `isValid` 同步校验 `0 <= dailyReminderHour <= 23` 且 `0 <= dailyReminderMinute <= 59`。
- `DriftStudyPreferencesRepository` 新增白名单键常量：
  - `keyDailyReminderEnabled = 'daily_reminder_enabled'`
  - `keyDailyReminderHour = 'daily_reminder_hour'`
  - `keyDailyReminderMinute = 'daily_reminder_minute'`

### 6.3 平台提醒网关（`lib/app/composition/daily_reminder_gateway.dart`，对话 01 维护）

```dart
enum DailyReminderPermissionStatus {
  notDetermined,
  authorized,
  denied,
  unavailable,
}

enum DailyReminderActionStatus {
  completed,
  permissionDenied,
  unavailable,
  failed,
}

final class DailyReminderActionOutcome {
  const DailyReminderActionOutcome({
    required this.status,
    this.errorCode,
  });

  final DailyReminderActionStatus status;
  final String? errorCode;
}

abstract interface class DailyReminderGateway {
  Future<DailyReminderPermissionStatus> getPermissionStatus();
  Future<DailyReminderPermissionStatus> requestPermission();
  Future<DailyReminderActionOutcome> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
  });
  Future<DailyReminderActionOutcome> cancelDailyReminder();
  Future<bool> openSystemSettings();
}
```

- 原生 iOS `MethodChannel` 名称：`com.lovmus.etyra/daily_reminder`。
- 稳定错误码：`reminder.invalid_time`、`reminder.permission_denied`、`reminder.schedule_failed`、`reminder.cancel_failed`、`reminder.unavailable`。
- Provider 装配：`dailyReminderGatewayProvider`（对话 01 在 `lib/app/composition/providers.dart` 装配）。

---

## 7. ET-12：原生离线英语发音（ADR-038）

### 7.1 原则与边界

1. **100% 离线、零第三方插件、诚实范围**：
   - 使用 iOS 原生 `AVFoundation`（`AVSpeechSynthesizer` + `AVSpeechUtterance`）经 `MethodChannel('com.lovmus.etyra/pronunciation')` 实现英文单词离线朗读，不联网、不下载大体积音频包、不引入第三方 TTS 插件。
   - **仅朗读英文单词**：在单词详情页、每日复习单词卡与自由学习单词卡提供一键点读与可选「显示答案自动朗读」；不对拉丁/希腊词根词缀片断强行调用英语 TTS 拼读，避免误导读音。
   - 播报前采用 `.playback` + `.spokenAudio` + `[.duckOthers]` 音频会话配置（静音键下点读仍可清晰发声，且不粗暴中断后台音频）；新播报自动中断上一段，离开学习页自动停止。
   - 非 iOS 或通道缺失环境诚实返回 `unavailable`，不假装已播放、不抛出未捕获异常。
2. **零 Schema 变动与备份双向兼容**：
   - 保持 `AppDatabase.schemaVersion == 2` 不变，在 `StudyPreferences`、`DriftStudyPreferencesRepository` 与 `DriftStudyBackupRepository` 白名单中向后兼容扩展 2 个字段：
     - `pronunciationAccent`（键名 `pronunciation_accent`，枚举 `PronunciationAccent`，取值 `'en-US'` / `'en-GB'`，默认 `PronunciationAccent.enUs`）
     - `autoPlayPronunciation`（键名 `auto_play_pronunciation`，`bool`，默认 `false`）
   - 旧版库与旧版备份缺少这 2 个键时自动回退默认值 `en-US / false`；备份含未知口音值时在预检和导入阶段 fail-closed 拦截。

### 7.2 领域枚举与 `StudyPreferences` 增量字段（`lib/features/review/domain/review_models.dart`）

```dart
enum PronunciationAccent {
  enUs('en-US'),
  enGb('en-GB');

  const PronunciationAccent(this.bcp47Tag);
  final String bcp47Tag;

  static PronunciationAccent? fromStorage(String raw) => switch (raw) {
    'en-US' => PronunciationAccent.enUs,
    'en-GB' => PronunciationAccent.enGb,
    _ => null,
  };
}

// 在既有 StudyPreferences 上向后兼容新增（带默认值，不破坏既有构造调用）：
static const defaultPronunciationAccent = PronunciationAccent.enUs;
static const defaultAutoPlayPronunciation = false;

final PronunciationAccent pronunciationAccent;
final bool autoPlayPronunciation;
```

- `DriftStudyPreferencesRepository` 新增白名单键常量：
  - `keyPronunciationAccent = 'pronunciation_accent'`
  - `keyAutoPlayPronunciation = 'auto_play_pronunciation'`

### 7.3 平台发音网关（`lib/app/composition/pronunciation_gateway.dart`，对话 01 维护）

```dart
enum PronunciationStatus { completed, unavailable, failed }

final class PronunciationOutcome {
  const PronunciationOutcome({required this.status, this.errorCode});

  final PronunciationStatus status;
  final String? errorCode;
}

abstract interface class PronunciationGateway {
  Future<PronunciationOutcome> speak({
    required String text,
    required String languageTag,
  });

  Future<void> stop();
}
```

- 原生 iOS `MethodChannel` 名称：`com.lovmus.etyra/pronunciation`。
- 允许语言白名单：`en-US`、`en-GB`。
- 稳定错误码：`pronunciation.empty_text`、`pronunciation.unsupported_language`、`pronunciation.unavailable`、`pronunciation.speak_failed`。
- Provider 装配：`pronunciationGatewayProvider`（对话 01 在 `lib/app/composition/providers.dart` 装配）。




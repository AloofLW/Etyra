# Etyra v0.5 共享契约（ET-14 词缀体系与构词探索）

本契约基于 `docs/CONTRACTS_V0_1.md`、`docs/CONTRACTS_V0_4.md`、ADR-023、ADR-025、ADR-031 与 **ADR-039** 冻结，供对话 01（项目管理与集成）、对话 02（前端）与对话 03（后端）共同遵守。

---

## 1. 架构边界与铁律

1. **零 Schema 变动，复用现有 v2 内容表**：
   - `AppDatabase.schemaVersion` 保持为 `2`，直接复用既有 `affixes` 与 `word_components(component_type = 'affix')` 表，无需数据库迁移或 `build_runner`。
2. **四 Tab 单一职责保持不变（ADR-031）**：
   - 严禁新增第 5 个底部 Tab。在 Tab 1（「词根」）顶部提供克制的「词根 / 词缀」分段切换（默认停留在「词根」，保证所有既有词根测试与使用习惯零破坏）。
3. **词源与词缀内容诚实边界（ADR-005 / ADR-025）**：
   - 词缀与词缀-单词构词关系须全部来自经人工签核、具备明确开放许可（如 English Wiktionary CC BY-SA 4.0 固定修订 `oldid`）的合规种子包；无已验证词缀关系时不臆造拆解。
   - **不强行朗读词缀片断**（延续 ADR-038）：离线英语发音仅针对词缀详情中关联的完整英文单词，不对 `re-` / `-ment` 等词缀片断调用英文 TTS。
4. **向后兼容**：
   - 独立新增 `AffixRepository` 接口（不改动既有 `RootRepository` 签名，保持 `test/support/` 与既有单测/Widget 测试源码兼容）。
   - `CatalogOverview` 增量扩展可选字段 `affixCount = 0`（默认 0，零破坏既有构造调用）。

---

## 2. 冻结领域模型与仓储契约

### 2.1 `CatalogOverview` 兼容扩展（`lib/features/shared/domain/catalog_overview.dart`）

```dart
final class CatalogOverview {
  const CatalogOverview({
    required this.rootCount,
    required this.wordCount,
    this.affixCount = 0,
  }) : assert(rootCount >= 0 && wordCount >= 0 && affixCount >= 0);

  final int rootCount;
  final int wordCount;
  final int affixCount;
}
```

- `DriftContentRepository.getCatalogOverview()` 与 `InMemoryContentRepository.getCatalogOverview()` 同步返回真实 `affixCount`（`SELECT COUNT(*) FROM affixes`）。

### 2.2 `AffixDetail`（`lib/features/roots/domain/root.dart`）

在既有 `lib/features/roots/domain/root.dart` 中紧邻 `Affix` / `RootDetail` 新增不可变 `AffixDetail`：

```dart
final class AffixDetail {
  AffixDetail({
    required this.affix,
    required Iterable<Word> words,
    required Iterable<Root> roots,
    required Iterable<WordComponent> components,
  }) : words = List.unmodifiable(words),
       roots = List.unmodifiable(roots),
       components = List.unmodifiable(components);

  final Affix affix;
  final List<Word> words;
  final List<Root> roots;
  final List<WordComponent> components;
}
```

- `words`：按 `normalized_word ASC, id ASC` 稳定排序返回该词缀通过 `word_components(component_type = 'affix')` 关联的全部单词。
- `components`：这些关联单词的全部 `word_components`（按 `word_id, component_type, component_id, role` 排序）。
- `roots`：这些关联单词共同涉及的已入库词根（按 `id ASC` 排序）。

### 2.3 `AffixRepository`（`lib/features/roots/domain/affix_repository.dart`）

```dart
abstract interface class AffixRepository {
  Future<Result<Page<Affix>>> listAffixes({
    String? query,
    AffixKind? kind,
    String? cursor,
    int limit = 30,
  });

  Future<Result<AffixDetail>> getAffixDetail(String affixId);
}
```

#### 分页、过滤与错误语义
- `limit <= 0` → `Failure(FailureKind.validation, 'pagination.invalid_limit')`。
- `kind == AffixKind.unknown` → `Failure(FailureKind.validation, 'affix.invalid_kind')`。
- `kind` 合法取值：`null`（全部）、`AffixKind.prefix`、`AffixKind.suffix`、`AffixKind.other`。
- `query`：对 `form || ' ' || meaning` 做去除首尾空白、大小写无关子串匹配。
- 排序：按 `id ASC` 稳定分页。
- Cursor scope 编入 `kind`：无 `kind` 时为 `'affixes'`，有 `kind` 时为 `'affixes:${kind.name}'`；跨 `kind`、跨 `query` 或损坏 cursor 统一返回 `Failure(FailureKind.validation, 'pagination.invalid_cursor')`。
- `getAffixDetail(affixId)`：找不到词缀返回 `Failure(FailureKind.notFound, 'affix.not_found')`。
- `DriftContentRepository` 与 `InMemoryContentRepository` 均须实现 `AffixRepository` 并保证结果与错误码完全一致。

### 2.4 Application 用例（`lib/features/roots/application/affix_queries.dart`）

- `ListAffixes(AffixRepository)`：
  ```dart
  Future<Result<Page<Affix>>> call({
    String? query,
    AffixKind? kind,
    String? cursor,
    int limit = 30,
  })
  ```
- `GetAffixDetail(AffixRepository)`：
  ```dart
  Future<Result<AffixDetail>> call(String affixId)
  ```

---

## 3. Provider 装配计划（待 `BE-15` 合入后由对话 01 在 `lib/app/composition/providers.dart` 启用）

- `affixRepositoryProvider` → `ref.watch(driftContentRepositoryProvider)`
- `listAffixesProvider` → `ListAffixes(ref.watch(affixRepositoryProvider))`
- `getAffixDetailProvider` → `GetAffixDetail(ref.watch(affixRepositoryProvider))`

---

## 4. 开放许可词缀内容包规范（ET-14 Batch 6）

- 格式：标准 `etyra-seed-package` v1 UTF-8 JSON（`assets/seed/etyra_v0_5_affixes_batch6.json`），经 `SeedPackageLoader` 全门禁校验与 `LovMus` 正式签核后注册至 `seed_bootstrap.dart`。
- 稳定 ID 规范：
  - 前缀：`affix.prefix.<slug>`（如 `affix.prefix.re`、`affix.prefix.un`）
  - 后缀：`affix.suffix.<slug>`（如 `affix.suffix.ment`、`affix.suffix.able`）
  - 复合/其他：`affix.other.<slug>`
- 来源证据：每条词缀与 `word_components(componentType: 'affix')` 均须携带可追溯开放许可来源（如 English Wiktionary 固定修订 URL `oldid`，`CC BY-SA 4.0`，含明确 `attributionText`），避开 `docs/MORPHOLOGY_CROSS_SENSE_WARNINGS.csv` 同形跨义陷阱。

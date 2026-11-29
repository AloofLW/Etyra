# SeedPackage 载荷与加载方案提案（BE-01，待对话 01 审定）

状态：**提案 + 已实现的数据层门禁**。不修改共享消费契约；不读取、不导入 Muse 工作簿。

## 流水线

```text
Muse 工作簿(待审核, 不可导入)
   └─ 独立、可审计的“人工审校 → 导出”步骤（尚不存在；由对话 01 / Muse / 用户决定）
        └─ etyra-seed-package v1 JSON  ──►  SeedPackageLoader（纯函数、严格门禁）
                                              └─ SeedPackage ──► SeedImporter（单事务、增量、幂等）──► SQLite
```

`SeedPackageLoader`（`lib/features/content_import/data/seed_package_loader.dart`）只解析 JSON 字符串，不接触数据库。`inspect()` 返回全部问题（`path` + 稳定 `code`，不含内容正文，最多 200 条）；`load()` 返回 `Result<SeedPackage>`，失败为 `validation` 且 `messageKey` 为第一条问题的 code。`SeedImporter` 对同一包仍独立再校验（双重门禁）。

## JSON 格式 `etyra-seed-package` formatVersion 1

顶层键（未知键一律拒绝）：`format`、`formatVersion`、`packageId`、`version`(正整数)、`review{reviewedBy, reviewReference, reviewedAt(必须带时区), approvedForRedistribution(必须为 true)}`、`sources[]`、`roots[]`、`affixes[]`、`words[]`、`components[]`、`examples[]`。

- `sources[]`：`id,title,licenseName` 必填，`url` 或 `locator` 至少一项；可选 `publisher,edition,licenseUrl,attributionText,accessedAt`；**`redistributionDecision` 必须等于 `approved_for_redistribution`**。各记录以 `sourceIds` 引用来源注册表（保证同一 source id 只有一份定义，直接消除 Muse 中“21 个多版本来源 ID”问题）。
- 每条 root/affix/word/component/example 必须 `reviewStatus == "approved"`；root/affix 另须 `verificationStatus == "verified"`。
- word 的 `definition` 与 `translation`（中文释义）均必填且非空白；可选字段只能显式 `null` 或省略，不能是空串。
- component 的目标必须在同包内存在（root→roots，affix→affixes）；`confidence` ∈ [0,1]；无重复、无悬空例句。
- 枚举（affix kind、component type/role、verificationStatus）使用 domain 现有取值，未知值拒绝（不降级）。

## 强制阻断（均有测试，见 `test/unit/backend/seed_pipeline_test.dart`）

| 阻断对象 | code |
| --- | --- |
| `candidate_only` / `unverified` / `decided_by_agent` / `pending` / 大小写变体 / 缺失 reviewStatus | `seed.record_not_approved` |
| root/affix `unverified` 或 `disputed` | `seed.record_not_verified` |
| 来源 `do_not_redistribute_pending` / `verification_only_pending` / `conditional_pending` / `citation_only` / `do_not_use` / 缺失 | `seed.source_not_redistributable` |
| CC BY / CC BY-SA 系列来源缺失或空白 `attributionText`（ADR-029；允许 CC0 / Public Domain 无署名） | `seed.attribution_required` |
| 空/空白释义、空中文释义 | `seed.required_text_missing` |
| 悬空组件（如 `RC-136` 类）/ 悬空例句 | `seed.dangling_component` / `seed.dangling_example` |
| 重复 ID / 重复来源 / 重复组件 | `seed.duplicate_id` / `seed.duplicate_source_id` / `seed.duplicate_component` |
| 未知来源引用、无来源 | `seed.unknown_source` / `seed.source_or_license_missing` |
| 未知字段、未知枚举、时间无时区、坏 confidence、版本不支持、空包、非 JSON（含 xlsx 字节） | `seed.unknown_field` / `seed.invalid_enum` / `seed.invalid_timestamp` / `seed.invalid_confidence` / `seed.unsupported_format(_version)` / `seed.empty_package` / `seed.malformed_json` |

Loader 从不“修复”输入（不补词根、不替换 `RC-136`、不把空释义改为占位）。

## 已验证的导入语义（内存 SQLite，合成 `TEST_ONLY` 数据）

- 幂等：同包再导入 `alreadyImported = true`，只有 1 条 receipt；元素顺序不同的等价包同样幂等。
- 同版本不同载荷 → `Conflict seed.version_payload_changed`；新版本改写既有稳定 ID → `Conflict seed.existing_content_changed` 且**新增词条也不写入**；降级 → `seed.downgrade_rejected`。
- 新版本只增不改：新增内容成功，既有行与 `learning_states` 逐行不变。
- 事务回滚：在 `examples` 插入处注入触发器失败，roots/affixes/words/components/seed_imports 全部为 0；移除故障后重试成功。
- 进度保护：导入前预置 `learning_states`（含内容尚未到达的 ID），导入前后整表逐行相同，`study_*` 表不被写入。

## 对话 01 需要决策 / 未决

1. **“审校→导出”步骤归属**：谁把 Muse 工作簿的已批准子集转换为本格式（含 14 条 `attach_to` 的目标 ID 与语义、`I`/`he` 策略、46 个空释义、2 个悬空组件）？该步骤须产出审核人/依据，不应由 loader 推断。
2. **`approved` 的含义**：建议仅限“人工审核并记录审核人”的状态，`decided_by_agent` 永不映射为 `approved`。
3. **署名强制（已由 ADR-029 裁定并在 BE-03 落地）**：`SeedPackageLoader` 与 `SeedImporter` 对 CC BY / CC BY-SA 系列许可强制要求非空 `attributionText`（缺失或空白返回 `seed.attribution_required`），CC0 / Public Domain 允许省略或为 `null`。
4. **导入审计体积**：`seed_imports.payload_json` 保存全文；5,000+ 词包会使 DB 明显膨胀。建议后续（需 schema 迁移提案）改存规范 SHA-256 + 计数。
5. **内容勘误/退役**：当前“已有稳定 ID 内容不得变化”阻止所有勘误。需 ADR 定义勘误版本（带 `supersedes` 与审核依据）与退役标记，且不得物理删除有学习引用的内容。
6. 无需改动 `pubspec.*`、codegen 或 schema。

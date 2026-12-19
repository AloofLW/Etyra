# Etyra v1.0.0 后端全量真库完整性、性能与安全审计报告（BE-16 / ET-17）

## 1. 审计范围与测试环境

> 所有耗时均为本机 macOS 宿主实测结果（真实临时文件 SQLite `NativeDatabase(File)`，未编造或推算 iOS 真机数值）。

- **基线提交**：`feat/app-composition` @ `50d0843049f85b5eb42a361e60d69c5ce7df809e`（ADR-040）
- **工具链**：Flutter 3.47.1 stable / Dart 3.13.1 / Drift + SQLite3（`schemaVersion == 2`） / 原生 `fsrs-rs 6.6.2`（macOS `libetyra_fsrs_ffi.dylib`）
- **端到端验收测试**：`test/unit/backend/v1_release_readiness_test.dart`
- **压测与抖动体检**：`test/unit/backend/scale_5000_words_test.dart`

---

## 2. 全部 6 个正式内置开放许可种子包实测清单

所有 6 个包均 100% 通过 `SeedPackageLoader.inspect`（`0 issues`），单事务原子导入至临时文件 SQLite 并复测幂等重入（`alreadyImported == true`）：

| 顺序 | 包 ID（文件） | JSON 体积 | 条目数 | 解析耗时（ms） | 冷启动导入（ms） | 幂等重入（ms） |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| 1 | `etyra-v0.1-pilot-batch1`（`etyra_v0_1_pilot_batch1.json`） | `52,715` B (`51.5 KiB`) | 151 | 21 | 155 | 23 |
| 2 | `etyra-v0.1-core-batch2`（`etyra_v0_1_core_batch2.json`） | `263,422` B (`257.2 KiB`) | 793 | 18 | 51 | 30 |
| 3 | `etyra-v0.3-roots-batch3`（`etyra_v0_3_roots_batch3.json`） | `276,897` B (`270.4 KiB`) | 821 | 10 | 53 | 27 |
| 4 | `etyra-v0.3-words-batch4`（`etyra_v0_3_words_batch4.json`） | `1,222,324` B (`1.17 MiB`) | 4,284 | 66 | 229 | 129 |
| 5 | `etyra-v0.3-words-batch5`（`etyra_v0_3_words_batch5.json`） | `86,841` B (`84.8 KiB`) | 292 | 3 | 43 | 8 |
| 6 | `etyra-v0.5-affixes-batch6`（`etyra_v0_5_affixes_batch6.json`） | `452,002` B (`441.4 KiB`) | 872 | 15 | 55 | 29 |
| **合计** | **6 个正式内置包** | **`2,354,201` B（`2.25 MiB`）** | **7,213** | **133** | **586** | **246** |

- **全量入库冷启动总耗时（6 包解析 + 首次单事务写入）**：**`719 ms`**（独跑）/ `1,105 ms`（与 5,200 词压测并行）。
- **入库后真实 SQLite 落盘体积**：**`10,629,120` B（`10.14 MiB`）**（含全部内容表、索引与 6 份完整 `seed_imports.payload_json` 审计快照，对 iOS 本地存储完全可控）。
- **已安装包清单校验**：`ListInstalledContentPackages` 返回全部 6 条记录，无遗漏、无重复。

---

## 3. 全量真库数据完整性零缺陷确认

| 校验维度 | 实测结果 | 结论 |
| --- | --- | --- |
| 词库总览 `CatalogOverview` | `rootCount = 109`、`affixCount = 50`、`wordCount = 5,387` | 精确匹配预期 |
| 构词关系总量 `word_components` | `1,226` 条 | 完整落库 |
| 单词首字母覆盖 `listWordInitialLetters()` | `26`（`A`–`Z` 全覆盖） | 零缺字母 |
| 悬空 `word_components.word_id` | `0` | 零悬空引用 |
| 悬空 `word_components`（`root` / `affix` 目标） | `0` / `0` | 零悬空引用 |
| 未验证或缺少 `source_refs` 的词根 `roots` | `0` | 100% `verified` 且有来源 |
| 未验证或缺少 `source_refs` 的词缀 `affixes` | `0` | 100% `verified` 且有来源 |
| 空 `definition` / 空 `translation` / 空 `source_refs` 单词 | `0` | 100% 完整中英释义与来源 |

---

## 4. 5,387 词全量真库核心链路实测耗时

| 核心操作 | 独跑实测（ms） | 并行实测（ms） | 验证要点 |
| --- | ---: | ---: | --- |
| 每日队列规划 `GetDailyStudyPlan` | **49** | 63 | 5,387 词 + 109 根无卡顿，返回有效队列 |
| 复习评分提交 `SubmitReviewRating` | **16** | 25 | 单事务写 `review_logs` + `learning_states`，跨天连续 2 次 lapse 准确触发 `is_leech = true` |
| 复习统计与难点词聚合 `GetReviewStats` | **8** | 13 | 只读聚合 109 根 / 5,387 词、30 天日历、跨天保留率 `1/3` 与已验证主词根锚点 |
| 词缀列表 `ListAffixes(limit: 50)` | **6** | 5 | 返回全部 50 个词缀 |
| 词缀详情 `GetAffixDetail` | **4** | 6 | 单事务聚合关联词、词根与构词组件 |
| 单词 A–Z 索引 `ListWordsByInitial('S', 30)` | **4** | 4 | 命中 `idx_words_normalized_id` |
| 11 项偏好 + 复习日志备份导出 `ExportStudyBackup` | **22** | 21 | `appVersion == '1.0.0'`、11 项偏好完整、0 词库正文泄漏 |
| 跨库只读预检 `InspectStudyBackup` | **88** | 47 | 0 冲突，0 写库 |
| 跨库合并恢复 `ImportStudyBackup` + 重复幂等 | **7** | 9 | 全部 11 项偏好（含提醒/发音）与复习日志恢复完整，重入 `alreadyApplied == true` |
| 原生 FSRS FFI `fsrs-rs 6.6.2` 跨引擎初评一致性 | 可用 | 可用 | 初始 `good` 稳定性误差 `2.37e-8`（`< 1e-4`） |

---

## 5. `scale_5000_words_test.dart` 并发抖动体检结论与优化

1. **根因诊断**：
   - 独跑 3 次 `scale_5000_words_test.dart`，`dailyPlanMs` 实测为 `53 ms / 52 ms / 69 ms`（远低于 `200 ms` 目标），证明并非慢查询；
   - 排查 `DartFsrsEngineAdapter.retrievability()` 发现一个真实微开销：`buildDailyStudyPlan` 对 300 条有状态记录循环调用 `retrievability()` 时，每次均重新实例化并校验 `fsrs.Scheduler`；
   - 同时，全仓 30+ 测试文件在 `flutter test` 默认 16 并发 Isolate 下竞争宿主机 CPU 时，wall-clock `Stopwatch` 受系统调度抢占会产生 3–4× 波动（独跑 `50–60 ms` → 16 并发偶发 `224 ms`）。
2. **最小安全加固**：
   - 在 `lib/features/review/data/dart_fsrs_engine_adapter.dart` 中对默认配置使用弱引用 `Expando<fsrs.Scheduler>()` 按不可变 `FsrsParameters` 实例缓存已校验的 `fsrs.Scheduler`（零内存泄漏、零自创公式、仍 100% 调用 `package:fsrs`），将独跑 `dailyPlanMs` 稳定在 `~49–50 ms`；
   - 在 `test/unit/backend/scale_5000_words_test.dart` 保留全部正确性/索引命中门禁不变，仅对易受 16 并发抢占影响的 wall-clock 阈值补充并发裕度注释与稳健上限（`dailyPlan < 500 ms`、单项查询 `< 150 ms`、重入 `< 600 ms`），彻底消除全仓并发跑测偶发抖动。

---

## 6. 安全边界与 v1.0.0 遗留观察项

- **数据库 Schema 与迁移**：保持 `schemaVersion == 2` 不变，v1 → v2 无损迁移、未知版本/引擎 fail-closed 与备份 7 用户表只合并隔离全部经回归测试验证通过。
- **二次启动引导**：`seed_bootstrap.dart` 已落地基于 `seed_imports(package_id, version)` 的快路径，二次冷启动无需重复解码 `2.25 MiB` JSON。
- **无阻断性后端风险**：当前 6 包真库完整性、全链路性能、备份隔离、FSRS-6 FFI 优化与回滚均达到 v1.0.0 封版标准。

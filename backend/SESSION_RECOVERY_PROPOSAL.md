# 学习会话跨重启恢复/清理契约提案（BE-02，待对话 01 决策）

状态：**ADR-029 已裁定采纳 P1 + P2 + 时钟回拨保护（暂不采纳 P3），后端契约与实现已在 BE-03 落地**（不改动 `lib/app/composition/providers.dart` 或 schema，待对话 01 装配 provider）。

## 现状事实（均有测试）

1. 会话与卡片快照持久化；重启后，只要知道 `sessionId`，`submitAnswer`/`skipItem`/`abandonSession` 可继续。
2. 契约中**没有任何接口能发现未完成会话的 ID**，UI 冷启动后无法恢复。
3. `startStudySession` 从不关闭旧会话：每次开始都会留下 `active` 行，反复中断会累积孤儿会话（测试：3 次开始 → 3 个 active）。
4. 放弃孤儿会话保留已写入事件与 `learning_states`，行为正确（ADR-015）。
5. 设备时钟早于会话 `started_at` 时，完成/放弃会触发 `CHECK(finished_at >= started_at)`，返回 `Storage`，事件不写入（fail-closed，但用户无法完成该会话，需放弃也同样失败）。

## 生产实例生命周期结论（BE-02 第一部分）

`lib/app/composition/providers.dart` 仅有一个 `appDatabaseProvider`（`Provider<AppDatabase>`，`ref.onDispose` 关闭），所有 Repository 均 `ref.watch` 它，生产路径是单实例。警告只来自测试故意“关闭后重开同一文件”（模拟重启）或“开第二连接”（验证写锁冲突）。已改为：这三个测试调用 `allowIntentionalMultipleDatabases()`（`test/unit/backend/support/drift_test_support.dart`，process 级开关，测试后恢复），其余测试仍保持一测试一实例。`flutter test test/unit/backend/` 现在零 Drift 警告。`test/widget/` 的同类警告不在后端所有权内，需对话 02 另行处理。

## 提案

**P1（推荐，无 schema 变更）— 新增只读查询 + 显式清理：**

```text
findResumableSession() -> Result<ResumableSession?>
ResumableSession { StudySession session, StudyCard currentCard,
                   int completedCount, int skippedCount, int totalCount }
```

- 返回 `status = active` 且最近一次活动最新的会话；无则 `Success(null)`。多于一个时只返回最新一个，其余由 P2 处理。
- 复用已有 `_next` 逻辑，卡片取自快照，因此词库更新不影响恢复中的会话。
- UI 行为（由 02 实施）：启动学习前若有可恢复会话，提示“继续 / 放弃并重新开始”。

**P2 — 过期清理（可与 P1 同批）：** `abandonStaleSessions({Duration olderThan = 24h})`，在应用启动或 `startStudySession` 前调用，将更旧的 `active` 会话置为 `abandoned`（`finished_at = max(now, started_at)`，保留全部事件）。单事务，幂等。用 `max(now, started_at)` 同时修复第 5 点的时钟回拨问题。“最近活动时间”需读取 `study_logs.answered_at` 最大值或回退 `started_at`，无需新列。

**P3（可选，需 schema 迁移 v2，须另批）：** 部分唯一索引“同一 mode 至多一个 active 会话”，使孤儿在数据层不可能累积。需要 `onUpgrade` v1→v2 的增量迁移与旧库测试，影响面较大，建议 P1+P2 先行观察。

**不建议：** 启动时无提示自动恢复或自动放弃用户可见会话；删除孤儿会话的事件。

## 需要对话 01 决策

1. 是否采纳 P1/P2，以及 `ResumableSession` 是否进入 `docs/CONTRACTS_V0_1.md`（它是新增 domain 类型，属于共享契约）。
2. 过期阈值（建议 24h）；`startStudySession` 是否在无提示情况下先清理过期会话。
3. 是否需要 P3 的 schema 迁移。
4. 时钟回拨策略：采纳 `max(now, started_at)`（会让 finished_at 略失真）还是维持 fail-closed。

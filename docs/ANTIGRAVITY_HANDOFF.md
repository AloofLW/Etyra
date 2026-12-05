# Etyra 交接给 Antigravity

> **2026-11-29 协作模式更新（ADR-028）**：用户决定在 Antigravity 中采用 **三对话协作**（`01 项目管理`、`02 前端`、`03 后端`）。所有权矩阵、worktree/分支隔离、交接清单与验收门禁已更新至 `AGENTS.md`、`docs/DEVELOPMENT_RULES.md` 和 `docs/DECISIONS.md`（ADR-028）；当前进度核对与 02/03 首批任务见 `docs/TASKS.md`。下文保留原交接基线与 Muse 审校背景。

交接日期：2026-11-29。用户要求 Antigravity 统一接管后续开发、集成、计划和验收。请先阅读根目录 `AGENTS.md`、本文件和 `docs/MUSE_DELIVERY_AUDIT_20261129.md`，再按需查阅架构、契约及任务文档；保留用户现有工作，不要覆盖或清理未知文件。

## 工程与 Git

- 本地工作目录：`/Users/lovmus/Developer/Etyra`；远端：`https://github.com/AloofLW/Etyra.git`。
- 交接前当前分支为 `feat/app-composition`，截至 `cc4aaac` 的本地与远端该分支一致；该分支相对 `main` 领先 243 次提交，`main` 不是目前的集成基线。交接文档提交可能使数量增加；先执行 `git status`、`git log`、`git worktree list` 核对最新状态。不要直接将 `main` 当作现有完整成果，不要未经检查删除其他 worktree 或合并分支。
- `outputs/` 为未跟踪文件，包含用户数据和交接资料，须保留。Muse 工作簿是本机文件，**不在远端仓库**：`outputs/etyra-muse-review-20261129/Etyra_总交付_20261129.xlsx`。SHA-256：`98cfd60b18904d9d5d8dd60bfb593c93a083e0a096663683826c2c60e267f88f`；若文件缺失，请用户提供原文件，不要用候选词表替代它。
- 本机曾启用 `.githooks/post-commit` 自动推送，提交后确认实际同步状态；不要对远端强推、删除或替换用户数据。先查看工作树和钩子配置。

## 产品与技术基线

Etyra 是离线优先的 iOS 英语词根词缀学习软件：Flutter/Dart、Riverpod、Drift/SQLite、Cupertino；最低 iOS 17.0，用户真机 iPhone 12 Pro、iOS 17.6.1，Bundle ID `com.lovmus.etyra`。以现有 `pubspec.yaml` / `pubspec.lock` 为依赖依据。历史记录的 Flutter 3.47.1、Dart 3.13.1、Xcode 16.2 和测试结果不保证现在仍成立，应在适当时重新验证。

用户确认的首屏与底部导航视觉基线见 ADR-023、`frontend/DESIGN_SPEC.md`：暖纸白、深色较粗文字、赤陶色强调；底栏图标与文字比例适中，无阴影或硬分隔线。支持浅色/深色、动态字体与 VoiceOver。设计改变需听取用户要求。

## 现有功能与实际限制

- 词根/单词浏览与详情已接真实 provider，首页和部分学习流程仍使用明确标示的 fixture；本机正式 SQLite 内容为空的判断来自此前记录，须重新验证，不得假称 Muse 文件已经导入。
- 已有 Drift 学习 session、答题和结束事务，以及内容包导入基础。请核对当前代码与测试，确认真实学习闭环、seed 校验、幂等、数据迁移及错误处理的实际状态。`docs/TASKS.md` 的历史完成项和测试次数不是本轮验收证据。
- v0.1 目标：基础工程、约 50 个经过核验的词根和 300–500 个关联单词、词根和单词学习闭环；v0.2 增加经验证实现的 FSRS、计划统计及学习进度导出/合并恢复；v1.0 扩充经审核高中词库并支持手动词库更新、发音/通知和发布准备。不得自行编造 FSRS 公式或词源。
- 离线学习进度备份与词库内容包分开；词库更新不得重置学习记录或 FSRS 状态，须保留稳定 ID、引用完整性、事务和失败回滚。

## Muse 词库交付与审查

用户提供的工作簿经初步检查：`words` 5,767 个候选、`roots` 109 行；`word_components` 共 912 行、910 个不同词，其中指向现有 109 个根的为 910 行、908 个不同词；两条组件引用悬空。412 项处置为纳入 285、附于他词条 14、不纳入 113，合计 412。全部为候选、未验证或代理决定；词、义、根、关系表均无 `approved`。这不等于已审核的正式词库或 100% 课标覆盖。

详细可复现检查、原始文件位置和修订重点见 `docs/MUSE_DELIVERY_AUDIT_20261129.md`：两个悬空组件；`I` 被排除、`he` 释义为空；14 条附加关系需要明确稳定目标和语义；46 个词缺中文释义；部分来源标记为不允许再分发或仅供查证；课标依据为尚未认证的镜像；问题表有 2,385 条 `open`。这些问题不应被自动忽略、批量标为已批准或作为正式 seed。

首要动作：直接读取和核验用户提供的工作簿，依据审计记录列明可修复问题与需要用户/Muse 决定的内容；保留原件与稳定 ID。对来源、释义、词源或许可无足够证据的项目保留未验证状态。受版权限制的词典材料不得未经相应授权用于分发。

## 推荐执行顺序

1. 检查当前分支、工作树、依赖、实际代码和现有工作簿；识别未跟踪文件，不做破坏性清理。
2. 处理或协调 Muse 处理上述阻塞项，独立核查数据数量、稳定 ID、关系引用、词源来源、许可及适用课标覆盖。需要用户判断的词条与策略明确列出，不虚报审核通过。
3. 与现有 domain/application/data/database 契约比对，设计可追溯、可回滚的内容映射和导入；先在隔离测试数据库验证，保护真实用户进度。
4. 完成词根/单词浏览、学习、持久化和总结的离线闭环；沿用已确认 UI，覆盖空态、错误、动态字体与深浅色。
5. 运行与变更相称的测试和静态分析，处理失败；再通过本地 Xcode 和 iPhone 12 Pro 真机验证。报告实际运行结果、未决问题与风险。
6. 按路线图推进 FSRS、备份和手动词库更新；依赖版本、迁移和内容授权均须按实际版本核查。

## 主要文档

- `docs/PROJECT_OVERVIEW.md`、`docs/PRODUCT_GOAL.md`、`docs/FEATURE_PLAN.md`、`docs/ROADMAP.md`、`docs/TASKS.md`。
- `docs/ARCHITECTURE.md`、`docs/CONTRACTS_V0_1.md`、`docs/DECISIONS.md`、`backend/DATA_MODELS.md`、`backend/DATABASE_SCHEMA.md`、`backend/REPOSITORY_CONTRACTS.md`。
- `frontend/DESIGN_SPEC.md`、`frontend/UI_GUIDELINES.md`、`frontend/INTERACTION_SPEC.md`。
- `docs/MUSE_DELIVERY_AUDIT_20261129.md`、`docs/MUSE_VOCABULARY_HANDOFF.md`、`docs/CONTENT_SOURCE_AUDIT.md`、`docs/reference/wordlists/README.md`。

# Etyra 协作工程基线

## 项目定位

Etyra 是 Flutter + Dart 的 iOS 词根词缀学习应用，采用离线优先、本地 Drift/SQLite、Riverpod 和 Cupertino 风格。首要目标是可验证、可维护的学习闭环，而不是一次性堆叠功能。

## 文档入口

- 总览与版本边界：`docs/PROJECT_OVERVIEW.md`
- 产品目标：`docs/PRODUCT_GOAL.md`
- 开发规则：`docs/DEVELOPMENT_RULES.md`
- 架构：`docs/ARCHITECTURE.md`
- 路线图：`docs/ROADMAP.md`
- 任务清单：`docs/TASKS.md`
- 决策记录：`docs/DECISIONS.md`
- v0.1 共享契约：`docs/CONTRACTS_V0_1.md`
- 前端规范：`frontend/UI_GUIDELINES.md`、`frontend/INTERACTION_SPEC.md`
- 功能与设计规划：`docs/FEATURE_PLAN.md`、`frontend/DESIGN_SPEC.md`
- ET-01 实施蓝图：`docs/IMPLEMENTATION_PLAN.md`
- 后端规范：`backend/DATABASE_SCHEMA.md`、`backend/DATA_MODELS.md`、`backend/REPOSITORY_CONTRACTS.md`、`backend/FSRS_SPEC.md`

## 接手与协作职责

根据用户 2026-11-29 的决定，项目后续由 **Antigravity 统一接手**，负责项目管理、前端、后端、数据库、集成和验收。此前三个 Codex 对话的分工与 ADR-018 的对话专属所有权属于历史工作方式，不再要求 Antigravity 等待原对话；共享 App 入口 `lib/main.dart`、`lib/app/**`、根 `ProviderScope`、全局路由及 provider 装配由当前接手者统一维护。

依旧保持 feature-first 分层、domain/application 契约及来源审核。修改共享接口、数据模型或产品边界时，同步更新对应契约与决策文档。若多个任务并行，应指定文件负责人、隔离 worktree，避免同时修改共享文件。

接手入口：`docs/ANTIGRAVITY_HANDOFF.md`。Muse 词库尚未完成来源、词义与许可审核；在审查和清楚的数据授权前，不得当作正式内容批量导入或对外发布。

## 工作方式

- 先读文档和当前状态，再编辑；保留用户已有修改，不覆盖未知内容。
- 一个任务一个分支或 worktree；不要让多个对话同时编辑同一文件。
- 本项目远端为 `origin`（`https://github.com/AloofLW/Etyra.git`）；本机启用了 `.githooks/post-commit` 自动推送普通分支提交。提交后检查 push 结果；失败需补推。detached HEAD 不自动推送。
- 任何数据模型、Repository 方法或 UI 状态变化，都要同步更新对应契约文档。
- 不执行会改变项目状态的构建、依赖安装、数据库迁移或代码生成命令，除非任务明确授权。
- 不凭空补充词源、释义或例句；每条词源数据必须有可追溯来源或标记为待校验。
- 完成任务必须报告：改动文件、验证结果、未决问题、下一步。

## 当前基线

Flutter iOS 工程和 Git `main` 已初始化；当前工具链为 Flutter 3.47.1 stable、Dart 3.13.1、Xcode 16.2，最低 iOS 部署版本 17.0。Riverpod/Drift 依赖已解析并记录在 `pubspec.lock`。iOS Simulator 与 iPhoneOS 架构不签名构建均通过；用户已确认 Bundle ID `com.lovmus.etyra`，签名安装/启动已在 iPhone 12 Pro（iOS 17.6.1）验证。

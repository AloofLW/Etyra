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
- 记忆模型蓝图（v0.2）：`docs/MEMORY_MODEL_SPEC.md`（ADR-030）

## 接手与协作职责

根据用户 2026-11-29 的最新决定（详见 ADR-028），Etyra 在 Antigravity 中采用 **三个独立对话并行协作**：

- **对话 01（项目管理与集成 / 唯一管理入口）**：用户仅向对话 01 提出需求。对话 01 负责开发规范、技术架构、路线图、任务拆分与派发消息编制、决策记录、跨对话协调、共享契约冻结、分支集成与验收。唯一拥有 `AGENTS.md`、`docs/`、`lib/main.dart`、`lib/app/**`（含根 `ProviderScope`、主题、全局路由及 `lib/app/composition/providers.dart`）、`pubspec.yaml` / `pubspec.lock`、iOS 平台配置（`ios/`）以及 Muse 词库审校协调。
- **对话 02（前端）**：负责 Cupertino 页面、交互、视觉基线落实、可访问性与 Widget 测试。拥有 `frontend/`、`lib/features/*/presentation/`、`test/widget/`；仅消费已冻结的 `domain`/`application` 契约与 `lib/app/composition/providers.dart` 暴露的 provider，不得直接访问数据库或修改共享 App 入口。
- **对话 03（后端）**：负责领域模型、用例编排、Drift/SQLite 数据层、内容导入校验与后端单测。拥有 `backend/`、`lib/features/*/domain/`、`lib/features/*/application/`、`lib/features/*/data/`、`lib/database/`、`test/unit/backend/`；不依赖 Flutter UI，不得修改 `presentation/` 或 `lib/app/**`。

> 跨对话调度方式（ADR-028）：Antigravity 当前不支持由对话 01 向既有顶层对话自动发送消息。用户向对话 01 提出需求后，由对话 01 检查现状并分别为有任务的对话（02/03）生成可直接复制转发的完整任务消息（含目标、允许/禁止修改范围、依赖、验收标准与交付汇报格式；无任务的一方不生成）；用户转回其他对话结果后，由对话 01 检查、集成、更新任务状态并向用户汇报。**未收到其他对话的实际结果前，严禁将任务标记为已完成。**

> 历史说明：此前 2026-11-29 的“Antigravity 统一接手”（ADR-027）已由 ADR-028 演进为 Antigravity 三对话协作；共享 App 入口所有权回归对话 01 独占维护（延续 ADR-018 原则），以防止并行冲突。

依旧保持 feature-first 分层、domain/application 契约及来源审核。修改共享接口、数据模型或产品边界时，须先向对话 01 提案并同步更新对应契约与决策文档。并行开发必须严格隔离分支与 worktree（在 `feat/app-composition` 合入 `main` 前，均以最新 `feat/app-composition` 为集成分支基线），不得共享同一未提交工作区，不得擅自清理其他 worktree、覆盖用户文件或重置学习数据。

接手与交接入口：`docs/ANTIGRAVITY_HANDOFF.md`、详细规则见 `docs/DEVELOPMENT_RULES.md`。Muse 词库原件保存在 `outputs/etyra-muse-review-20261129/`，尚未完成来源、词义、课标与许可审核；在审查通过并获得清晰授权前，不得当作正式内容批量导入或对外发布。

## 工作方式

- 先读文档和当前状态，再编辑；保留用户已有修改，不覆盖未知内容。
- 一个任务一个分支或 worktree；不要让多个对话同时编辑同一文件。
- 本项目远端为 `origin`（`https://github.com/AloofLW/Etyra.git`）；本机启用了 `.githooks/post-commit` 自动推送普通分支提交。提交后检查 push 结果；失败需补推。detached HEAD 不自动推送。
- 任何数据模型、Repository 方法或 UI 状态变化，都要同步更新对应契约文档。
- 不执行会改变项目状态的构建、依赖安装、数据库迁移或代码生成命令，除非任务明确授权。
- 不凭空补充词源、释义或例句；每条词源数据必须有可追溯来源或标记为待校验。
- 完成任务必须报告：改动文件、验证结果、未决问题、下一步。

## 当前基线

Flutter iOS 工程和 Git `main` 已初始化；当前工具链为 Flutter 3.47.1 stable、Dart 3.13.1、Xcode 16.2，最低 iOS 部署版本 17.0。Riverpod/Drift 依赖已解析并记录在 `pubspec.lock`。iOS Simulator 与 iPhoneOS 架构不签名构建均通过；用户已确认 Bundle ID `com.lovmus.etyra`。测试设备为 iPhone 12 Pro（iOS 17.6.1，已验证签名安装/启动），主力实际使用设备为 **iPhone 17**（详见 ADR-010）。

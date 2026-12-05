# 开发规则

## 代码与目录

- 采用 feature-first：功能优先，其次按 `presentation / application / domain / data` 分层。
- 页面不直接依赖数据库表；页面依赖 Riverpod provider、用例和只读视图模型。
- 领域层不依赖 Flutter、Drift 生成类或具体存储实现。
- 数据层负责 DTO、Drift 表、映射、迁移和 Repository 实现。
- 共享接口先定契约再实现；避免为了方便把数据库实体暴露给 UI。

## 数据与内容

- 词根、词缀、单词、例句和关联关系都必须可追溯到来源。
- 词源是历史语言学事实，不得根据词形相似臆造；不确定时使用 `unverified`，不展示为确定结论。
- 内容导入必须幂等、可审计、可重复执行，并拒绝破坏性覆盖。
- 用户学习状态与内容数据分离，便于词库升级不重置学习进度。

## 依赖与版本

- 当前 Flutter 工程已建立；依赖选择和解析记录在 `docs/IMPLEMENTATION_PLAN.md` 与 `pubspec.lock`。
- 当前候选：`flutter_riverpod`、`drift`、`drift_flutter`、`drift_dev`、`build_runner`，最终组合以工程实际依赖解析为准。
- 不默认加入 `sqlite3_flutter_libs`、`path_provider`、Freezed/JSON 生成工具或 Riverpod generator；先确认具体需求及 Drift 当前官方方案。
- FSRS 库只在 v0.2 选定有版本、许可证、测试和文档依据的实现；不以“最新”为理由盲目升级。
- `pubspec.yaml` 记录受控版本约束；应用工程提交 `pubspec.lock`；升级一次一个主题并记录原因。

## Git、worktree 与所有权（Antigravity 三对话协作，ADR-028）

### 1. 分支与 worktree 隔离
- **当前集成分支基线**：`feat/app-composition` 为当前唯一集成基线（`main` 落后于当前进度，待对话 01 验收后择机合入）。新建开发分支须从最新 `feat/app-composition` 切出，不得从旧 `main` 切出。
- **命名规范**：`feat/frontend-<topic>`（对话 02）、`feat/backend-<topic>`（对话 03）、`docs/<topic>` / `chore/<topic>` / `feat/app-<topic>`（对话 01）。
- **独立 worktree**：
  - 对话 01 在主工作树 `/Users/lovmus/Developer/Etyra`（`feat/app-composition`）维护文档、契约与集成。
  - 对话 02 须使用独立 worktree（统一放于隐藏目录 `/Users/lovmus/Developer/.etyra-worktrees/fe-<topic>`）与独立分支开发，不得在主工作树直接编辑。
  - 对话 03 须使用独立 worktree（统一放于隐藏目录 `/Users/lovmus/Developer/.etyra-worktrees/be-<topic>`）与独立分支开发，不得在主工作树直接编辑。
  - **清理与禁止事项**：不得让两个对话共享同一未提交工作区；禁止覆盖未跟踪目录 `outputs/` 或重置本地学习数据；经对话 01 合并验收并确认 `ahead=0, dirty=0` 后，由对话 01 清理对应的临时 worktree，避免 `/Users/lovmus/Developer/` 堆积文件夹。
- **远端与钩子**：默认远端为 `origin`（`https://github.com/AloofLW/Etyra.git`）；本机启用了 `.githooks/post-commit` 自动推送普通分支提交（worktree 共用本机 `core.hooksPath`）。提交后须检查推送状态；推送失败需补推；detached HEAD 不自动推送。新克隆仓库需按本机路径重新配置 `.githooks`。

### 2. 文件所有权矩阵
| 目录 / 文件范围 | 唯一所有者 | 跨对话协作规则 |
|---|---|---|
| `AGENTS.md`、`docs/` | 对话 01（项目管理） | 02/03 在交付说明中提出变更建议，由 01 统一更新 |
| `lib/main.dart`、`lib/app/**`（含 `etyra_app.dart`、`etyra_theme.dart`、`composition/providers.dart`） | 对话 01（项目管理与集成） | 02/03 不直接修改；如需新增 provider、路由或主题调整，先向 01 提变更提案 |
| `pubspec.yaml`、`pubspec.lock`、`ios/`、`assets/` | 对话 01（项目管理与集成） | 依赖、Bundle/签名、图标与正式 seed 打包由 01 统一调度，避免锁文件冲突 |
| `frontend/`、`lib/features/*/presentation/`、`test/widget/` | 对话 02（前端） | 只消费 `domain`/`application` 契约与 `providers.dart`；不得引用 Drift 表或修改后端层 |
| `backend/`、`lib/features/*/domain/`、`application/`、`data/`、`lib/database/`、`test/unit/backend/` | 对话 03（后端） | 不依赖 Flutter UI；修改公共契约或新增/变更 `application` 用例前须先经 01 冻结 |
| `test/support/`、`tools/content/` | 按任务归属（01 协调） | 修改前须确认无并行写入冲突；词库审校脚本由 01 协调、03 配合映射验证 |

### 3. 任务派发、交接与验收方式（唯一入口 + 人工转发闭环）
- **唯一管理入口与转发流程**：
  1. 用户仅向 **对话 01** 提出需求；对话 01 先检查当前代码、分支/worktree 与交接状态，判断任务归属和依赖。
  2. 由于 Antigravity 当前不支持由对话 01 直接向既有顶层对话自动发消息，对话 01 分别为有任务的对话（02 前端 / 03 后端）生成**可直接复制转发的完整任务消息**；无任务的一方不必生成。
  3. 每段转发消息必须写清：**目标、独立 worktree 与分支、允许/禁止修改范围、依赖条件、验收标准、交付时需汇报的内容**。
  4. 用户将 02/03 的实际结果转回（或通知已完成）后，由对话 01 复核代码、测试与契约影响，协调集成、更新任务状态并向用户汇报。
  5. **未收到其他对话的实际交付结果并核验前，严禁将对应任务标记为已完成。**
- **交接清单（每次交付必填）**：
  1. 分支名、worktree 路径、基线 commit 与改动文件列表；
  2. **本轮实测结果**（具体命令与退出结果，例如 `flutter analyze --no-pub`、`flutter test --no-pub <path>`），**不得将历史测试结果当作本轮结果**；
  3. 契约/文档变更影响（若涉及共享接口、provider 装配或视觉基线，需单列提请 01 审定）；
  4. 未决问题、风险与建议下一步。
- **分级验收口径**（须明确区分，不得混用）：
  - **已实现**：代码已落地并通过静态检查；
  - **已测试**：本轮已执行对应单元测试/Widget 测试并全部通过，且无未解释的新增警告；
  - **待真机验收**：涉及页面交互、深浅色、动态字体、VoiceOver、Xcode 签名安装或真机持久化闭环的内容，须经 iPhone 12 Pro（iOS 17.6.1）人工验证后方可标为真机验收通过。
- **合并前门禁（由对话 01 执行）**：格式与静态分析（`flutter analyze --no-pub`）、全量或受影响范围测试（`flutter test --no-pub`）、跨层依赖与所有权检查、迁移/幂等影响检查、文档与契约同步。

# 决策记录

## ADR-001：离线优先

状态：接受。v0.x 以本地 SQLite 为唯一事实来源，不把网络可用性作为核心学习流程前提；未来同步必须通过独立同步层加入。

## ADR-002：feature-first + 分层

状态：接受。按功能组织代码，再在功能内分 presentation/domain/data，减少跨功能耦合并明确三个 Codex 对话的所有权。

## ADR-003：Drift/SQLite

状态：接受。Drift 提供类型安全、迁移和测试支持；数据库实体不直接暴露给 UI。

## ADR-004：FSRS 不自创公式

状态：接受。v0.1 只预留可迁移字段和接口；v0.2 选择经过文档/测试验证的实现，并记录版本、参数、时区和复现结果。不得凭记忆重写公式。

## ADR-005：内容可信度优先

状态：接受。词源和构词关系必须有来源与校验状态；相似拼写不等于词源关系，无法确认时不作断言。

## ADR-006：当前工具链基线

状态：记录。已确认 Flutter 3.47.1 stable、Dart 3.13.1、Xcode 16.2；可用 iOS 模拟器为 iOS 17.5 和 18.3。最低部署版本由 ADR-010 定为 iOS 17.0；实际依赖版本和真机设备范围在工程初始化时复核并记录。

## ADR-007：共享契约冻结顺序

状态：进行中。前端与后端先冻结 v0.1 的领域模型、分页、错误和学习会话命令，再分别实现 presentation 与 data/database。路由注册、全局 provider 汇总和共享模型索引由一次只分配给一个对话的共享文件所有者维护。

## ADR-008：先确认产品目标，再进行工程规划

状态：接受。产品目标、核心用户、v0.1 学习闭环、非目标和成功标准必须先于工程初始化、功能拆分和依赖冻结。目标变化时，先更新 `docs/PRODUCT_GOAL.md`，再评估架构、数据模型和任务影响。

## ADR-009：v0.1 以学习闭环为功能边界

状态：接受。v0.1 优先完成“词根理解 → 关联单词 → 主动回忆 → 保存结果”的离线闭环；FSRS、通知、备份、完整发音和复杂统计延后到 v0.2 或 v1.0。页面和设计不得承诺尚未实现的能力。

## ADR-010：最低平台与系统外观

状态：接受（2026-12-05 更新真机设备基线）。最低 iOS 部署版本为 iOS 17.0；测试设备保留 iPhone 12 Pro（iOS 17.6.1），**主力实际使用与验收设备更新为 iPhone 17**（含灵动岛/安全区、新 iOS 系统适配，并覆盖 iOS 17.5/18.3 模拟器；首次真机部署至 iPhone 17 前须核查本机 Xcode 与其 iOS SDK 支持情况）。首版支持并验收浅色与深色系统外观，采用语义化颜色并跟随系统设置。动态字体和 VoiceOver 纳入 v0.1 基础验收；v1.0 再做完整可访问性审计。

## ADR-011：依赖候选版本与 SQLite 原生支持

状态：接受并已锁定。2026-11-01 在 Flutter 3.47.1 / Dart 3.13.1 下解析 `flutter_riverpod 3.4.3`、`drift 2.35.3`、`drift_flutter 0.3.1`、`drift_dev 2.35.2`、`build_runner 2.17.1`，完整依赖树见 `pubspec.lock`。不直接添加 `sqlite3_flutter_libs`、`sqlcipher_flutter_libs` 或 `path_provider`。`drift_flutter` 会间接引入两个 EOL no-op 包以阻止旧构建脚本；按上游设计保留传递依赖即可。Drift 2.32.0 起原生 SQLite 由 sqlite3 3.x build hooks 提供。

## ADR-012：v0.1 内容来源记录

状态：接受。内容来源记录至少包含标题、发布者、版本/版次、URL/定位信息、许可名称/链接、署名文本和访问日期。每条词源、释义、例句和构词关系都须能追溯到来源；没有可用许可依据的内容不得直接复制或打包分发。

## ADR-013：Flutter 工程骨架初始化

状态：完成。2026-11-01 使用 Flutter 3.47.1 stable 初始化 iOS-only 空应用；创建阶段使用 `--no-pub`，随后按 ADR-011 解析依赖。Xcode 的 iOS Deployment Target 设置为 17.0。后续完成 Drift 代码生成、分析与测试；iOS Simulator 和 iPhoneOS 架构不签名构建通过。Bundle ID 由 ADR-019 更新为 `com.lovmus.etyra`，并在已配对的 iPhone 12 Pro 上完成签名安装和启动。

## ADR-014：v0.1 首轮学习完成条件

状态：接受。对单个内容条目，首次提交 `recalled` 后其学习阶段变为 `learned`；`needsPractice` 只将 `new` 转为 `learning`，不会把 `learned` 降级；跳过不更改学习状态。Session 是否完成不影响条目阶段。`learned` 仅表示完成一次主动回忆，不表示长期掌握，也不产生到期时间或 FSRS 状态。

## ADR-015：学习会话关闭语义

状态：接受。处理最后一张卡片（答题或跳过）时自动将 Session 置为 `completed`；`finishSession` 仅重复读取已完成总结，对尚有卡片或已放弃 Session 返回 `Conflict`。`abandonSession` 对 active Session 记录放弃时刻且保留既有事件；重复放弃返回原总结并保留首次结束时间；已完成 Session 不可放弃。

## ADR-016：持久化未知枚举值

状态：接受。已知但可安全替代的值按共享契约降级：校验状态为 `unverified`，affix kind/component role 为 `unknown`。未知多态构词类型不映射成 root/affix，忽略该关系；未知学习阶段不覆盖原始数据库值并返回 `Unsupported`。未知命令/内容类型返回 `Unsupported`。不得为了兼容而猜测语义。

## ADR-017：首版内容包更新策略

状态：接受。v0.1 导入仅允许新增内容或复用完全相同内容；稳定 ID 已存在但内容有差异时返回 `Conflict`，不覆盖、删除词条或改变用户学习状态。待定义并验证显式内容修订策略后再开放更新。

## ADR-018：共享 App 入口与依赖装配所有权

状态：接受。项目管理对话（对话 01）是 `lib/main.dart`、`lib/app/**`、根 `ProviderScope`、全局路由注册和 application provider 装配的唯一 owner；后端对话提供可注入接口/实现，不修改共享 app 入口；前端对话只实现 presentation 并提交消费契约。首个入口仅挂载明确标注的本地 fixture 预览，使用系统外观的 Cupertino app；不把未持久化的学习 fake 作为正式保存能力。接入持久化前需完成 Drift 学习写入事务及测试。

## ADR-019：iOS Bundle ID

状态：接受并已验证。用户确认首版应用使用 `com.lovmus.etyra`；RunnerTests 使用 `com.lovmus.etyra.RunnerTests`。Xcode 自动签名成功，应用已安装并启动于已配对的 iPhone 12 Pro（iOS 17.6.1）。

## ADR-020：Etyra 应用图标

状态：接受并已真机验证。图标以“词根分支/构词网络 + 翻开的书页”组成单一符号，使用暖象牙底色、藏蓝主图和一枚灰绿色节点；不放文字，按 iOS 自动圆角裁切设计。1024px 母图保存在 `assets/branding/etyra-app-icon-1024.png`，iOS AppIcon asset catalog 包含全部声明尺寸。新图标已签名重装到 iPhone 12 Pro，并从设备读取确认不是 placeholder。

## ADR-021：应用首屏与开发预览分离

状态：接受。应用首次打开应呈现面向学习者的 Etyra 首页/学习入口；加载/空/错误状态调试控件和故障注入开关不得占据产品首屏，保留为测试专用入口。首页不伪造学习统计、词库规模或已保存进度；所有 fixture 内容须清楚标记为演示内容。验收以 iPhone 12 Pro 默认文字大小下首屏层级清晰、主要学习动作突出、无 DEBUG 角标为准，并覆盖动态字体后的可滚动性。

## ADR-022：离线学习备份与词库包分离

状态：接受（计划基线）。学习进度导出/合并恢复排入 v0.2；手动词库包导入/更新排入 v1.0。两类文件采用独立格式、预检和写入边界：学习备份包含用户数据而不包含词库正文；词库包包含可追溯内容而不包含用户数据。所有操作由用户通过本地文件显式触发，无账号、云同步或在线更新依赖。

学习备份首版只提供幂等合并，不提供清空后全量替换；词库导入需先校验并预览，再在事务中原子应用。词库修订不得重置 LearningState、学习历史或 FSRS 状态；已有用户数据引用的词条不得物理删除。重复 package/version/相同摘要为幂等，同版本不同摘要拒绝。校验摘要只保证文件完整性，不代表发布者身份认证。

具体备份容器/加密、冲突记录识别、未知 FSRS 版本处理、词库包签名/发布者认证、增量/完整包语义仍待对应里程碑冻结；未经确认不得宣称备份加密、来源已认证或实现了同步。

## ADR-023：v0.1 首屏与底部导航视觉基线确认

状态：接受并由用户真机确认（2026-11-01）。以用户确认的 iPhone 12 Pro 截图为视觉基线：暖纸白底色、深色粗字、赤陶色主要强调；底部四 Tab 使用当前语义图标，图标绘制尺寸约 26 logical px、标签 13 logical px、半粗体，底栏高度 58 logical px。底栏不绘制顶部分割线或阴影，使用同色背景与留白自然衔接。

之后的页面实现遵循 `frontend/DESIGN_SPEC.md` 与 `frontend/UI_GUIDELINES.md`；不得未经项目管理对话确认而改变全局字体比例、配色、导航图标比例或底栏分隔方式。功能页面可增加必要布局，但不能偏离已确认的视觉系统。

## ADR-024：v0.1 单词详情消费聚合

状态：接受。单词详情读取采用只读 `WordDetail(word, roots, affixes, components, examples)` 聚合，避免前端为呈现一个详情页分别协调多个存储查询。单词存在但无构词关系/例句时返回空集合；ID 不存在时返回 `NotFound`。关联实体只由已存储的 `WordComponent` 明确关系解析；不得根据拼写相似性臆造词源。发音仍为未接入能力，详情页不得提供假播放交互。对应契约见 `docs/CONTRACTS_V0_1.md`。

## ADR-025：离线词库来源许可与高中选材基线

状态：接受（计划基线，2026-11-01）。用户确认允许使用符合条件的 CC BY-SA 兼容内容，并接受逐条署名、修改标记及适用的分享相同义务。词库内容与应用代码分开说明许可；公开或商业分发前需按实际纳入内容复核许可组合和发布声明。

来源职责：English Wiktionary 可作为词源/构词关系逐条审核候选，OEWN 或符合其许可条件的 Princeton WordNet 可作词性/词义辅助；后两者不构成词源证据。Oxford Dictionaries API 未取得额外许可前不用于离线打包。此决策批准的是来源策略，不自动批准任何页面、数据集版本或具体词条；每项内容仍须记录 `SourceRef` 并通过许可、释义和构词证据核验。

首批约 50 个词根及 300–500 个关联词面向中国普通高中英语学习与常见高考需求，不绑定单一省份或教材。依高中核心覆盖度、词根构词生产力、关系证据强度、常用程度和学习价值排序；不为凑数纳入冷僻、争议或仅凭拼写推断的关系。词频/考试词表只用于候选排序，不作为词源证据。审核细则见 `docs/CONTENT_SOURCE_AUDIT.md`。

## ADR-026：高中词库 5000+ 与覆盖基准

状态：接受（用户目标，2026-11-01）。长期词库需覆盖中国高中阶段必学及常见词，并形成不少于 5000 个经过审核的正式词条；v0.1 的 300–500 个关联词仍是分阶段交付目标。以适用版本的官方高中课标附录逐项核查必学覆盖，通用频率清单用于补充常见词与排序。NGSL-GR 1.0 已作为 CC BY-SA 4.0 候选来源获取；其 5050 行不等同 5000 个已审核产品词条或完整课标覆盖。2025 版课标原文及权限仍待核实，2020 版仅供历史对照。记录及验收步骤见 `docs/reference/wordlists/README.md`。词源关系需单独证明，允许单词没有已验证的词根关联。

## ADR-027：Antigravity 统一接手

状态：已由 ADR-028 演进（原记录 2026-11-29）。用户先将项目从原 Codex 流程交接给 Antigravity 统一接手；分层边界、契约维护、已确认视觉基线、来源审核与数据保护原则继续有效。历史状态描述以当时验证为准，接手者须重新核查当前仓库。接手详情及优先事项见 `docs/ANTIGRAVITY_HANDOFF.md`。

## ADR-028：Antigravity 三对话协作与集成规则

状态：接受（用户决定，2026-11-29）。在 Antigravity 内采用三个独立对话并行推进：**01 项目管理与集成**、**02 前端**、**03 后端**。

- **共享文件所有权**：对话 01 独占维护 `AGENTS.md`、`docs/`、`lib/main.dart`、`lib/app/**`（含根 `ProviderScope`、全局主题/路由与 `lib/app/composition/providers.dart`）、`pubspec.yaml` / `pubspec.lock` 与 iOS 平台配置（延续 ADR-018 原则）。对话 02 负责 `frontend/`、`lib/features/*/presentation/` 与 `test/widget/`；对话 03 负责 `backend/`、`lib/features/*/domain/`、`application/`、`data/`、`lib/database/` 与 `test/unit/backend/`。
- **分支与 worktree 隔离**：在 `feat/app-composition` 合入 `main` 前，所有新任务以最新 `feat/app-composition` 为基线；02 与 03 各自在独立 worktree 与短期特性分支工作，严禁共享未提交工作区，严禁擅自清理历史 worktree、覆盖 `outputs/` 或重置本地学习数据。
- **唯一入口与人工转发调度**：对话 01 为用户唯一管理入口。因 Antigravity 当前不支持向既有顶层对话自动派发消息，用户向 01 提需求后，由 01 核查现状并为有任务的对话（02/03）生成可直接复制转发的完整任务消息（写清目标、允许修改范围、依赖、验收标准与交付汇报内容；无任务的一方不生成）；用户转回其他对话实际结果后，由 01 审核集成、更新状态并向用户汇报。**未收到其他对话实际结果前，不得将任务标记为已完成。**
- **任务交接与分级验收**：每次交付须提供改动文件、**本轮实测命令与结果**、契约/集成影响和未决问题；进度报告严格区分“已实现 / 已测试 / 待真机验收”，不将历史测试结果当作本轮结论。所有跨对话合入由对话 01 复核并执行门禁检查。详细规范见 `docs/DEVELOPMENT_RULES.md`。

## ADR-029：v0.1 词库总览、会话跨重启恢复与词库门禁决策

状态：接受（用户确认，2026-11-29）。针对 FE-02、BE-01、BE-02 提案作出以下裁定：

- **词库总览契约（FE-02）**：在 `docs/CONTRACTS_V0_1.md` 新增只读 `CatalogOverview(rootCount, wordCount)` 与 `getCatalogOverview()`，由后端以聚合计数实现、对话 01 在 `lib/app/composition/providers.dart` 装配 `getCatalogOverviewProvider`，供首屏双态切换消费。
- **会话跨重启恢复（BE-02 P1 + P2）**：在 `docs/CONTRACTS_V0_1.md` 新增只读 `findResumableSession() -> Result<ResumableSession?>` 与单事务幂等清理 `abandonStaleSessions({Duration olderThan = const Duration(hours: 24)}) -> Result<int>`；会话结束/放弃写入 `finished_at` 时取 `max(now, started_at)` 以防止设备时钟回拨锁死会话。**暂不采纳 P3**（避免在 v0.1 引入 schema v2 迁移）。
- **词库门禁与首批审校策略（BE-01）**：
  - `approved` 仅限人工审校并记录审核人，`decided_by_agent` 永不自动映射为 `approved`。
  - `SeedPackageLoader` 对 CC BY / CC BY-SA 许可来源强制要求非空 `attributionText`（CC0 / Public Domain 除外）。
  - 优先收敛 v0.1 首批开放许可子集（约 50 词根 + 300–500 关联词，彻底剥离 Cambridge 等受限版权来源），由对话 01 统筹“审校 → `etyra-seed-package` v1 JSON 导出”流程。
  - `seed_imports.payload_json` 改存 SHA-256 与内容勘误/退役策略延后至 v0.2/v1.0，不阻塞 v0.1。

## ADR-030：Etyra 完整记忆模型蓝图与 v0.2 融合策略

状态：接受（用户确认，2026-12-04）。完整设计见 `docs/MEMORY_MODEL_SPEC.md`。

- **产品定位与交互**：面向长期稳步扩词；保持极简低干扰，统一采用“看词/词根 → 主动回忆 → 自评”交互（推荐 3 键 `忘了/模糊/记得` 映射 FSRS `Again/Hard/Good`，支持 2 键极简模式），不引入多题型干扰。
- **词根语义锚点联动**：词根作为语义锚点驱动已验证关联词成组解锁；单词触发难点词（Leech）阈值时自动联动召回关联词根（无已验证词根关系者不臆造词源，转而强化例句语境）。
- **调度与离线个性化**：严守 ADR-004，不自创 FSRS 公式或优化器；v0.2 选用经官方测试向量验证的开源 FSRS 实现（双阶段短期巩固 + 跨天 FSRS + 同族词错峰），并在本地积累足够有效复习日志后支持用户显式触发的**本地离线参数微调**（版本化存储、评估优于默认才建议启用、支持一键回退、不改写历史复习日志）。
- **落地节奏（方案 A）**：先完成当前 v0.1 闭环（`FE-04`、首批约 50 词根 + 300–500 关联词审校导入与 iPhone 12 Pro 真机验收），再于 v0.2（ET-09A–D）实施 schema v2 迁移与记忆模型整套融合；本决策不改动当前 v0.1 契约与数据库 schema。

## ADR-031：v0.1 四 Tab 单一职责信息架构与设置页实装

状态：接受（用户模拟器实测反馈并确认，2026-12-05）。在不改变 ADR-023 视觉基线与底部四 Tab 结构的前提下，厘清各功能区唯一职责、消除重复入口与调试噪音：

- **Tab 0（学习）**：唯一全局学习入口。仅承担「开始词根学习 / 开始单词学习」、未完成会话恢复提示（`ResumableSessionPrompt`）与诚实的本地词库规模摘要（`X 个词根 · Y 个单词`，消费 `getCatalogOverviewProvider`）；**移除右上角「预览工具」入口**（底层预览页仅保留给自动化测试调用，不暴露于正式界面），**移除「浏览词根 ›」「浏览单词 ›」重复跳转链接**（底栏已有对应 Tab）。
- **Tab 1（词根）**：专注词根图谱与构词理解。**移除词根列表页顶部的全局「开始词根学习」按钮**；保留搜索/浏览与词根详情中的精准定向学习入口（「开始学习此词根」「学习关联单词」）。
- **Tab 2（单词）**：专注离线词典查阅。**移除单词列表页顶部的全局「开始单词学习」按钮**；保留搜索/浏览、单词详情中英释义/构词拆解/反向跳词根、学习状态展示与精准「开始学习此单词」。
- **Tab 3（设置）**：移除“设置功能尚未接入”空壳占位，实装诚实的 v0.1 设置与信息页：展示本地已导入词库规模（消费 `getCatalogOverviewProvider`）、数据离线保存说明，以及开放许可与来源署名信息（English Wiktionary CC BY-SA 4.0、Open English WordNet CC BY 4.0，落实 ADR-025 署名义务），为 v0.2 记忆模型偏好、离线参数微调与进度备份预留清晰结构。

## ADR-032：v0.2 记忆模型 FSRS-6 引擎选型、依赖锁定与迁移裁定（ET-09A）

状态：接受（用户确认，2026-12-05）。依据 `backend/ET09A_FSRS_EVALUATION.md` 与 `docs/MEMORY_MODEL_SPEC.md` 作出以下裁定：

- **两阶段引擎路线**：
  - **ET-09B / ET-09C**：选用官方组织维护的纯 Dart 包 **`fsrs: ^2.0.1`**（已解析锁定为 `2.0.1`，MIT 许可，FSRS-6 21 权重，sha256 `b50dbee450a424dbac4fb0f49cae25ff2e4e6d01844caa1ec0c26de5baba8071`）实现 `FsrsEngineAdapter`，零原生构建门槛；`LocalFsrsOptimizerAdapter` 先注入诚实的 `UnavailableFsrsOptimizerAdapter`。
  - **ET-09D**：引入官方 Rust **`open-spaced-repetition/fsrs-rs`**（BSD-3-Clause）薄 C-FFI + 后台 Isolate 实现本地离线参数优化器（门槛 ≥ 400 条有效跨天复习，附跨引擎测试向量一致性校验）。
- **模型与数据策略**：v0.2 锁定 **FSRS-6（21 权重）**；保留 v1 `study_logs` 审计不变，v0.2 FSRS 复习统一写入只追加不可变 `review_logs`；本地优化生成更优参数后默认仅作用于后续新复习（不改写历史 `review_logs`，允许后续提供可选的只读重算未来 `due_at` 入口）。
- **契约与迁移授权**：冻结 `docs/CONTRACTS_V0_2.md`，正式授权对话 03 在 `ET-09B` 中执行 Drift schema `v1 → v2` 增量迁移与 `dart run build_runner build` 代码生成（须通过全量 v1→v2 迁移、回滚与 183+ 全仓回归测试）。

## ADR-033：v0.2 离线学习进度备份格式与只合并恢复规则（ET-09D-1）

状态：接受（2026-12-06）。依据 ADR-022 与 `backend/FSRS_SPEC.md` 冻结学习进度备份与恢复规则（详见 `docs/CONTRACTS_V0_2.md` 第 7 节）：

- **容器与校验**：采用独立版本化 JSON 格式 `etyra-study-backup`（`formatVersion: 1`，`schemaVersion: 2`），以已锁定的 Dart 官方包 `crypto: ^3.0.8`（原为传递依赖，现提升为直接依赖，BSD-3-Clause）计算规范载荷 SHA-256 校验值；仅作完整性校验，不宣称加密。
- **严格数据隔离**：仅导出 7 张用户学习/记忆/偏好表及词库包 `(packageId, version)` 轻量依赖元数据，严禁包含任何词库正文、缓存或日志；导入时即便本机缺少对应词条仍保留用户进度并诚实统计 `missingContentCount`。
- **只合并与 Fail-Closed**：先只读预检预览差异再单事务原子合并，重复导入 100% 幂等；同 ID 不同载荷的不可变记录或不可归并分叉返回 `Conflict` 整体拒绝；遇到未知 FSRS 引擎/版本/状态返回 `Unsupported` 不静默重算。
- **ET-09D-2（`fsrs-rs` 离线参数微调）前置说明**：经核查本机当前未安装 Rust 工具链（`rustc`/`cargo`），`ET-09D-1`（备份恢复）先行零阻塞落地，`ET-09D-2` 待用户确认是否在本机安装 Rust + iOS targets 后启动。

## ADR-034：ET-09D-2 原生 `fsrs-rs` 薄 C-FFI 基建、版本锁定与链接边界

状态：接受（用户授权安装 Rust 工具链并启动 ET-09D-2，2026-12-06）。

- **上游版本与许可锁定**：锁定官方 Rust crate **`fsrs = "=6.6.2"`**（`open-spaced-repetition/fsrs-rs`，**BSD-3-Clause** 许可）。该版本对应 **FSRS-6（21 权重）**，与 `dart-fsrs 2.0.1` 默认权重与算法模型完全对齐，且生产依赖已移除重型 `burn` 框架（纯解析梯度实现，无机器学习大框架包体负担）。许可署名将在 `FE-14` 同步补充至设置页开源许可区域。
- **薄 C-FFI 边界（零 `flutter_rust_bridge`）**：在 `native/etyra_fsrs_ffi/` 提供约 360 行纯 C-ABI 封装（`etyra_fsrs_version_json`、`etyra_fsrs_evaluate_json`、`etyra_fsrs_optimize_json`、`etyra_fsrs_next_states_json`、`etyra_fsrs_free_string`、`etyra_fsrs_keep_symbols`），统一采用 JSON 编解码与配对释放，避免复杂跨语言代码生成栈。
- **iOS 链接与体积实测**：通过 `tools/native/build_fsrs_ffi.sh` 产出多架构 `ios/Frameworks/EtyraFsrsFfi.xcframework`（`aarch64-apple-ios` 真机 + `x86_64-apple-ios` / `aarch64-apple-ios-sim` 模拟器通用静态库）及 macOS 宿主测试动态库（`553 KB`）。`ios/Runner/AppDelegate.swift` 调用 `etyra_fsrs_keep_symbols()` 保证链接器在 Release 死代码裁剪下仍完整导出 6 个 C-FFI 符号；实测 Release 真机 `Runner` 可执行文件总计 `752 KB`（整包 `Runner.app` 仅 `21.3 MB`）。编译产物列入 `.gitignore`，由已提交的 `Cargo.toml` + `Cargo.lock` + `tools/native/build_fsrs_ffi.sh` 可复现构建。
- **业务与线程约束**：Dart 侧须通过 `dart:ffi` + `Isolate.run` 在后台 Isolate 执行优化与评估，严禁阻塞 UI 线程；执行优化先只读预览评估指标（`logLoss`、`rmseBins`、`improvedOverBaseline`），经用户显式确认后再单事务激活新参数档，保留一键回退官方默认权重能力，绝不改写历史 `review_logs`。

## ADR-035：v0.4 手动词库包管理与离线增量导入契约（ET-10C）

状态：接受（用户确认 v0.4 优先推进 ET-10C，2026-12-12）。依据 `docs/ROADMAP.md`、`docs/FEATURE_PLAN.md` 与 `docs/CONTRACTS_V0_4.md` 冻结以下边界：

- **统一合规格式与门禁零降级**：手动导入复用经生产验证的 `etyra-seed-package` v1 UTF-8 JSON 格式（兼容 `.json` 与 `.etyra` 扩展名），强制通过 `SeedPackageLoader` 与 `SeedImporter` 的全部审核、验证、再分发许可、CC BY/BY-SA 署名、非空释义与引用完整性检查；拒绝 `.xlsx`、二进制文件与任何可执行代码。
- **零 Schema 变动与用户进度绝对隔离**：继续保持 `AppDatabase.schemaVersion == 2`，复用现有 `seed_imports` 与 5 张内容表；任何预检或导入操作均不得写入或修改任何用户表（`learning_states`、`study_sessions`、`study_session_items`、`study_logs`、`review_logs`、`fsrs_parameter_profiles`、`study_preferences`）。
- **两步式只读预检 + 单事务原子增量导入**：先只读解析、计算规范载荷 SHA-256 摘要、逐表比对新增/跳过/冲突数并汇总来源与开放许可，经用户确认后于单 SQLite 事务内原子写入；同版本重复导入 100% 幂等，同版本篡改、版本降级或同稳定 ID 字段变更均 fail-closed 整体拒绝并保持原库不变；SHA-256 诚实提示仅用于完整性校验而非发布者身份认证。
- **原生 iOS 文件选择零第三方依赖**：在 `ios/Runner/AppDelegate.swift` 扩展 `pickContentPackageFile`（支持 `.json`/`.etyra`/纯文本，25 MB 上限与 UTF-8 校验），由 `lib/app/composition/content_package_file_gateway.dart` 封装 `ContentPackageFileGateway` 供设置页「词库包管理」消费。

## ADR-036：v0.4 复习统计与难点词回顾只读聚合契约（ET-11）

状态：接受（用户确认 v0.4 下一优先级为复习统计与难点词回顾，2026-12-12）。依据 `docs/ROADMAP.md`、`docs/MEMORY_MODEL_SPEC.md`、ADR-023、ADR-031 与 `docs/CONTRACTS_V0_4.md` §5 冻结以下边界：

- **保持四 Tab 单一职责，零新增底栏**：在 Tab 0（学习首页）提供温和紧凑的「学习统计与难点词回顾」入口，推入独立页面 `ReviewStatsPage`，不增加第 5 个 Tab，不影响既有 Tab 0 极简主入口层次。
- **零 Schema 变动，100% 诚实只读聚合**：直接复用既有 v2 表（`roots`、`words`、`word_components`、`learning_states`、`review_logs`、`study_preferences`）单快照只读聚合掌握分布（以 FSRS 稳定性 `stability >= 21.0` 区分长期稳定与巩固复习）、近 30 天遵循 `dayBoundaryHour` 切日的学习日历、仅统计跨天复习（`elapsed_days > 0`）的真实观察保留率（无样本返回 `null`，绝不虚构）与难点词（`is_leech == true`）列表。
- **温和反焦虑与词根锚点联动**：统计页仅展示近 30 天活跃天数，不展示惩罚性断签红字；难点词若存在已验证的 `word_components(root)` 则提供一键跳转词根详情回看构词逻辑，无已验证词根时不臆造词源（ADR-005）。

## ADR-037：v0.4 本地每日温和复习提醒契约与原生通知网关（ET-13）

状态：接受（用户确认 v0.4 下一步优先推进 ET-13 本地每日温和复习提醒，2026-12-13）。依据 `docs/ROADMAP.md`、`docs/MEMORY_MODEL_SPEC.md`、ADR-023 与 `docs/CONTRACTS_V0_4.md` §6 冻结以下边界：

- **纯本地离线、反焦虑、零第三方插件**：采用 iOS 原生 `UserNotifications`（`UNUserNotificationCenter` + `UNCalendarNotificationTrigger`）经 `MethodChannel('com.lovmus.etyra/daily_reminder')` 调度每日温和本地提醒，仅申请 `.alert` 与 `.sound`（不申请焦虑小红点 `.badge`）；默认关闭，仅在用户主动开启时请求系统授权，使用唯一固定标识 `com.lovmus.etyra.daily_review_reminder` 覆盖式调度与取消。
- **零 Schema 变动与备份双向兼容**：在既有 `StudyPreferences`、`DriftStudyPreferencesRepository` 与 `DriftStudyBackupRepository` 白名单中向后兼容扩展 `daily_reminder_enabled`（默认 `false`）、`daily_reminder_hour`（`0..23`，默认 `20`）与 `daily_reminder_minute`（`0..59`，默认 `0`），保持 `schemaVersion == 2` 不变。
- **诚实降级**：系统权限被拒绝时明确提示并提供跳转系统通知设置入口；非 iOS 或通道缺失环境返回 `unavailable`，绝不伪造开启状态。

## ADR-038：v0.4 原生离线英语发音契约与 `AVSpeechSynthesizer` 网关（ET-12）

状态：接受（用户确认补齐 v0.4 原生离线发音后再装机，2026-12-13）。依据 `docs/ROADMAP.md`、`docs/FEATURE_PLAN.md`（F-04）与 `docs/CONTRACTS_V0_4.md` §7 冻结以下边界：

- **纯原生离线合成、零第三方插件**：采用 iOS 原生 `AVFoundation`（`AVSpeechSynthesizer` + `AVSpeechUtterance`）经 `MethodChannel('com.lovmus.etyra/pronunciation')` 提供英文单词离线点读（支持美音 `en-US` 与英音 `en-GB`），无需网络或大体积音频资源。
- **诚实发音范围与低干扰音频行为**：仅对英文单词提供点读与可选「显示答案时自动朗读」，不对词根/词缀片断强行套用现代英语 TTS；采用 `.playback` + `.spokenAudio` + `[.duckOthers]` 配置并在播报完成或退出页面时及时停止释放音频焦点；非 iOS 或缺少通道时诚实返回 `unavailable`。
- **零 Schema 变动与备份双向兼容**：在 `StudyPreferences`、`DriftStudyPreferencesRepository` 与 `DriftStudyBackupRepository` 白名单中向后兼容扩展 `pronunciation_accent`（默认 `'en-US'`）与 `auto_play_pronunciation`（默认 `false`），保持 `schemaVersion == 2` 不变。

## ADR-039：v0.5 词缀体系与构词探索契约（ET-14）

状态：接受（用户确认 v0.5 优先推进 ET-14 词缀体系与构词探索，2026-12-19）。依据 `docs/CONTRACTS_V0_5.md`、ADR-023、ADR-025 与 ADR-031 冻结以下边界：

- **零 Schema 变动，复用既有 v2 表结构**：保持 `AppDatabase.schemaVersion == 2`，直接复用 `affixes` 与 `word_components(component_type = 'affix')` 表；独立新增 `AffixRepository`、`AffixDetail`、`ListAffixes`、`GetAffixDetail` 并向后兼容扩展 `CatalogOverview.affixCount = 0`。
- **保持四 Tab 单一职责**：不增加第 5 个底栏 Tab；在 Tab 1（「词根」）内增加「词根 / 词缀」分段切换（默认「词根」），提供按前缀/后缀筛选、词缀详情、关联单词双向跳转（单词详情构词拆解中的词缀亦可点击跳转至词缀详情）以及「学习关联单词」定向自由练习入口。
- **开放许可与人工签核门禁不变**：首批词缀与词缀-单词构词关系从带固定修订 `oldid` 的 English Wiktionary（CC BY-SA 4.0）形态线索中筛选审校，排除同形跨义警示词，经 `LovMus` 签核后以标准 `etyra-seed-package` v1 增量包形式合入，不触碰任何用户进度表。

## ADR-040：ET-17 v1.0.0 发布前全面质量、可访问性与版本单一来源基线

状态：接受（用户确认推进 ET-17 v1.0 发布前全面质量与体验审计，2026-12-19）。为确保 v1.0.0 封版具备可验证的工程与产品可信度，冻结以下收口基线：

- **版本号单一来源**：新增 `lib/app/composition/app_metadata.dart` 与 `appVersionProvider`（由对话 01 与 `pubspec.yaml` 同步维护），统一供给设置页版本展示与 `DriftStudyBackupRepository` 导出清单的 `appVersion` 字段，彻底消除各处硬编码旧版本号或过期「后续版本接入」占位文案。
- **许可与隐私透明**：设置页「开放许可与来源署名」须完整覆盖全部内置内容与核心依赖署名（English Wiktionary CC BY-SA 4.0、Open English WordNet CC BY 4.0、Kaikki.org / Wiktextract、fsrs-rs BSD-3-Clause、dart-fsrs MIT、cupertino_icons MIT）；`ios/Runner/Info.plist` 显式声明 `ITSAppUsesNonExemptEncryption = false`，零非必要系统权限申请。
- **v1.0.0 封版门禁**：须同时通过对话 03 实测 6 包全量真库完整性与性能体检（`BE-16`）、对话 02 全页面深浅色 + 2x 动态字体 + VoiceOver 可访问性审计与测试（`FE-27`），以及全仓 `flutter analyze --no-pub` 0 issues、全量 `flutter test --no-pub` 100% 通过且 `DRIFT_WARNING_COUNT=0`。

## 待决问题

- 初始词库具体采用的数据集/页面版本、逐条审核清单及词源复核人。
- 发音资源的来源、许可、离线体积和缓存策略。
- 学习备份容器/序列化格式、是否提供密码加密；用户进度冲突的记录级识别与未知 FSRS 版本兼容行为。
- 词库包是否需要签名/发布者认证、完整包与增量包语义、内容修订审批流程。
- FSRS 具体实现包/版本、参数默认值和复习时区策略。
- v0.1 SourceRef 使用完整来源字段；Dart 类型与错误类别已在共享契约冻结。
- 词库关系/例句逐条可信度字段及后续显式内容修订策略扩展条件。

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

状态：接受。最低 iOS 部署版本为 iOS 17.0；指定 iPhone 12 Pro（用户目标 iOS 17.6，2026-11-01 实际已配对设备为 17.6.1）作为 Xcode 真机验收设备，并覆盖 iOS 17.5/18.3 模拟器。首版支持并验收浅色与深色系统外观，采用语义化颜色并跟随系统设置。动态字体和 VoiceOver 纳入 v0.1 基础验收；v1.0 再做完整可访问性审计。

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

## 待决问题

- 初始词库具体采用的数据集/页面版本、逐条审核清单及词源复核人。
- 发音资源的来源、许可、离线体积和缓存策略。
- 学习备份容器/序列化格式、是否提供密码加密；用户进度冲突的记录级识别与未知 FSRS 版本兼容行为。
- 词库包是否需要签名/发布者认证、完整包与增量包语义、内容修订审批流程。
- FSRS 具体实现包/版本、参数默认值和复习时区策略。
- v0.1 SourceRef 使用完整来源字段；Dart 类型与错误类别已在共享契约冻结。
- 词库关系/例句逐条可信度字段及后续显式内容修订策略扩展条件。

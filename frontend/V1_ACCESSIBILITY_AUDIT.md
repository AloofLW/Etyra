# Etyra v1.0 前端可访问性与发布信息审计报告（FE-27 / ET-17）

- 审计分支：`feat/frontend-et17-v1-a11y-audit`
- 审计基线：`feat/app-composition` @ `50d0843049f85b5eb42a361e60d69c5ce7df809e`
- 视口与字号：`390 × 844`（逻辑像素）、`TextScaler.linear(2.0)`（2x 动态字体）、浅色 & 深色双外观。

## 1. 审计覆盖页面清单

| 分组 | 页面 / 组件 | 浅/深色 + 2x 溢出 | 触控热区 (`>= 44pt`) | 语义 / 诚实文案 |
| --- | --- | --- | --- | --- |
| Tab 0 | `CatalogHomePage` / `LearnerHomeView` | 通过 | 通过（「开始今日学习」`>= 44pt`） | 诚实词库规模与今日计划摘要 |
| 统计 | `ReviewStatsPage` | 通过 | 通过 | 分段进度、30 天日历汇总语义、跨天保留率不虚构 |
| Tab 1 | `RootCatalogPage`（词根 & 词缀分段）、`AffixCatalogDetailPage` | 通过 | 通过 | 词缀无朗读按钮，来源许可署名完整 |
| Tab 2 | `WordCatalogPage`（含右侧 A–Z 索引条）、`WordCatalogDetailPage` | 通过 | 通过 | 词头离线点读与构词双向跳转入口清晰 |
| 学习 | `DailyReviewPage`（正/背面/3 键自评）、`StudySessionPage` | 通过 | 通过 | 进度与评分语义完整，2x 下可滚动至评分按钮 |
| Tab 3 | `SettingsPage`、`ContentPackageManagementPage` | 通过 | 通过 | 版本动态绑定 `appVersionProvider`，署名补齐 `cupertino_icons` |

## 2. 本轮发现并修复的问题

1. **过期版本文案与待接入提示（`lib/features/settings/presentation/settings_page.dart`）**
   - 发现「版本与后续计划」仍写有 `当前版本：v0.2 记忆模型版（FSRS-6）` 与 `本地进度备份与离线参数微调引擎将在后续版本接入...`。
   - 修复为「关于与版本」，动态消费 `ref.watch(appVersionProvider)` 展示 `当前版本：v$appVersion`，并更新为诚实完整的 v1.0 功能说明。
2. **缺失图标依赖署名（`lib/features/settings/presentation/settings_page.dart`）**
   - 在「开放许可与来源署名」中补齐 `cupertino_icons`（`Flutter / MIT，用于原生 iOS 风格图标字形`）。
3. **跨页面残留占位文案核查**
   - 全量扫描 `lib/features/*/presentation/`，确认正式产品路径中无「发音占位」等过期占位文本（其余 `占位` 仅存在于空库演示页 `root_learning_pages.dart` 与 `fixture_study_page.dart`）。

## 3. 配色 WCAG AA 对比度核验

在浅色与深色双外观下通过自动化断言验证以下核心组合对比度均 `>= 4.5:1`：
- `FixtureTokens.secondary` vs `FixtureTokens.background`
- `FixtureTokens.secondary` vs `FixtureTokens.surface`
- `FixtureTokens.accent` (`warmLink`) vs `FixtureTokens.background`
- `FixtureTokens.accent` (`warmLink`) vs `FixtureTokens.surface`
- `CupertinoColors.white` vs `FixtureTokens.warmAction`

## 4. 自动化验证

- 新增回归测试：`test/widget/v1_accessibility_audit_test.dart`
- 同步更新：`test/widget/settings_page_test.dart`
- 结果：见本轮交付汇报中的 `flutter analyze --no-pub` 与 `flutter test --no-pub test/widget/` 输出（`DRIFT_WARNING_COUNT=0`）。

## 5. 待真机人工复核项（VoiceOver）

1. 在 iPhone 真机开启 VoiceOver，逐一滑动确认底部四 Tab、Tab 1「词根 / 词缀」分段切换、Tab 2 右侧 A–Z 索引条的可读性与焦点顺序。
2. 确认 `DailyReviewPage` 与 `WordCatalogDetailPage` 中离线发音朗读（`AVSpeechSynthesizer`）与 VoiceOver 播报不会互相覆盖打断。
3. 确认 iOS「设置 → 显示与亮度 → 文字大小」调至最大无障碍字号时，真实机型安全区（刘海/灵动岛与底部 Home Indicator）无遮挡。

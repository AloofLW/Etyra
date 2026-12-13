import 'package:etyra/features/review/presentation/review_stats_views.dart';
import 'package:etyra/features/roots/presentation/widgets/fixture_widgets.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapScaffold(Widget child) => CupertinoApp(
  home: FixtureScaffold(title: '学习统计', children: [child]),
);

List<DailyStudyActivityView> _build30Days({
  Set<int> activeOffsets = const {},
  int todayCount = 0,
}) {
  final start = DateTime.utc(2026, 11, 13);
  return [
    for (var i = 0; i < 30; i++)
      DailyStudyActivityView(
        learningDay:
            '${start.add(Duration(days: i)).year}-${start.add(Duration(days: i)).month.toString().padLeft(2, '0')}-${start.add(Duration(days: i)).day.toString().padLeft(2, '0')}',
        reviewCount: i == 29
            ? todayCount
            : (activeOffsets.contains(i) ? (i % 3 == 0 ? 18 : 7) : 0),
        recalledCount: i == 29
            ? todayCount
            : (activeOffsets.contains(i) ? 6 : 0),
        againCount: 0,
      ),
  ];
}

void main() {
  testWidgets('空学习态诚实展示零已学、无跨天样本与无难点词，不虚构保留率', (tester) async {
    final days = _build30Days();
    await tester.pumpWidget(
      _wrapScaffold(
        Column(
          spacing: FixtureTokens.gap,
          children: [
            const MasteryOverviewCard(
              rootMastery: MasteryBreakdownView(
                totalCount: 50,
                learningCount: 0,
                reviewingCount: 0,
                stableCount: 0,
                leechCount: 0,
              ),
              wordMastery: MasteryBreakdownView(
                totalCount: 446,
                learningCount: 0,
                reviewingCount: 0,
                stableCount: 0,
                leechCount: 0,
              ),
            ),
            RecentStudyCalendarCard(
              recent30Days: days,
              todayLearningDay: days.last.learningDay,
              todayReviewCount: 0,
              totalReviewCount: 0,
            ),
            const RetentionSummaryCard(
              retention: RetentionSummaryView(
                crossDayReviewCount: 0,
                crossDayRecalledCount: 0,
                targetRetention: 0.90,
              ),
            ),
            const LeechReviewListCard(items: []),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已学 0 / 50'), findsOneWidget);
    expect(find.text('已学 0 / 446'), findsOneWidget);
    expect(find.text('尚未开始学习，完成首次复习后会在此记录掌握分布。'), findsNWidgets(2));
    expect(find.text('近 30 天学习 0 天 · 今日复习 0 次 · 累计 0 次'), findsOneWidget);
    expect(
      find.text('暂无跨天复习样本 · 完成次日及以后的复习后将自动统计真实保留率'),
      findsOneWidget,
    );
    expect(find.text('当前目标保留率：90%'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
    expect(find.text('100%'), findsNothing);
    expect(find.text('断签'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('当前没有需要特别回看的难点词，继续保持温和节奏即可。'),
      250,
    );
    expect(
      find.text('当前没有需要特别回看的难点词，继续保持温和节奏即可。'),
      findsOneWidget,
    );
  });

  testWidgets('完整统计数据正确展示分布、30天日历、保留率对比及有/无锚点难点词回调', (tester) async {
    final days = _build30Days(activeOffsets: {2, 10, 20, 28}, todayCount: 12);
    LeechReviewItemView? openedItem;
    String? openedAnchorRootId;

    final leechWithAnchor = LeechReviewItemView(
      isRoot: false,
      contentId: 'word.contradict',
      displayText: 'contradict',
      meaning: '反驳；与……矛盾',
      lapses: 4,
      reps: 11,
      anchorRootId: 'root.dict',
      anchorRootDisplayForm: 'dict-',
      anchorRootMeaning: 'say, speak',
    );
    final leechWithoutAnchor = LeechReviewItemView(
      isRoot: true,
      contentId: 'root.mit',
      displayText: 'mit- / miss-',
      meaning: 'send',
      lapses: 3,
      reps: 8,
    );

    await tester.pumpWidget(
      _wrapScaffold(
        Column(
          spacing: FixtureTokens.gap,
          children: [
            const MasteryOverviewCard(
              rootMastery: MasteryBreakdownView(
                totalCount: 109,
                learningCount: 5,
                reviewingCount: 12,
                stableCount: 8,
                leechCount: 1,
              ),
              wordMastery: MasteryBreakdownView(
                totalCount: 811,
                learningCount: 14,
                reviewingCount: 30,
                stableCount: 20,
                leechCount: 2,
              ),
            ),
            RecentStudyCalendarCard(
              recent30Days: days,
              todayLearningDay: days.last.learningDay,
              todayReviewCount: 12,
              totalReviewCount: 156,
            ),
            const RetentionSummaryCard(
              retention: RetentionSummaryView(
                crossDayReviewCount: 50,
                crossDayRecalledCount: 44,
                targetRetention: 0.90,
              ),
            ),
            LeechReviewListCard(
              items: [leechWithAnchor, leechWithoutAnchor],
              onOpenItem: (item) => openedItem = item,
              onOpenAnchorRoot: (rootId) => openedAnchorRootId = rootId,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已学 25 / 109'), findsOneWidget);
    expect(find.text('初学中 5 · 巩固中 12 · 已稳定 8 · 未学 84'), findsOneWidget);
    expect(find.text('已学 64 / 811'), findsOneWidget);
    expect(find.text('近 30 天学习 5 天 · 今日复习 12 次 · 累计 156 次'), findsOneWidget);
    expect(find.text('88%'), findsOneWidget);
    expect(find.text('回忆成功 44 / 50 次 · 目标 90%'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('contradict · 单词'), 250);
    await tester.ensureVisible(find.text('contradict · 单词'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('contradict · 单词'));
    await tester.pumpAndSettle();
    expect(openedItem?.contentId, 'word.contradict');

    await tester.scrollUntilVisible(find.text('回到词根 dict- 理解'), 250);
    await tester.ensureVisible(find.text('回到词根 dict- 理解'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('回到词根 dict- 理解'));
    await tester.pumpAndSettle();
    expect(openedAnchorRootId, 'root.dict');

    // Item without anchor root must not render any anchor button.
    await tester.scrollUntilVisible(find.text('mit- / miss- · 词根'), 250);
    expect(find.text('mit- / miss- · 词根'), findsOneWidget);
    expect(find.textContaining('回到词根'), findsOneWidget);
  });

  testWidgets('深色模式与 2x 动态字体下统计组件可滚动不溢出且具备 VoiceOver 语义', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.platformDispatcher.clearPlatformBrightnessTestValue();
    });

    final days = _build30Days(activeOffsets: {1, 5, 15}, todayCount: 8);
    await tester.pumpWidget(
      _wrapScaffold(
        Column(
          spacing: FixtureTokens.gap,
          children: [
            const MasteryOverviewCard(
              rootMastery: MasteryBreakdownView(
                totalCount: 50,
                learningCount: 2,
                reviewingCount: 3,
                stableCount: 4,
                leechCount: 0,
              ),
              wordMastery: MasteryBreakdownView(
                totalCount: 446,
                learningCount: 10,
                reviewingCount: 20,
                stableCount: 15,
                leechCount: 1,
              ),
            ),
            RecentStudyCalendarCard(
              recent30Days: days,
              todayLearningDay: days.last.learningDay,
              todayReviewCount: 8,
              totalReviewCount: 88,
            ),
            const RetentionSummaryCard(
              retention: RetentionSummaryView(
                crossDayReviewCount: 20,
                crossDayRecalledCount: 18,
                targetRetention: 0.90,
              ),
            ),
            LeechReviewListCard(
              items: [
                LeechReviewItemView(
                  isRoot: false,
                  contentId: 'word.export',
                  displayText: 'export',
                  meaning: '出口；输出',
                  lapses: 3,
                  reps: 9,
                  anchorRootId: 'root.port',
                  anchorRootDisplayForm: 'port-',
                ),
              ],
              onOpenItem: (_) {},
              onOpenAnchorRoot: (_) {},
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        '词根掌握分布，已学 9 / 50，初学中 2，巩固中 3，已稳定 4，未学 41',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        RegExp('近 30 天共活跃 4 天，起始日期 .*，今日 .*，今日复习 8 次'),
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(find.text('回到词根 port- 理解'), 250);
    expect(find.bySemanticsLabel('回到词根 port- 理解'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

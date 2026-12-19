import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/features/shared/data/drift_content_repository.dart';
import 'package:etyra/features/shared/domain/catalog_overview.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:etyra/app/etyra_app.dart';
import 'package:etyra/features/roots/presentation/widgets/fixture_widgets.dart';

import 'support/drift_widget_test_support.dart';

TextStyle effectiveStyle(WidgetTester tester, String label) {
  final finder = find.text(label).first;
  final text = tester.widget<Text>(finder);
  return DefaultTextStyle.of(tester.element(finder)).style.merge(text.style);
}

double contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
}

void main() {
  testWidgets('真实 Drift provider 在空数据库上展示空词根列表', (tester) async {
    final database = openWidgetTestMemoryDatabase();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(database)],
        child: const EtyraApp(),
      ),
    );
    await tester.tap(find.text('词根').last);
    await tester.pumpAndSettle();

    expect(find.text('暂无词根内容'), findsOneWidget);
    expect(find.text('词根示例 A'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('真实 Drift provider 在空数据库上展示空单词列表', (tester) async {
    final database = openWidgetTestMemoryDatabase();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(database)],
        child: const EtyraApp(),
      ),
    );
    await tester.tap(find.text('单词').last);
    await tester.pumpAndSettle();
    expect(find.text('暂无单词内容'), findsOneWidget);
    expect(find.textContaining('示例'), findsNothing);
    expect(find.textContaining('占位'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('launches the learner home without preview controls', (
    tester,
  ) async {
    final database = openWidgetTestMemoryDatabase();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(database)],
        child: const EtyraApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CupertinoApp), findsOneWidget);
    expect(find.text('从词根开始，\n理解单词。'), findsOneWidget);
    expect(find.text('本地词库尚未导入'), findsOneWidget);
    expect(find.text('开始学习演示'), findsOneWidget);
    expect(find.text('演示内容 · 尚未接入真实词库，学习记录不会保存。'), findsOneWidget);
    expect(find.text('预览工具'), findsNothing);
    expect(find.text('认识构词成分，探索它与单词的联系。'), findsNothing);
    expect(find.text('从一个词根出发，看看学习过程。'), findsNothing);
    expect(find.text('模拟首次提交失败'), findsNothing);
    expect(find.text('查看列表'), findsNothing);
    expect(effectiveStyle(tester, '开始学习演示').fontWeight, FontWeight.w500);
    expect(effectiveStyle(tester, '学习').fontWeight, FontWeight.w600);
    expect(
      effectiveStyle(tester, '演示内容 · 尚未接入真实词库，学习记录不会保存。').fontWeight,
      FontWeight.w500,
    );
    final context = tester.element(find.text('开始学习演示'));
    expect(
      contrast(
        FixtureTokens.secondary(context),
        FixtureTokens.background(context),
      ),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets(
    'learner home remains usable with large text and dark appearance',
    (tester) async {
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

      final database = openWidgetTestMemoryDatabase();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(database)],
          child: const EtyraApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('开始学习演示'));
      await tester.tap(find.text('开始学习演示'));
      await tester.pumpAndSettle();
      expect(find.text('词根示例 A'), findsOneWidget);
      expect(find.text('返回'), findsOneWidget);
      expect(find.byType(CupertinoNavigationBarBackButton), findsNothing);
      await tester.scrollUntilVisible(find.text('开始词根学习'), 250);
      final context = tester.element(find.text('开始词根学习'));
      final button = tester.widget<CupertinoButton>(
        find.widgetWithText(CupertinoButton, '开始词根学习'),
      );
      expect(button.color, FixtureTokens.warmAction.resolveFrom(context));
      expect(effectiveStyle(tester, '开始词根学习').fontWeight, FontWeight.w500);
      expect(effectiveStyle(tester, '释义待接入审核内容').fontWeight, FontWeight.w500);
      expect(effectiveStyle(tester, '构词关系').fontWeight, FontWeight.w600);
      expect(
        contrast(
          FixtureTokens.secondary(context),
          FixtureTokens.background(context),
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(
          FixtureTokens.secondary(context),
          FixtureTokens.surface(context),
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('autoImportBundledSeed 导入完整 v0.1 词库后直接呈现真实首屏与学习闭环', (
    tester,
  ) async {
    final database = openWidgetTestMemoryDatabase();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(database)],
        child: const EtyraApp(autoImportBundledSeed: true),
      ),
    );
    await tester.pump();
    // Bundled asset loading uses real async I/O; pump inside runAsync until
    // the bootstrap gate mounts the main tab shell.
    for (var i = 0; i < 150; i++) {
      if (find.text('开始今日学习').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    final overviewResult = await DriftContentRepository(
      database,
    ).getCatalogOverview();
    expect(overviewResult, isA<Success<CatalogOverview>>());
    final overview = (overviewResult as Success<CatalogOverview>).value;
    expect(overview.rootCount, greaterThanOrEqualTo(50));
    expect(overview.wordCount, greaterThanOrEqualTo(446));

    // Tab 0 switches automatically to real v0.2 daily plan ready view.
    expect(find.text('今日计划'), findsOneWidget);
    expect(find.text('开始今日学习'), findsOneWidget);
    expect(
      find.text(
        '本地词库已就绪 · ${overview.rootCount} 个词根 · ${overview.wordCount} 个单词 · 学习记录保存在本机。',
      ),
      findsOneWidget,
    );
    expect(find.text('开始学习演示'), findsNothing);
    expect(find.text('预览工具'), findsNothing);
    expect(find.textContaining('浏览词根'), findsNothing);
    expect(find.textContaining('浏览单词'), findsNothing);

    // Tab 1 shows first page of the bundled roots without global CTA.
    await tester.tap(find.text('词根').last);
    await tester.pumpAndSettle();
    expect(find.text('开始词根学习'), findsNothing);
    await tester.scrollUntilVisible(find.text('act- / ag-'), 250);
    expect(find.text('act- / ag-'), findsOneWidget);

    // Tab 2 shows bundled words without global CTA.
    await tester.tap(find.text('单词').last);
    await tester.pumpAndSettle();
    expect(find.text('开始单词学习'), findsNothing);
    expect(find.text('暂无单词内容'), findsNothing);
    expect(find.text('›'), findsWidgets);

    // Tab 3 shows real v0.2 settings, FSRS status, and attributions.
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('FSRS-6 官方默认参数'),
      250,
    );
    expect(find.textContaining('FSRS-6 官方默认参数'), findsOneWidget);
    final importedSummary = overview.affixCount > 0
        ? '已导入 ${overview.rootCount} 个词根 · ${overview.affixCount} 个词缀 · ${overview.wordCount} 个单词'
        : '已导入 ${overview.rootCount} 个词根 · ${overview.wordCount} 个单词';
    await tester.scrollUntilVisible(find.text(importedSummary), 250);
    expect(find.text(importedSummary), findsOneWidget);
    await tester.scrollUntilVisible(find.text('English Wiktionary'), 250);
    expect(find.text('English Wiktionary'), findsOneWidget);

    // Return to Tab 0 and start today's v0.2 daily review session.
    await tester.tap(find.text('学习').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始今日学习'));
    await tester.pumpAndSettle();

    expect(find.textContaining('已完成 0 项 · 剩余'), findsOneWidget);
    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();
    expect(find.text('记得'), findsOneWidget);
    expect(find.text('模糊'), findsOneWidget);
    expect(find.text('忘了'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

import 'package:etyra/app/composition/app_metadata.dart';
import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/review/data/dart_fsrs_engine_adapter.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/settings/presentation/settings_page.dart';
import 'package:etyra/features/shared/domain/catalog_overview.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

SeedPackage _settingsSeedPackage() {
  final source = SourceRef(
    id: 'settings-src-1',
    title: 'Synthetic Settings Source',
    locator: 'settings:1',
    licenseName: 'Test-Only',
  );
  return SeedPackage(
    packageId: 'test.settings.overview',
    version: 1,
    reviewedBy: 'test-suite',
    reviewReference: 'test-settings-001',
    reviewedAt: DateTime.utc(2026, 12, 5),
    approvedForRedistribution: true,
    roots: [
      Root(
        id: 'settings-root-1',
        lemma: 'vis',
        displayForm: '-vis-',
        language: '拉丁语',
        meaning: '看',
        verificationStatus: VerificationStatus.verified,
        sources: [source],
      ),
    ],
    words: [
      Word(
        id: 'settings-word-1',
        word: 'vision',
        normalizedWord: 'vision',
        partOfSpeech: 'n.',
        definition: 'the ability to think about or plan the future',
        translation: '视力；远见',
        sources: [source],
      ),
    ],
  );
}

final class _FailOnceOverviewRepository implements CatalogOverviewRepository {
  int attempts = 0;

  @override
  Future<Result<CatalogOverview>> getCatalogOverview() async {
    attempts++;
    if (attempts == 1) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'internal.settings.err'),
      );
    }
    return const Success(CatalogOverview(rootCount: 1, wordCount: 2));
  }
}

void main() {
  testWidgets('空库时诚实提示未导入并展示开源许可署名与版本说明', (tester) async {
    final db = openWidgetTestMemoryDatabase();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          localFsrsOptimizerAdapterProvider.overrideWithValue(
            const UnavailableFsrsOptimizerAdapter(),
          ),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('本地词库尚未导入。'), 200);
    expect(find.text('本地词库尚未导入。'), findsOneWidget);
    expect(find.text('所有词库与学习记录仅保存在本机，无需联网或账号。'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('dart-fsrs'), 200);
    expect(find.text('English Wiktionary'), findsOneWidget);
    expect(find.textContaining('CC BY-SA 4.0'), findsOneWidget);
    expect(find.text('Open English WordNet (OEWN)'), findsOneWidget);
    expect(find.textContaining('CC BY 4.0'), findsOneWidget);
    expect(find.textContaining('Princeton WordNet'), findsOneWidget);
    expect(find.text('Kaikki.org / Wiktextract'), findsOneWidget);
    expect(find.text('fsrs-rs'), findsOneWidget);
    expect(find.textContaining('BSD-3-Clause'), findsOneWidget);
    expect(find.text('dart-fsrs'), findsOneWidget);
    expect(find.textContaining('MIT'), findsWidgets);
    await tester.scrollUntilVisible(find.text('cupertino_icons'), 200);
    expect(find.text('cupertino_icons'), findsOneWidget);
    expect(find.text('Flutter / MIT，用于原生 iOS 风格图标字形。'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('当前版本：v$etyraAppVersion'),
      200,
    );
    expect(find.text('当前版本：v$etyraAppVersion'), findsOneWidget);
    expect(find.textContaining('v0.2 记忆模型版'), findsNothing);
    expect(find.textContaining('将在后续版本接入'), findsNothing);
    await tester.scrollUntilVisible(find.text('FSRS 参数与离线微调'), -200);
    expect(find.textContaining('FSRS-6 官方默认参数'), findsOneWidget);
    expect(find.text('已累计有效复习：0 / 400 条'), findsOneWidget);
    expect(find.text('当前设备未启用本地离线参数微调引擎。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('支持修改学习偏好并持久化至本地数据库', (tester) async {
    final db = openWidgetTestMemoryDatabase();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    // Switch rating mode to 2-key.
    await tester.tap(find.text('2 键'));
    await tester.pumpAndSettle();

    // Increment daily new limit from 15 -> 20.
    await tester.tap(find.bySemanticsLabel('增加每日新词上限'));
    await tester.pumpAndSettle();
    expect(find.text('20 词/天'), findsOneWidget);

    // Toggle sibling burying off.
    await tester.scrollUntilVisible(find.text('同族词错峰'), 200);
    await tester.tap(find.byType(CupertinoSwitch).first);
    await tester.pumpAndSettle();

    // Re-mount SettingsPage and verify persisted preferences load back.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: SettingsPage(key: ValueKey('reloaded'))),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('20 词/天'), findsOneWidget);
    final switchWidget = tester.widget<CupertinoSwitch>(
      find.byType(CupertinoSwitch).first,
    );
    expect(switchWidget.value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('已导入词库时展示真实词根与单词计数', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final receipt = await SeedImporter(db).importPackage(_settingsSeedPackage());
    expect(receipt, isA<Success<SeedImportReceipt>>());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('已导入 1 个词根 · 1 个单词'), 200);
    expect(find.text('已导入 1 个词根 · 1 个单词'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('读取词库计数失败时提供重试且不泄露内部错误', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final repo = _FailOnceOverviewRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          catalogOverviewRepositoryProvider.overrideWithValue(repo),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('本地词库信息暂时无法读取。'), 200);
    expect(find.text('本地词库信息暂时无法读取。'), findsOneWidget);
    expect(find.textContaining('internal.settings.err'), findsNothing);

    await tester.scrollUntilVisible(find.text('重试'), 200);
    await tester.ensureVisible(find.text('重试'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('已导入 1 个词根 · 2 个单词'));
    expect(find.text('已导入 1 个词根 · 2 个单词'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('深色模式、2x 动态字体与 VoiceOver 语义下设置页可滚动', (tester) async {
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

    final semantics = tester.ensureSemantics();
    final db = openWidgetTestMemoryDatabase();
    await SeedImporter(db).importPackage(_settingsSeedPackage());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('已导入 1 个词根 · 1 个单词'), 250);
    expect(find.text('已导入 1 个词根 · 1 个单词'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('当前版本：v$etyraAppVersion'),
      250,
    );
    expect(find.text('当前版本：v$etyraAppVersion'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}

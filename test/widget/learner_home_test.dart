import 'package:drift/native.dart';
import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/roots/presentation/learner_home_view.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/page.dart' as domain;
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_roots.dart';
import '../support/fake_words.dart';

SeedPackage _homeTestSeedPackage() {
  final source = SourceRef(
    id: 'home-src-1',
    title: 'Synthetic Home Source',
    locator: 'home:1',
    licenseName: 'Test-Only',
  );
  return SeedPackage(
    packageId: 'test.home.dual_state',
    version: 1,
    reviewedBy: 'test-suite',
    reviewReference: 'test-home-001',
    reviewedAt: DateTime.utc(2026, 11, 29),
    approvedForRedistribution: true,
    roots: [
      Root(
        id: 'home-root-1',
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
        id: 'home-word-1',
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

void main() {
  testWidgets('空库状态显示诚实空态与明确标注的演示入口，不伪造统计', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('本地词库尚未导入'), findsOneWidget);
    expect(find.text('开始学习演示'), findsOneWidget);
    expect(find.text('演示内容 · 尚未接入真实词库，学习记录不会保存。'), findsOneWidget);
    expect(find.text('开始词根学习'), findsNothing);
    expect(find.textContaining('连续学习'), findsNothing);
    expect(find.textContaining('FSRS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('已导入词库状态展示真实学习入口并可完成词根学习闭环', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final receipt = await SeedImporter(db).importPackage(_homeTestSeedPackage());
    expect(receipt, isA<Success<SeedImportReceipt>>());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('开始词根学习'), findsOneWidget);
    expect(find.text('开始单词学习'), findsOneWidget);
    expect(find.text('本地词库已就绪 · 学习记录保存在本机。'), findsOneWidget);
    expect(find.text('开始学习演示'), findsNothing);

    await tester.tap(find.text('开始词根学习'));
    await tester.pumpAndSettle();

    expect(find.text('-vis-'), findsOneWidget);
    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();
    expect(find.text('看'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看总结'));
    await tester.pumpAndSettle();
    expect(find.text('本组学习已完成'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('读取词库状态失败时提供重试且不泄露内部错误', (tester) async {
    var attempts = 0;
    final fakeRoots = FakeRoots()
      ..list = (_) async => ++attempts == 1
          ? const Failure(DomainFailure(FailureKind.storage, 'internal.db.err'))
          : Success(domain.Page(items: []));
    final fakeWords = FakeWords()
      ..list = (_) async => attempts == 1
          ? const Failure(DomainFailure(FailureKind.storage, 'internal.db.err'))
          : Success(domain.Page(items: []));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          rootRepositoryProvider.overrideWithValue(fakeRoots),
          wordRepositoryProvider.overrideWithValue(fakeWords),
        ],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('本地词库暂时无法读取'), findsOneWidget);
    expect(find.textContaining('internal.db.err'), findsNothing);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(find.text('本地词库尚未导入'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('深色模式、2x 动态字体与 VoiceOver 语义在真实词库态下正常', (tester) async {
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
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await SeedImporter(db).importPackage(_homeTestSeedPackage());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('从词根开始，\n理解单词。'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('浏览单词  ›'), 200);
    expect(find.text('浏览单词  ›'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}

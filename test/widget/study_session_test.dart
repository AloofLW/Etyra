import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/roots/presentation/root_catalog_page.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/study/data/drift_study_repository.dart';
import 'package:etyra/features/study/domain/study_models.dart';
import 'package:etyra/features/study/domain/study_repository.dart';
import 'package:etyra/features/study/presentation/study_session_page.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

/// Synthetic test-only seed package for isolated SQLite verification.
SeedPackage _testSeedPackage() {
  final source = SourceRef(
    id: 'test-src-1',
    title: 'Synthetic Test Source',
    locator: 'test:1',
    licenseName: 'Test-Only',
  );
  return SeedPackage(
    packageId: 'test.study.loop',
    version: 1,
    reviewedBy: 'test-suite',
    reviewReference: 'test-ref-001',
    reviewedAt: DateTime.utc(2026, 11, 29),
    approvedForRedistribution: true,
    roots: [
      Root(
        id: 'root-test-1',
        lemma: 'testroot1',
        displayForm: '测试词根一',
        language: '测试语',
        meaning: '测试词根释义一',
        originNote: '测试词源说明一',
        verificationStatus: VerificationStatus.verified,
        sources: [source],
      ),
      Root(
        id: 'root-test-2',
        lemma: 'testroot2',
        displayForm: '测试词根二',
        language: '测试语',
        meaning: '测试词根释义二',
        verificationStatus: VerificationStatus.unverified,
        sources: [source],
      ),
    ],
    words: [
      Word(
        id: 'word-test-1',
        word: 'testword1',
        normalizedWord: 'testword1',
        partOfSpeech: 'n.',
        definition: 'synthetic definition 1',
        translation: '测试单词释义一',
        sources: [source],
      ),
      Word(
        id: 'word-test-2',
        word: 'testword2',
        normalizedWord: 'testword2',
        partOfSpeech: 'v.',
        definition: 'synthetic definition 2',
        translation: '测试单词释义二',
        sources: [source],
      ),
    ],
    components: [
      WordComponent(
        wordId: 'word-test-1',
        componentType: ComponentType.root,
        componentId: 'root-test-1',
        role: ComponentRole.root,
        confidence: 1.0,
        sources: [source],
      ),
    ],
  );
}

Future<AppDatabase> _seededDb() async {
  final db = openWidgetTestMemoryDatabase();
  final receipt = await SeedImporter(db).importPackage(_testSeedPackage());
  expect(receipt, isA<Success<SeedImportReceipt>>());
  return db;
}

Future<void> _tap(WidgetTester tester, String text) async {
  if (find.text(text).evaluate().isEmpty &&
      find.byType(Scrollable).evaluate().length == 1) {
    await tester.scrollUntilVisible(find.text(text), 200);
  }
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

final class _FailOnceStudyRepository implements StudyRepository {
  _FailOnceStudyRepository(this._inner);
  final StudyRepository _inner;
  bool _failedOnce = false;

  @override
  Future<Result<StudySessionStart>> startStudySession(
    StudyMode mode, {
    List<String>? contentIds,
  }) => _inner.startStudySession(mode, contentIds: contentIds);

  @override
  Future<Result<AnswerResult>> submitAnswer(AnswerInput input) async {
    if (!_failedOnce) {
      _failedOnce = true;
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.simulated_write_error'),
      );
    }
    return _inner.submitAnswer(input);
  }

  @override
  Future<Result<AnswerResult>> skipItem(String sessionId, String itemId) =>
      _inner.skipItem(sessionId, itemId);

  @override
  Future<Result<SessionSummary>> finishSession(String sessionId) =>
      _inner.finishSession(sessionId);

  @override
  Future<Result<SessionSummary>> abandonSession(String sessionId) =>
      _inner.abandonSession(sessionId);
}

void main() {
  testWidgets('完整词根学习闭环：列表 -> 详情 -> 学习 -> 持久化 -> 返回刷新进度', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: RootCatalogPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('测试词根一'), findsOneWidget);
    await _tap(tester, '测试词根一');

    expect(find.text('学习进度：尚未学习'), findsOneWidget);
    await _tap(tester, '开始学习此词根');

    expect(find.text('测试词根一'), findsOneWidget);
    expect(find.text('先在心里回忆，再查看答案。'), findsOneWidget);
    await _tap(tester, '显示答案');

    expect(find.text('测试词根释义一'), findsOneWidget);
    await _tap(tester, '知道了');

    expect(find.text('已标记“知道了”。这表示本次回忆反馈，不代表长期掌握。'), findsOneWidget);
    await _tap(tester, '查看总结');

    expect(find.text('本组学习已完成'), findsOneWidget);
    expect(find.text('学习记录已保存到本地。'), findsOneWidget);
    await _tap(tester, '完成并返回');

    // Detail page refreshes learning state from SQLite.
    expect(
      find.text('学习进度：已完成首轮 · 已学 1 次（仅表示完成一次主动回忆）'),
      findsOneWidget,
    );

    // Linked word navigation works from root detail -> word detail -> word study.
    await tester.scrollUntilVisible(find.text('testword1'), 200);
    await _tap(tester, 'testword1');
    expect(find.text('测试单词释义一'), findsOneWidget);
    expect(find.text('学习进度：尚未学习'), findsOneWidget);

    await _tap(tester, '开始学习此单词');
    await _tap(tester, '显示答案');
    await _tap(tester, '需要再学');
    await _tap(tester, '查看总结');
    await _tap(tester, '完成并返回');

    expect(find.text('学习进度：学习中 · 已学 1 次'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('退出学习弹窗可取消，确认后放弃会话并保留已完成计数', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(
          home: StudySessionPage(
            mode: StudyMode.roots,
            contextLabel: '全部词根',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Complete item 1 of 2
    await _tap(tester, '显示答案');
    await _tap(tester, '知道了');
    await _tap(tester, '下一项');

    expect(find.text('测试词根二'), findsOneWidget);

    // Open exit confirmation and cancel
    await _tap(tester, '退出');
    expect(find.text('结束本次学习？'), findsOneWidget);
    await _tap(tester, '继续学习');
    expect(find.text('测试词根二'), findsOneWidget);

    // Open exit confirmation and confirm abandon
    await _tap(tester, '退出');
    await _tap(tester, '结束学习');

    expect(find.text('本次学习已结束'), findsOneWidget);
    expect(find.text('尚未完成'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('提交失败后位置与计数不变，重试成功且不泄露内部错误键', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          studyRepositoryProvider.overrideWithValue(
            _FailOnceStudyRepository(DriftStudyRepository(db)),
          ),
        ],
        child: const CupertinoApp(
          home: StudySessionPage(
            mode: StudyMode.roots,
            contentIds: ['root-test-1'],
            contextLabel: '测试词根一',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _tap(tester, '显示答案');
    await _tap(tester, '知道了');

    // First submit fails gracefully without advancing or leaking internal key.
    expect(find.text('提交未成功保存，请重试。'), findsOneWidget);
    expect(find.text('当前位置和计数未改变，可再次选择原操作重试。'), findsOneWidget);
    expect(find.textContaining('simulated_write_error'), findsNothing);
    expect(find.text('第 1 / 1 项 · 完成 0 · 跳过 0'), findsOneWidget);

    // Retry succeeds cleanly.
    await _tap(tester, '知道了');
    expect(find.text('第 1 / 1 项 · 完成 1 · 跳过 0'), findsOneWidget);
    await _tap(tester, '查看总结');
    expect(find.text('本组学习已完成'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('空数据库进入学习显示诚实空态，不回退演示内容', (tester) async {
    final db = openWidgetTestMemoryDatabase();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: StudySessionPage(mode: StudyMode.words)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('暂无可学习内容'), findsOneWidget);
    expect(find.textContaining('演示'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('跳过项不计入完成数，深色模式和大字号下可正常完成总结', (tester) async {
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

    final db = await _seededDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(
          home: StudySessionPage(
            mode: StudyMode.words,
            contextLabel: '全部单词',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _tap(tester, '跳过本项');
    expect(find.text('已跳过。本项不计入完成数。'), findsOneWidget);
    await _tap(tester, '下一项');

    await _tap(tester, '显示答案');
    await _tap(tester, '知道了');
    await _tap(tester, '查看总结');

    expect(find.text('本组学习已完成'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('再学一组'), 200);
    expect(find.text('再学一组'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

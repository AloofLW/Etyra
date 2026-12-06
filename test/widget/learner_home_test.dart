import 'package:drift/drift.dart' show Value;
import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/review/domain/review_repository.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/roots/presentation/learner_home_view.dart';
import 'package:etyra/features/shared/domain/catalog_overview.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/study/data/drift_learning_state_repository.dart';
import 'package:etyra/features/study/data/drift_study_repository.dart';
import 'package:etyra/features/study/domain/study_models.dart';
import 'package:etyra/features/study/domain/study_repository.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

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
      Root(
        id: 'home-root-2',
        lemma: 'aud',
        displayForm: '-aud-',
        language: '拉丁语',
        meaning: '听',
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

final class _FailOnceCatalogOverviewRepository
    implements CatalogOverviewRepository {
  int attempts = 0;

  @override
  Future<Result<CatalogOverview>> getCatalogOverview() async {
    attempts++;
    if (attempts == 1) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'internal.overview.err'),
      );
    }
    return const Success(CatalogOverview(rootCount: 0, wordCount: 0));
  }
}

final class _NullRecoveryRepository implements StudySessionRecoveryRepository {
  const _NullRecoveryRepository();

  @override
  Future<Result<ResumableSession?>> findResumableSession() async =>
      const Success(null);

  @override
  Future<Result<int>> abandonStaleSessions({
    Duration olderThan = const Duration(hours: 24),
  }) async => const Success(0);
}

final class _FailOnceAbandonStudyRepository implements StudyRepository {
  _FailOnceAbandonStudyRepository(this._inner);
  final StudyRepository _inner;
  bool _failedOnce = false;

  @override
  Future<Result<StudySessionStart>> startStudySession(
    StudyMode mode, {
    List<String>? contentIds,
  }) => _inner.startStudySession(mode, contentIds: contentIds);

  @override
  Future<Result<AnswerResult>> submitAnswer(AnswerInput input) =>
      _inner.submitAnswer(input);

  @override
  Future<Result<AnswerResult>> skipItem(String sessionId, String itemId) =>
      _inner.skipItem(sessionId, itemId);

  @override
  Future<Result<SessionSummary>> finishSession(String sessionId) =>
      _inner.finishSession(sessionId);

  @override
  Future<Result<SessionSummary>> abandonSession(String sessionId) async {
    if (!_failedOnce) {
      _failedOnce = true;
      return const Failure(
        DomainFailure(FailureKind.storage, 'internal.abandon.err'),
      );
    }
    return _inner.abandonSession(sessionId);
  }
}

Future<String> _seedPartialRootSession(AppDatabase db) async {
  final repo = DriftStudyRepository(db);
  final start = await repo.startStudySession(StudyMode.roots);
  final started = (start as Success<StudySessionStart>).value;
  final sessionId = started.session!.id;
  final firstCard = started.firstCard!;
  await repo.submitAnswer(
    AnswerInput(
      sessionId: sessionId,
      itemId: firstCard.itemId,
      rating: AnswerRating.recalled,
      responseMilliseconds: 500,
    ),
  );
  return sessionId;
}

void main() {
  testWidgets('空库状态消费 getCatalogOverviewProvider 显示诚实空态与演示入口', (
    tester,
  ) async {
    final db = openWidgetTestMemoryDatabase();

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

  testWidgets('读取词库概览失败时提供重试且不泄露内部错误', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final overviewRepo = _FailOnceCatalogOverviewRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          catalogOverviewRepositoryProvider.overrideWithValue(overviewRepo),
          studySessionRecoveryRepositoryProvider.overrideWithValue(
            const _NullRecoveryRepository(),
          ),
        ],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('本地词库暂时无法读取'), findsOneWidget);
    expect(find.textContaining('internal.overview.err'), findsNothing);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(find.text('本地词库尚未导入'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('存在未完成会话时展示恢复提示，点击继续学习接着上次进度完成并刷新', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final receipt = await SeedImporter(db).importPackage(_homeTestSeedPackage());
    expect(receipt, isA<Success<SeedImportReceipt>>());
    await _seedPartialRootSession(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('继续上次学习'), findsOneWidget);
    expect(find.text('已完成 1 / 2 项'), findsOneWidget);

    await tester.tap(find.text('继续学习'));
    await tester.pumpAndSettle();

    // Resumes directly at card 2 of 2 without creating a new session.
    expect(find.text('第 2 / 2 项 · 完成 1 · 跳过 0'), findsOneWidget);
    expect(find.text('-aud-'), findsOneWidget);

    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看总结'));
    await tester.pumpAndSettle();
    expect(find.text('本组学习已完成'), findsOneWidget);

    await tester.tap(find.text('完成并返回'));
    await tester.pumpAndSettle();

    // Prompt disappears once session is completed.
    expect(find.text('继续上次学习'), findsNothing);
    expect(find.text('开始今日学习'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('点击放弃并重新开始保留已提交记录、开启新会话，且失败时可重试', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final receipt = await SeedImporter(db).importPackage(_homeTestSeedPackage());
    expect(receipt, isA<Success<SeedImportReceipt>>());
    await _seedPartialRootSession(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          studyRepositoryProvider.overrideWithValue(
            _FailOnceAbandonStudyRepository(DriftStudyRepository(db)),
          ),
        ],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('继续上次学习'), findsOneWidget);

    // First abandon fails gracefully without leaking internal key.
    await tester.tap(find.text('放弃并重新开始'));
    await tester.pumpAndSettle();
    expect(find.text('放弃上次会话失败，请重试。'), findsOneWidget);
    expect(find.textContaining('internal.abandon.err'), findsNothing);

    // Retry succeeds and starts a fresh session at card 1 of 2.
    await tester.tap(find.text('放弃并重新开始'));
    await tester.pumpAndSettle();
    expect(find.text('第 1 / 2 项 · 完成 0 · 跳过 0'), findsOneWidget);
    expect(find.text('-vis-'), findsOneWidget);

    // Previously submitted learning state for home-root-1 is preserved.
    final stateResult = await DriftLearningStateRepository(
      db,
    ).getState(ContentType.root, 'home-root-1');
    expect(
      (stateResult as Success<LearningState>).value.stage,
      LearningStage.learned,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('超过 24 小时的孤儿会话进入首屏时被自动清理，不弹出恢复提示', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final receipt = await SeedImporter(db).importPackage(_homeTestSeedPackage());
    expect(receipt, isA<Success<SeedImportReceipt>>());
    final sessionId = await _seedPartialRootSession(db);

    final staleStartedAt = DateTime.now()
        .toUtc()
        .subtract(const Duration(hours: 25))
        .millisecondsSinceEpoch;
    await (db.update(db.studySessions)
          ..where((row) => row.id.equals(sessionId)))
        .write(StudySessionsCompanion(startedAt: Value(staleStartedAt)));
    await (db.update(
      db.studyLogs,
    )..where((row) => row.sessionId.equals(sessionId)))
        .write(StudyLogsCompanion(answeredAt: Value(staleStartedAt)));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('继续上次学习'), findsNothing);
    expect(find.text('开始今日学习'), findsOneWidget);

    final sessionRow = await (db.select(
      db.studySessions,
    )..where((row) => row.id.equals(sessionId))).getSingle();
    expect(sessionRow.status, StudySessionStatus.abandoned.name);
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
    final db = openWidgetTestMemoryDatabase();
    await SeedImporter(db).importPackage(_homeTestSeedPackage());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('从词根开始，\n理解单词。'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('本地词库已就绪 · 2 个词根 · 1 个单词 · 学习记录保存在本机。'),
      200,
    );
    expect(
      find.text('本地词库已就绪 · 2 个词根 · 1 个单词 · 学习记录保存在本机。'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('积压到期项较多时展示温和断学防崩盘提示并支持暂停今日新词', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await SeedImporter(db).importPackage(_homeTestSeedPackage());
    final backlogRepo = _BacklogPlanReviewRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          reviewRepositoryProvider.overrideWithValue(backlogRepo),
        ],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('今日计划'), findsOneWidget);
    expect(find.text('待复习 12 · 新学 3'), findsOneWidget);
    expect(find.text('到期项较多，建议先完成核心复习。'), findsOneWidget);
    expect(find.text('今日仅复习，暂停新词'), findsOneWidget);

    await tester.tap(find.text('今日仅复习，暂停新词'));
    await tester.pumpAndSettle();

    expect(find.text('待复习 12 · 新学 0'), findsOneWidget);
    expect(find.text('恢复今日新词'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

final class _BacklogPlanReviewRepository implements ReviewRepository {
  @override
  Future<Result<DailyStudyPlan>> buildDailyStudyPlan({
    DateTime? asOfUtc,
    Duration? localUtcOffset,
    bool pauseNewWordsForCatchUp = false,
  }) async => Success(
    DailyStudyPlan(
      learningDay: '2026-12-06',
      items: const [
        PlannedStudyItem(
          contentType: ContentType.root,
          contentId: 'home-root-1',
          reason: PlannedCardReason.dueReview,
        ),
      ],
      totalDueCount: 120,
      plannedReviewCount: 12,
      plannedNewCount: pauseNewWordsForCatchUp ? 0 : 3,
      buriedSiblingCount: 1,
      backlogRecoveryRecommended: true,
    ),
  );

  @override
  Future<Result<ReviewSubmissionResult>> submitReview(
    ReviewSubmissionInput input,
  ) => throw UnimplementedError();

  @override
  Future<Result<FsrsCardState>> getCardState(
    ContentType contentType,
    String contentId,
  ) => throw UnimplementedError();

  @override
  Future<Result<FsrsParameters>> getActiveProfile() =>
      throw UnimplementedError();

  @override
  Future<Result<int>> getValidReviewLogCount() => throw UnimplementedError();
}

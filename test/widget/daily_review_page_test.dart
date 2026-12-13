import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/review/domain/review_repository.dart';
import 'package:etyra/features/review/presentation/daily_review_page.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

SeedPackage _reviewSeedPackage() {
  final source = SourceRef(
    id: 'rev-src-1',
    title: 'Synthetic Review Source',
    locator: 'rev:1',
    licenseName: 'Test-Only',
  );
  return SeedPackage(
    packageId: 'test.review.page',
    version: 1,
    reviewedBy: 'test-suite',
    reviewReference: 'test-rev-001',
    reviewedAt: DateTime.utc(2026, 12, 6),
    approvedForRedistribution: true,
    roots: [
      Root(
        id: 'rev-root-1',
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
        id: 'rev-word-1',
        word: 'vision',
        normalizedWord: 'vision',
        partOfSpeech: 'n.',
        definition: 'the faculty or state of being able to see',
        translation: '视力；远见',
        sources: [source],
      ),
    ],
    components: [
      WordComponent(
        wordId: 'rev-word-1',
        componentType: ComponentType.root,
        componentId: 'rev-root-1',
        role: ComponentRole.root,
        confidence: 1.0,
        sources: [source],
      ),
    ],
  );
}

final class _RecordingReviewRepository implements ReviewRepository {
  _RecordingReviewRepository(this._inner);
  final ReviewRepository _inner;
  final List<ReviewSubmissionInput> inputs = [];
  bool failNextSubmit = false;

  @override
  Future<Result<DailyStudyPlan>> buildDailyStudyPlan({
    DateTime? asOfUtc,
    Duration? localUtcOffset,
    bool pauseNewWordsForCatchUp = false,
  }) => _inner.buildDailyStudyPlan(
    asOfUtc: asOfUtc,
    localUtcOffset: localUtcOffset,
    pauseNewWordsForCatchUp: pauseNewWordsForCatchUp,
  );

  @override
  Future<Result<ReviewSubmissionResult>> submitReview(
    ReviewSubmissionInput input,
  ) async {
    if (failNextSubmit) {
      failNextSubmit = false;
      return const Failure(
        DomainFailure(FailureKind.storage, 'internal.review.err'),
      );
    }
    inputs.add(input);
    return _inner.submitReview(input);
  }

  @override
  Future<Result<FsrsCardState>> getCardState(
    ContentType contentType,
    String contentId,
  ) => _inner.getCardState(contentType, contentId);

  @override
  Future<Result<FsrsParameters>> getActiveProfile() => _inner.getActiveProfile();

  @override
  Future<Result<int>> getValidReviewLogCount() =>
      _inner.getValidReviewLogCount();
}

void main() {
  testWidgets('3 键模式支持按需构词线索、会话内重现直至毕业并写入 review_logs', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await SeedImporter(db).importPackage(_reviewSeedPackage());
    final recorder = _RecordingReviewRepository(DriftReviewRepository(db));

    final items = [
      const PlannedStudyItem(
        contentType: ContentType.word,
        contentId: 'rev-word-1',
        reason: PlannedCardReason.anchoredNewWord,
        anchorRootId: 'rev-root-1',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          reviewRepositoryProvider.overrideWithValue(recorder),
        ],
        child: CupertinoApp(
          home: DailyReviewPage(
            initialItems: items,
            ratingMode: ReviewRatingMode.threeKey,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('vision'), findsOneWidget);
    expect(find.text('已完成 0 项 · 剩余 1 项'), findsOneWidget);

    // Expand progressive morphology hint and verify usedHint is recorded.
    await tester.tap(find.text('查看构词线索'));
    await tester.pumpAndSettle();
    expect(find.textContaining('-vis-（看）'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('显示答案'), 200);
    await tester.ensureVisible(find.text('显示答案'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();

    // 3-key mode exposes 记得 / 模糊 / 忘了 (no easy).
    expect(find.text('记得'), findsOneWidget);
    expect(find.text('模糊'), findsOneWidget);
    expect(find.text('忘了'), findsOneWidget);

    // Tapping 忘了 keeps the card in learning state and re-queues it.
    await tester.scrollUntilVisible(find.text('忘了'), 200);
    await tester.ensureVisible(find.text('忘了'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('忘了'));
    await tester.pumpAndSettle();

    expect(recorder.inputs.length, 1);
    expect(recorder.inputs.first.usedHint, isTrue);
    expect(recorder.inputs.first.rating, FsrsRating.again);
    expect(find.text('vision'), findsOneWidget);
    expect(find.text('已完成 0 项 · 剩余 1 项'), findsOneWidget);

    // Next pass: reveal and tap 记得 until card graduates out of learning.
    for (var i = 0; i < 4; i++) {
      if (find.text('本组今日学习已完成').evaluate().isNotEmpty) break;
      await tester.tap(find.text('显示答案'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('记得'));
      await tester.pumpAndSettle();
    }

    expect(find.text('本组今日学习已完成'), findsOneWidget);
    expect(find.text('完成卡片：1 项'), findsOneWidget);
    final logCount = await db.select(db.reviewLogs).get();
    expect(logCount.length, greaterThanOrEqualTo(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('2 键模式与长期复习态默认隐藏构词线索，提交失败可重试', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await SeedImporter(db).importPackage(_reviewSeedPackage());
    final recorder = _RecordingReviewRepository(DriftReviewRepository(db))
      ..failNextSubmit = true;

    final items = [
      const PlannedStudyItem(
        contentType: ContentType.word,
        contentId: 'rev-word-1',
        reason: PlannedCardReason.dueReview,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          reviewRepositoryProvider.overrideWithValue(recorder),
        ],
        child: CupertinoApp(
          home: DailyReviewPage(
            initialItems: items,
            ratingMode: ReviewRatingMode.twoKey,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Long-term due review hides morphology hint button by default.
    expect(find.text('查看构词线索'), findsNothing);

    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();

    expect(find.text('记得'), findsOneWidget);
    expect(find.text('需巩固'), findsOneWidget);
    expect(find.text('模糊'), findsNothing);

    // First submit fails gracefully without losing position.
    await tester.tap(find.text('记得'));
    await tester.pumpAndSettle();
    expect(find.text('提交未成功保存，请重试。'), findsOneWidget);
    expect(find.textContaining('internal.review.err'), findsNothing);

    // Retry succeeds cleanly and advances/re-queues without error.
    await tester.tap(find.text('记得'));
    await tester.pumpAndSettle();
    expect(find.text('提交未成功保存，请重试。'), findsNothing);
    expect(recorder.inputs.length, 1);

    // Complete remaining short-term learning step to graduate.
    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记得'));
    await tester.pumpAndSettle();
    expect(find.text('本组今日学习已完成'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('深色模式、2x 动态字体与 VoiceOver 语义在每日复习页正常', (tester) async {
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
    await SeedImporter(db).importPackage(_reviewSeedPackage());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: CupertinoApp(
          home: DailyReviewPage(
            initialItems: const [
              PlannedStudyItem(
                contentType: ContentType.root,
                contentId: 'rev-root-1',
                reason: PlannedCardReason.leechRootAnchorRecall,
              ),
            ],
            ratingMode: ReviewRatingMode.threeKey,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('词根锚点回看'), findsOneWidget);
    expect(find.bySemanticsLabel('已完成 0 项，队列剩余 1 项'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('显示答案'), 200);
    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();
    expect(find.text('看'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}

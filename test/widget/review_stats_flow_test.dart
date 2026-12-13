import 'dart:convert';

import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/data/drift_content_package_repository.dart';
import 'package:etyra/features/review/application/get_review_stats.dart';
import 'package:etyra/features/review/domain/review_stats_models.dart';
import 'package:etyra/features/review/domain/review_stats_repository.dart';
import 'package:etyra/features/review/presentation/review_stats_views.dart';
import 'package:etyra/features/roots/presentation/learner_home_view.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

Future<void> _seedCatalog(AppDatabase db) async {
  final json = jsonEncode({
    'format': 'etyra-seed-package',
    'formatVersion': 1,
    'packageId': 'etyra-stats-flow-pack',
    'version': 1,
    'review': {
      'reviewedBy': 'Etyra Editorial',
      'reviewReference': 'ET-11-TEST',
      'reviewedAt': '2026-12-12T10:00:00Z',
      'approvedForRedistribution': true,
    },
    'sources': [
      {
        'id': 'src-cc0',
        'title': 'Core CC0 Lexicon',
        'url': 'https://example.invalid/cc0',
        'licenseName': 'CC0 1.0',
        'redistributionDecision': 'approved_for_redistribution',
      },
    ],
    'roots': [
      {
        'id': 'root.dict',
        'lemma': 'dict',
        'displayForm': 'dict-',
        'language': 'Latin',
        'meaning': 'say, speak',
        'originNote': 'Latin dicere',
        'reviewStatus': 'approved',
        'verificationStatus': 'verified',
        'sourceIds': ['src-cc0'],
      },
    ],
    'affixes': const <Map<String, Object?>>[],
    'words': [
      {
        'id': 'word.contradict',
        'word': 'contradict',
        'normalizedWord': 'contradict',
        'partOfSpeech': 'v.',
        'definition': 'deny the truth of a statement',
        'translation': '反驳；与……矛盾',
        'pronunciationRef': null,
        'reviewStatus': 'approved',
        'sourceIds': ['src-cc0'],
      },
      {
        'id': 'word.orphan',
        'word': 'orphan',
        'normalizedWord': 'orphan',
        'partOfSpeech': 'n.',
        'definition': 'a word without a root link in this test',
        'translation': '无锚点测试词',
        'pronunciationRef': null,
        'reviewStatus': 'approved',
        'sourceIds': ['src-cc0'],
      },
      {
        'id': 'word.predict',
        'word': 'predict',
        'normalizedWord': 'predict',
        'partOfSpeech': 'v.',
        'definition': 'say what will happen in the future',
        'translation': '预测',
        'pronunciationRef': null,
        'reviewStatus': 'approved',
        'sourceIds': ['src-cc0'],
      },
    ],
    'components': [
      {
        'wordId': 'word.contradict',
        'componentType': 'root',
        'componentId': 'root.dict',
        'role': 'root',
        'confidence': 0.96,
        'reviewStatus': 'approved',
        'sourceIds': ['src-cc0'],
      },
      {
        'wordId': 'word.predict',
        'componentType': 'root',
        'componentId': 'root.dict',
        'role': 'root',
        'confidence': 0.96,
        'reviewStatus': 'approved',
        'sourceIds': ['src-cc0'],
      },
    ],
    'examples': const <Map<String, Object?>>[],
  });
  final res = await DriftContentPackageRepository(db).importPackageJson(json);
  expect(res, isA<Success<Object>>());
}

Future<void> _insertLearningState(
  AppDatabase db, {
  required ContentType contentType,
  required String contentId,
  required String stage,
  String? fsrsState,
  double? stability,
  int reps = 1,
  int lapses = 0,
  bool isLeech = false,
}) async {
  await db.customStatement(
    'INSERT INTO learning_states ('
    'content_type, content_id, stage, last_studied_at, study_count, '
    'due_at, fsrs_state_json, fsrs_due_at, fsrs_version, '
    'scheduler_engine, params_profile_id, fsrs_state, stability, difficulty, '
    'reps, lapses, scheduled_days, consecutive_lapses, '
    'consecutive_good_after_leech, is_leech, buried_until_day'
    ') VALUES (?, ?, ?, ?, ?, NULL, NULL, NULL, ?, ?, ?, ?, ?, NULL, ?, ?, NULL, 0, 0, ?, NULL)',
    [
      contentType.name,
      contentId,
      stage,
      DateTime.utc(2026, 12, 12, 10).millisecondsSinceEpoch,
      reps,
      fsrsState == null ? null : 'fsrs-6',
      fsrsState == null ? null : 'dart-fsrs',
      fsrsState == null ? null : 'fsrs-6-default',
      fsrsState,
      stability,
      reps,
      lapses,
      isLeech ? 1 : 0,
    ],
  );
}

Future<void> _insertReviewLog(
  AppDatabase db, {
  required String id,
  required ContentType contentType,
  required String contentId,
  required String rating,
  required String learningDay,
  required int elapsedDays,
  DateTime? reviewedAt,
}) async {
  await db.customStatement(
    'INSERT INTO review_logs ('
    'id, session_id, content_type, content_id, rating, used_hint, response_ms, '
    'reviewed_at, learning_day, elapsed_days, scheduled_days, '
    'scheduler_engine, scheduler_version, params_profile_id, '
    'state_before_json, state_after_json'
    ") VALUES (?, NULL, ?, ?, ?, 0, 900, ?, ?, ?, 3, 'dart-fsrs', 'fsrs-6', 'fsrs-6-default', '{}', '{}')",
    [
      id,
      contentType.name,
      contentId,
      rating,
      (reviewedAt ?? DateTime.utc(2026, 12, 12, 10)).millisecondsSinceEpoch,
      learningDay,
      elapsedDays,
    ],
  );
}

String _todayLearningDay() {
  final now = DateTime.now();
  final shifted = now.subtract(const Duration(hours: 4));
  final y = shifted.year.toString().padLeft(4, '0');
  final m = shifted.month.toString().padLeft(2, '0');
  final d = shifted.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

final class _FlakyReviewStatsRepository implements ReviewStatsRepository {
  int calls = 0;

  @override
  Future<Result<ReviewStatsSnapshot>> getReviewStats({DateTime? now}) async {
    calls++;
    if (calls == 1) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.read_failed'),
      );
    }
    final today = _todayLearningDay();
    return Success(
      ReviewStatsSnapshot(
        generatedAt: DateTime.utc(2026, 12, 13, 10),
        todayLearningDay: today,
        rootMastery: const MasteryBreakdown(
          totalCount: 1,
          learningCount: 0,
          reviewingCount: 0,
          stableCount: 1,
          leechCount: 0,
        ),
        wordMastery: MasteryBreakdown.empty,
        retention: const RetentionSummary(
          crossDayReviewCount: 0,
          crossDayRecalledCount: 0,
          targetRetention: 0.90,
        ),
        totalReviewCount: 3,
        todayReviewCount: 1,
        recent30Days: [
          for (var i = 0; i < 29; i++)
            DailyStudyActivity(
              learningDay: '2026-11-${(i + 1).toString().padLeft(2, '0')}',
              reviewCount: 0,
              recalledCount: 0,
              againCount: 0,
            ),
          DailyStudyActivity(
            learningDay: today,
            reviewCount: 1,
            recalledCount: 1,
            againCount: 0,
          ),
        ],
        leechItems: const [],
      ),
    );
  }
}

void main() {
  testWidgets('Tab 0 首页进入学习统计页，零复习记录展示诚实空态', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await _seedCatalog(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: CatalogHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('学习统计与难点词回顾  ›'), 250);
    await tester.ensureVisible(find.text('学习统计与难点词回顾  ›'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('学习统计与难点词回顾  ›'));
    await tester.pumpAndSettle();

    expect(find.text('学习统计'), findsOneWidget);
    expect(find.text('已学 0 / 1'), findsOneWidget);
    expect(find.text('已学 0 / 3'), findsOneWidget);
    expect(find.text('近 30 天学习 0 天 · 今日复习 0 次 · 累计 0 次'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('暂无跨天复习样本 · 完成次日及以后的复习后将自动统计真实保留率'),
      250,
    );
    expect(
      find.text('暂无跨天复习样本 · 完成次日及以后的复习后将自动统计真实保留率'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('当前没有需要特别回看的难点词，继续保持温和节奏即可。'),
      250,
    );
    expect(
      find.text('当前没有需要特别回看的难点词，继续保持温和节奏即可。'),
      findsOneWidget,
    );
  });

  testWidgets('真实多阶段统计、跨天保留率过滤、难点词直达词根锚点与单词详情', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await _seedCatalog(db);

    // 1 root stable (stability >= 21.0)
    await _insertLearningState(
      db,
      contentType: ContentType.root,
      contentId: 'root.dict',
      stage: 'learned',
      fsrsState: 'review',
      stability: 25.0,
      reps: 5,
    );
    // 1 word learning + leech + verified anchor root
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'word.contradict',
      stage: 'learning',
      fsrsState: 'relearning',
      stability: 1.2,
      reps: 9,
      lapses: 4,
      isLeech: true,
    );
    // 1 word reviewing + leech + NO root anchor
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'word.orphan',
      stage: 'learned',
      fsrsState: 'review',
      stability: 8.5,
      reps: 6,
      lapses: 3,
      isLeech: true,
    );
    // 1 word stable
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'word.predict',
      stage: 'learned',
      fsrsState: 'review',
      stability: 22.0,
      reps: 7,
    );

    final today = _todayLearningDay();
    final now = DateTime.now().toUtc();
    // 2 cross-day reviews: 1 good, 1 again -> 50% observed retention.
    await _insertReviewLog(
      db,
      id: 'log-cross-1',
      contentType: ContentType.word,
      contentId: 'word.predict',
      rating: 'good',
      learningDay: today,
      elapsedDays: 3,
      reviewedAt: now,
    );
    await _insertReviewLog(
      db,
      id: 'log-cross-2',
      contentType: ContentType.word,
      contentId: 'word.contradict',
      rating: 'again',
      learningDay: today,
      elapsedDays: 2,
      reviewedAt: now,
    );
    // 1 same-day review (elapsedDays = 0): included in activity counts,
    // excluded from cross-day retention.
    await _insertReviewLog(
      db,
      id: 'log-same-day',
      contentType: ContentType.word,
      contentId: 'word.orphan',
      rating: 'good',
      learningDay: today,
      elapsedDays: 0,
      reviewedAt: now,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: ReviewStatsPage()),
      ),
    );
    await tester.pumpAndSettle();

    // Mastery breakdown assertions
    expect(find.text('已学 1 / 1'), findsOneWidget);
    expect(find.text('初学中 0 · 巩固中 0 · 已稳定 1 · 未学 0'), findsOneWidget);
    expect(find.text('已学 3 / 3'), findsOneWidget);
    expect(find.text('初学中 1 · 巩固中 1 · 已稳定 1 · 未学 0'), findsOneWidget);
    expect(find.text('其中难点标注 2 项'), findsOneWidget);

    // Calendar & retention assertions
    await tester.scrollUntilVisible(
      find.text('近 30 天学习 1 天 · 今日复习 3 次 · 累计 3 次'),
      250,
    );
    expect(find.text('近 30 天学习 1 天 · 今日复习 3 次 · 累计 3 次'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('50%'), 250);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('回忆成功 1 / 2 次 · 目标 90%'), findsOneWidget);

    // Tap anchor root button on `contradict` -> opens RootCatalogDetailPage (`dict-`).
    await tester.scrollUntilVisible(find.text('回到词根 dict- 理解'), 250);
    await tester.ensureVisible(find.text('回到词根 dict- 理解'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('回到词根 dict- 理解'));
    await tester.pumpAndSettle();
    expect(find.text('dict-'), findsWidgets);

    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();

    // Tap `orphan` leech row -> opens WordCatalogDetailPage (`orphan`).
    await tester.scrollUntilVisible(find.text('orphan · 单词'), 250);
    await tester.ensureVisible(find.text('orphan · 单词'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('orphan · 单词'));
    await tester.pumpAndSettle();
    expect(find.text('orphan'), findsWidgets);
    expect(find.text('无锚点测试词'), findsWidgets);
  });

  testWidgets('加载失败可重试恢复，且外部 studyDataRevisionProvider 变更自动刷新', (
    tester,
  ) async {
    final flakyRepo = _FlakyReviewStatsRepository();
    late WidgetRef capturedRef;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          getReviewStatsProvider.overrideWithValue(GetReviewStats(flakyRepo)),
        ],
        child: CupertinoApp(
          home: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              return const ReviewStatsPage();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('学习统计暂时无法加载'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(find.text('学习统计暂时无法加载'), findsNothing);
    expect(find.text('已学 1 / 1'), findsOneWidget);
    expect(flakyRepo.calls, 2);

    capturedRef.read(studyDataRevisionProvider.notifier).bump();
    await tester.pumpAndSettle();
    expect(flakyRepo.calls, 3);
  });
}

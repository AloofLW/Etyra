import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/review/application/get_review_stats.dart';
import 'package:etyra/features/review/application/review_use_cases.dart';
import 'package:etyra/features/review/data/drift_review_stats_repository.dart';
import 'package:etyra/features/review/data/drift_study_preferences_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/review/domain/review_stats_models.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter_test/flutter_test.dart';

T _value<T>(Result<T> result) => switch (result) {
  Success(:final value) => value,
  Failure(:final error) => fail(
    'Expected Success<$T>, got Failure(${error.kind}, ${error.messageKey})',
  ),
};

Future<void> _insertRoot(
  AppDatabase db, {
  required String id,
  required String displayForm,
  required String meaning,
  String verificationStatus = 'verified',
}) async {
  await db.customStatement(
    'INSERT INTO roots '
    '(id, lemma, display_form, language, meaning, origin_note, '
    'verification_status, source_refs, created_at, updated_at) '
    "VALUES (?, ?, ?, 'Latin', ?, NULL, ?, '[]', 1700000000000, 1700000000000)",
    [
      id,
      displayForm.replaceAll('-', ''),
      displayForm,
      meaning,
      verificationStatus,
    ],
  );
}

Future<void> _insertWord(
  AppDatabase db, {
  required String id,
  required String word,
  required String definition,
  String? translation,
}) async {
  await db.customStatement(
    'INSERT INTO words '
    '(id, word, normalized_word, part_of_speech, definition, translation, '
    'pronunciation_ref, source_refs) '
    "VALUES (?, ?, ?, 'v.', ?, ?, NULL, '[]')",
    [id, word, word.toLowerCase(), definition, translation],
  );
}

Future<void> _insertWordRootLink(
  AppDatabase db, {
  required String wordId,
  required String rootId,
  double? confidence,
}) async {
  await db.customStatement(
    'INSERT INTO word_components '
    '(word_id, component_type, component_id, role, confidence, source_refs) '
    "VALUES (?, 'root', ?, 'root', ?, '[]')",
    [wordId, rootId, confidence],
  );
}

Future<void> _insertLearningState(
  AppDatabase db, {
  required ContentType contentType,
  required String contentId,
  required String stage,
  String? fsrsState,
  double? stability,
  int reps = 0,
  int lapses = 0,
  bool isLeech = false,
  DateTime? lastStudiedAt,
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
      lastStudiedAt?.toUtc().millisecondsSinceEpoch,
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
      (reviewedAt ?? DateTime.utc(2026, 12, 12, 10, 0)).millisecondsSinceEpoch,
      learningDay,
      elapsedDays,
    ],
  );
}

Future<List<Map<String, Object?>>> _snapshot(
  AppDatabase db,
  String sql,
) async => (await db.customSelect(sql).get()).map((r) => r.data).toList();

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('empty DB and zero-review catalog return honest empty stats with 30 zero days and null retention', () async {
    final nowUtc = DateTime.utc(2026, 12, 12, 10, 0);
    final repo = DriftReviewStatsRepository(
      db,
      clock: () => nowUtc,
      localUtcOffset: Duration.zero,
    );
    final getStats = GetReviewStats(repo);

    final emptySnap = _value(await getStats(now: nowUtc));
    expect(emptySnap.generatedAt, nowUtc);
    expect(emptySnap.todayLearningDay, '2026-12-12');
    expect(emptySnap.rootMastery, MasteryBreakdown.empty);
    expect(emptySnap.wordMastery, MasteryBreakdown.empty);
    expect(emptySnap.totalReviewCount, 0);
    expect(emptySnap.todayReviewCount, 0);
    expect(emptySnap.activeDaysLast30, 0);
    expect(emptySnap.recent30Days.length, 30);
    expect(emptySnap.recent30Days.first.learningDay, '2026-11-13');
    expect(emptySnap.recent30Days.last.learningDay, '2026-12-12');
    expect(
      emptySnap.recent30Days.every(
        (d) => d.reviewCount == 0 && d.recalledCount == 0 && d.againCount == 0,
      ),
      isTrue,
    );
    expect(emptySnap.retention.crossDayReviewCount, 0);
    expect(emptySnap.retention.crossDayRecalledCount, 0);
    expect(emptySnap.retention.observedRetention, isNull);
    expect(
      emptySnap.retention.targetRetention,
      StudyPreferences.defaultDesiredRetention,
    );
    expect(emptySnap.leechItems, isEmpty);

    // Add catalog items with zero learning_states -> all unstudied.
    await _insertRoot(
      db,
      id: 'root.port',
      displayForm: 'port-',
      meaning: 'carry',
    );
    await _insertWord(
      db,
      id: 'word.export',
      word: 'export',
      definition: 'send out',
      translation: '出口',
    );
    final seededSnap = _value(await getStats(now: nowUtc));
    expect(seededSnap.rootMastery.totalCount, 1);
    expect(seededSnap.rootMastery.studiedCount, 0);
    expect(seededSnap.rootMastery.unstudiedCount, 1);
    expect(seededSnap.wordMastery.totalCount, 1);
    expect(seededSnap.wordMastery.studiedCount, 0);
    expect(seededSnap.wordMastery.unstudiedCount, 1);
  });

  test('mastery breakdown classifies unseen, v1, FSRS stages mutually exclusively and ignores orphaned learning_states', () async {
    // 4 roots: unseen, v1 learning, v1 learned, FSRS stable (>= 21.0)
    await _insertRoot(db, id: 'r1', displayForm: 'r1-', meaning: 'm1');
    await _insertRoot(db, id: 'r2', displayForm: 'r2-', meaning: 'm2');
    await _insertRoot(db, id: 'r3', displayForm: 'r3-', meaning: 'm3');
    await _insertRoot(db, id: 'r4', displayForm: 'r4-', meaning: 'm4');

    await _insertLearningState(
      db,
      contentType: ContentType.root,
      contentId: 'r2',
      stage: 'learning',
      reps: 1,
    );
    await _insertLearningState(
      db,
      contentType: ContentType.root,
      contentId: 'r3',
      stage: 'learned',
      reps: 2,
    );
    await _insertLearningState(
      db,
      contentType: ContentType.root,
      contentId: 'r4',
      stage: 'learned',
      fsrsState: 'review',
      stability: 21.0,
      reps: 5,
    );
    // Orphan root state (not in `roots`) must be ignored!
    await _insertLearningState(
      db,
      contentType: ContentType.root,
      contentId: 'r-orphan',
      stage: 'learned',
      fsrsState: 'review',
      stability: 30.0,
      reps: 6,
      lapses: 5,
      isLeech: true,
    );

    // 8 words covering every single mastery branch + unseen stage='new'.
    for (var i = 1; i <= 8; i++) {
      await _insertWord(
        db,
        id: 'w$i',
        word: 'word$i',
        definition: 'def$i',
        translation: '词$i',
      );
    }
    // w1: no learning_state -> unstudied
    // w2: v1 stage='new', fsrs_state=NULL -> unstudied
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'w2',
      stage: 'new',
    );
    // w3: FSRS learning -> learningCount
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'w3',
      stage: 'learning',
      fsrsState: 'learning',
      stability: 1.5,
      reps: 1,
    );
    // w4: FSRS relearning + leech -> learningCount + leechCount
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'w4',
      stage: 'learning',
      fsrsState: 'relearning',
      stability: 0.8,
      reps: 6,
      lapses: 4,
      isLeech: true,
    );
    // w5: FSRS review with stability < 21.0 -> reviewingCount
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'w5',
      stage: 'learned',
      fsrsState: 'review',
      stability: 20.99,
      reps: 4,
    );
    // w6: FSRS review with stability == null -> reviewingCount
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'w6',
      stage: 'learned',
      fsrsState: 'review',
      stability: null,
      reps: 3,
    );
    // w7: v1 learned (fsrs_state == null) -> reviewingCount
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'w7',
      stage: 'learned',
      reps: 2,
    );
    // w8: FSRS review with stability >= 21.0 + leech -> stableCount + leechCount
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'w8',
      stage: 'learned',
      fsrsState: 'review',
      stability: 35.0,
      reps: 10,
      lapses: 4,
      isLeech: true,
    );
    // Orphan word state (not in `words`) must NOT inflate counts or leech list!
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'w-orphan',
      stage: 'learned',
      fsrsState: 'review',
      stability: 40.0,
      reps: 8,
      lapses: 7,
      isLeech: true,
    );

    final snap = _value(
      await GetReviewStats(
        DriftReviewStatsRepository(db, localUtcOffset: Duration.zero),
      )(now: DateTime.utc(2026, 12, 12, 10, 0)),
    );

    expect(
      snap.rootMastery,
      const MasteryBreakdown(
        totalCount: 4,
        learningCount: 1,
        reviewingCount: 1,
        stableCount: 1,
        leechCount: 0,
      ),
    );
    expect(snap.rootMastery.studiedCount, 3);
    expect(snap.rootMastery.unstudiedCount, 1);

    expect(
      snap.wordMastery,
      const MasteryBreakdown(
        totalCount: 8,
        learningCount: 2,
        reviewingCount: 3,
        stableCount: 1,
        leechCount: 2,
      ),
    );
    expect(snap.wordMastery.studiedCount, 6);
    expect(snap.wordMastery.unstudiedCount, 2);
    expect(snap.leechItems.map((i) => i.contentId).toSet(), {'w4', 'w8'});
  });

  test('respects 04:00 day boundary, custom dayBoundaryHour, and 30-day window boundaries', () async {
    await _insertWord(
      db,
      id: 'w1',
      word: 'act',
      definition: 'do',
      translation: '行动',
    );

    // At 2026-12-12 03:30 (before default 04:00 boundary), todayLearningDay
    // is 2026-12-11, and the 30-day window is 2026-11-12 .. 2026-12-11.
    await _insertReviewLog(
      db,
      id: 'log-outside-31st',
      contentType: ContentType.word,
      contentId: 'w1',
      rating: 'again',
      learningDay: '2026-11-11', // 31st day back -> outside 30-day window
      elapsedDays: 5,
    );
    await _insertReviewLog(
      db,
      id: 'log-first-in-window',
      contentType: ContentType.word,
      contentId: 'w1',
      rating: 'good',
      learningDay: '2026-11-12', // 30th day back -> inside window
      elapsedDays: 3,
    );
    await _insertReviewLog(
      db,
      id: 'log-today-1',
      contentType: ContentType.word,
      contentId: 'w1',
      rating: 'good',
      learningDay: '2026-12-11',
      elapsedDays: 4,
    );
    await _insertReviewLog(
      db,
      id: 'log-today-2',
      contentType: ContentType.word,
      contentId: 'w1',
      rating: 'again',
      learningDay: '2026-12-11',
      elapsedDays: 0, // Same-day log
    );

    final repo = DriftReviewStatsRepository(db, localUtcOffset: Duration.zero);
    final snap0330 = _value(
      await GetReviewStats(repo)(now: DateTime.utc(2026, 12, 12, 3, 30)),
    );

    expect(snap0330.todayLearningDay, '2026-12-11');
    expect(snap0330.recent30Days.length, 30);
    expect(snap0330.recent30Days.first.learningDay, '2026-11-12');
    expect(snap0330.recent30Days.last.learningDay, '2026-12-11');
    expect(snap0330.totalReviewCount, 4); // Includes 31st-day log!
    expect(snap0330.todayReviewCount, 2);
    expect(snap0330.activeDaysLast30, 2);
    expect(
      snap0330.recent30Days.first,
      const DailyStudyActivity(
        learningDay: '2026-11-12',
        reviewCount: 1,
        recalledCount: 1,
        againCount: 0,
      ),
    );
    expect(
      snap0330.recent30Days.last,
      const DailyStudyActivity(
        learningDay: '2026-12-11',
        reviewCount: 2,
        recalledCount: 1,
        againCount: 1,
      ),
    );
    // 31st-day cross-day 'again' is excluded from 30-day retention!
    expect(snap0330.retention.crossDayReviewCount, 2);
    expect(snap0330.retention.crossDayRecalledCount, 2);
    expect(snap0330.retention.observedRetention, closeTo(1.0, 1e-9));

    // Custom learningDayStartHour = 6 shifts 05:30 to previous day too.
    _value(
      await UpdateStudyPreferences(DriftStudyPreferencesRepository(db))(
        StudyPreferences.defaults.copyWith(learningDayStartHour: 6),
      ),
    );
    final snap0530 = _value(
      await GetReviewStats(repo)(now: DateTime.utc(2026, 12, 12, 5, 30)),
    );
    expect(snap0530.todayLearningDay, '2026-12-11');
    final snap0600 = _value(
      await GetReviewStats(repo)(now: DateTime.utc(2026, 12, 12, 6, 0)),
    );
    expect(snap0600.todayLearningDay, '2026-12-12');
  });

  test('observedRetention counts only cross-day reviews (elapsed_days > 0) and ignores same-day steps', () async {
    await _insertWord(
      db,
      id: 'w1',
      word: 'react',
      definition: 'respond',
      translation: '反应',
    );
    _value(
      await UpdateStudyPreferences(DriftStudyPreferencesRepository(db))(
        StudyPreferences.defaults.copyWith(desiredRetention: 0.88),
      ),
    );

    // Only same-day (elapsed_days == 0) logs -> observedRetention must be null!
    await _insertReviewLog(
      db,
      id: 'same-1',
      contentType: ContentType.word,
      contentId: 'w1',
      rating: 'again',
      learningDay: '2026-12-12',
      elapsedDays: 0,
    );
    await _insertReviewLog(
      db,
      id: 'same-2',
      contentType: ContentType.word,
      contentId: 'w1',
      rating: 'good',
      learningDay: '2026-12-12',
      elapsedDays: 0,
    );

    final repo = DriftReviewStatsRepository(db, localUtcOffset: Duration.zero);
    final onlySameDay = _value(
      await GetReviewStats(repo)(now: DateTime.utc(2026, 12, 12, 12, 0)),
    );
    expect(onlySameDay.totalReviewCount, 2);
    expect(onlySameDay.todayReviewCount, 2);
    expect(onlySameDay.retention.crossDayReviewCount, 0);
    expect(onlySameDay.retention.observedRetention, isNull);
    expect(onlySameDay.retention.targetRetention, closeTo(0.88, 1e-9));

    // Add 4 cross-day reviews: good, hard, easy, again -> 3 / 4 = 0.75.
    await _insertReviewLog(
      db,
      id: 'cd-1',
      contentType: ContentType.word,
      contentId: 'w1',
      rating: 'good',
      learningDay: '2026-12-10',
      elapsedDays: 2,
    );
    await _insertReviewLog(
      db,
      id: 'cd-2',
      contentType: ContentType.word,
      contentId: 'w1',
      rating: 'hard',
      learningDay: '2026-12-11',
      elapsedDays: 1,
    );
    await _insertReviewLog(
      db,
      id: 'cd-3',
      contentType: ContentType.word,
      contentId: 'w1',
      rating: 'easy',
      learningDay: '2026-12-12',
      elapsedDays: 3,
    );
    await _insertReviewLog(
      db,
      id: 'cd-4',
      contentType: ContentType.word,
      contentId: 'w1',
      rating: 'again',
      learningDay: '2026-12-12',
      elapsedDays: 5,
    );

    final withCrossDay = _value(
      await GetReviewStats(repo)(now: DateTime.utc(2026, 12, 12, 12, 0)),
    );
    expect(withCrossDay.totalReviewCount, 6);
    expect(withCrossDay.retention.crossDayReviewCount, 4);
    expect(withCrossDay.retention.crossDayRecalledCount, 3);
    expect(withCrossDay.retention.observedRetention, closeTo(0.75, 1e-9));
  });

  test('leechItems sorts deterministically, resolves verified primary root anchors, handles root leeches, and never fabricates roots', () async {
    await _insertRoot(
      db,
      id: 'root.port',
      displayForm: 'port-',
      meaning: 'carry',
    );
    await _insertRoot(
      db,
      id: 'root.trans',
      displayForm: 'trans-',
      meaning: 'across',
    );
    await _insertRoot(
      db,
      id: 'root.unverified',
      displayForm: 'unv-',
      meaning: 'unverified meaning',
      verificationStatus: 'unverified',
    );

    await _insertWord(
      db,
      id: 'word.transport',
      word: 'transport',
      definition: 'carry across',
      translation: '运输',
    );
    await _insertWord(
      db,
      id: 'word.solo',
      word: 'solo',
      definition: 'alone definition fallback',
      translation: '   ', // blank translation falls back to definition
    );
    await _insertWord(
      db,
      id: 'word.unverified-link',
      word: 'mystery',
      definition: 'unknown origin',
      translation: '谜团',
    );

    // word.transport has two verified roots: root.port (0.95) beats root.trans (0.70).
    await _insertWordRootLink(
      db,
      wordId: 'word.transport',
      rootId: 'root.trans',
      confidence: 0.70,
    );
    await _insertWordRootLink(
      db,
      wordId: 'word.transport',
      rootId: 'root.port',
      confidence: 0.95,
    );
    // word.unverified-link only links to an unverified root -> must remain null!
    await _insertWordRootLink(
      db,
      wordId: 'word.unverified-link',
      rootId: 'root.unverified',
      confidence: 0.99,
    );

    final t1 = DateTime.utc(2026, 12, 10, 9, 0);
    final t2 = DateTime.utc(2026, 12, 11, 9, 0);

    // Highest lapses (6) -> #1
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'word.transport',
      stage: 'learning',
      fsrsState: 'relearning',
      stability: 1.2,
      reps: 12,
      lapses: 6,
      isLeech: true,
      lastStudiedAt: t1,
    );
    // Same lapses (4), newer lastStudiedAt (t2) -> #2
    await _insertLearningState(
      db,
      contentType: ContentType.root,
      contentId: 'root.port',
      stage: 'learning',
      fsrsState: 'relearning',
      stability: 1.0,
      reps: 8,
      lapses: 4,
      isLeech: true,
      lastStudiedAt: t2,
    );
    // Same lapses (4), older lastStudiedAt (t1), id 'word.solo' < 'word.unverified-link' -> #3
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'word.solo',
      stage: 'learning',
      fsrsState: 'relearning',
      stability: 0.9,
      reps: 7,
      lapses: 4,
      isLeech: true,
      lastStudiedAt: t1,
    );
    // Same lapses (4), same lastStudiedAt (t1), id 'word.unverified-link' -> #4
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'word.unverified-link',
      stage: 'learning',
      fsrsState: 'relearning',
      stability: 0.9,
      reps: 7,
      lapses: 4,
      isLeech: true,
      lastStudiedAt: t1,
    );

    final snap = _value(
      await GetReviewStats(
        DriftReviewStatsRepository(db, localUtcOffset: Duration.zero),
      )(now: DateTime.utc(2026, 12, 12, 10, 0)),
    );

    expect(snap.leechItems.map((e) => e.contentId).toList(), [
      'word.transport',
      'root.port',
      'word.solo',
      'word.unverified-link',
    ]);

    final first = snap.leechItems[0];
    expect(first.contentType, ContentType.word);
    expect(first.displayText, 'transport');
    expect(first.meaning, '运输');
    expect(first.hasAnchorRoot, isTrue);
    expect(first.anchorRootId, 'root.port');
    expect(first.anchorRootDisplayForm, 'port-');
    expect(first.anchorRootMeaning, 'carry');
    expect(first.lastStudiedAt, t1);

    final second = snap.leechItems[1];
    expect(second.contentType, ContentType.root);
    expect(second.displayText, 'port-');
    expect(second.meaning, 'carry');
    expect(second.hasAnchorRoot, isFalse);
    expect(second.anchorRootId, isNull);

    final third = snap.leechItems[2];
    expect(third.meaning, 'alone definition fallback');
    expect(third.hasAnchorRoot, isFalse);
    expect(third.anchorRootId, isNull);

    final fourth = snap.leechItems[3];
    expect(fourth.hasAnchorRoot, isFalse);
    expect(fourth.anchorRootId, isNull);
    expect(fourth.anchorRootDisplayForm, isNull);
    expect(fourth.anchorRootMeaning, isNull);
  });

  test('getReviewStats is strictly read-only and leaves every table completely unchanged', () async {
    await _insertRoot(db, id: 'root.act', displayForm: 'act-', meaning: 'do');
    await _insertWord(
      db,
      id: 'word.action',
      word: 'action',
      definition: 'deed',
      translation: '行动',
    );
    await _insertWordRootLink(
      db,
      wordId: 'word.action',
      rootId: 'root.act',
      confidence: 0.9,
    );
    await _insertLearningState(
      db,
      contentType: ContentType.word,
      contentId: 'word.action',
      stage: 'learned',
      fsrsState: 'review',
      stability: 14.0,
      reps: 4,
      lapses: 4,
      isLeech: true,
      lastStudiedAt: DateTime.utc(2026, 12, 11, 10, 0),
    );
    await _insertReviewLog(
      db,
      id: 'rlog-1',
      contentType: ContentType.word,
      contentId: 'word.action',
      rating: 'good',
      learningDay: '2026-12-11',
      elapsedDays: 3,
    );

    const tables = [
      'roots',
      'affixes',
      'words',
      'word_components',
      'examples',
      'seed_imports',
      'learning_states',
      'study_sessions',
      'study_session_items',
      'study_logs',
      'review_logs',
      'fsrs_parameter_profiles',
      'study_preferences',
    ];

    final before = <String, List<Map<String, Object?>>>{
      for (final table in tables)
        table: await _snapshot(db, 'SELECT * FROM $table'),
    };

    final snap = _value(
      await GetReviewStats(
        DriftReviewStatsRepository(db, localUtcOffset: Duration.zero),
      )(now: DateTime.utc(2026, 12, 12, 10, 0)),
    );
    expect(snap.wordMastery.totalCount, 1);
    expect(snap.leechItems.length, 1);

    for (final table in tables) {
      expect(
        await _snapshot(db, 'SELECT * FROM $table'),
        equals(before[table]),
        reason: '$table must remain unmodified after getReviewStats',
      );
    }
  });
}

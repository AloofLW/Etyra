import 'package:drift/drift.dart';

import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import '../domain/review_models.dart';
import '../domain/review_stats_models.dart';
import '../domain/review_stats_repository.dart';
import 'drift_study_preferences_repository.dart';

/// Read-only SQLite aggregation engine for review statistics and leech review
/// items (ET-11 / ADR-036).
///
/// Guarantees:
/// - Strictly read-only (zero writes to any table).
/// - Uses `LEFT JOIN` / `INNER JOIN` against `roots` and `words` so orphaned
///   `learning_states` from backup restores never distort catalog totals or
///   leech lists.
/// - Respects `StudyPreferences.learningDayStartHour` (default 04:00) for the
///   30-day rolling calendar and `todayLearningDay`.
/// - Computes `RetentionSummary` exclusively over cross-day (`elapsed_days > 0`)
///   reviews in the 30-day window (`observedRetention == null` when none exist).
/// - Resolves word leech root anchors strictly from verified `word_components`
///   linked to `roots.verification_status = 'verified'`; never fabricates roots.
final class DriftReviewStatsRepository implements ReviewStatsRepository {
  DriftReviewStatsRepository(
    this.database, {
    DateTime Function()? clock,
    this.localUtcOffset,
  }) : _clock = clock ?? DateTime.now;

  static const _windowDays = 30;
  static const _stableStabilityThreshold = 21.0;
  static const _maxInClauseBatchSize = 500;

  final GeneratedDatabase database;
  final DateTime Function() _clock;
  final Duration? localUtcOffset;

  @override
  Future<Result<ReviewStatsSnapshot>> getReviewStats({DateTime? now}) async {
    try {
      final effectiveNow = now ?? _clock();
      final effectiveNowUtc = effectiveNow.toUtc();
      final offset = localUtcOffset ?? effectiveNow.timeZoneOffset;

      // 1. Read allowlisted study preferences (read-only).
      final prefRows = await database
          .customSelect('SELECT key, value, value_type FROM study_preferences')
          .get();
      final prefsResult = DriftStudyPreferencesRepository.parseRows(prefRows);
      final StudyPreferences prefs;
      switch (prefsResult) {
        case Success(:final value):
          prefs = value;
        case Failure(:final error):
          return Failure(error);
      }

      final todayLearningDay = computeLearningDay(
        effectiveNowUtc,
        localUtcOffset: offset,
        learningDayStartHour: prefs.learningDayStartHour,
      );
      final calendarDays = _buildRollingWindowDays(
        todayLearningDay,
        _windowDays,
      );
      final windowStartDay = calendarDays.first;
      final windowEndDay = calendarDays.last;

      // 2. Aggregate mutually exclusive mastery breakdowns (existing catalog only).
      final rootMastery = await _queryMasteryBreakdown(
        contentTable: 'roots',
        contentType: ContentType.root.name,
      );
      final wordMastery = await _queryMasteryBreakdown(
        contentTable: 'words',
        contentType: ContentType.word.name,
      );

      // 3. Aggregate review_logs: all-time total, 30-day calendar, cross-day retention.
      final totalReviewRow = await database
          .customSelect('SELECT COUNT(*) AS total_count FROM review_logs')
          .getSingle();
      final totalReviewCount = totalReviewRow.read<int>('total_count');

      final dailyRows = await database
          .customSelect(
            'SELECT learning_day, '
            'COUNT(*) AS review_count, '
            "COALESCE(SUM(CASE WHEN rating != 'again' THEN 1 ELSE 0 END), 0) AS recalled_count, "
            "COALESCE(SUM(CASE WHEN rating = 'again' THEN 1 ELSE 0 END), 0) AS again_count "
            'FROM review_logs '
            'WHERE learning_day >= ? AND learning_day <= ? '
            'GROUP BY learning_day',
            variables: [
              Variable<String>(windowStartDay),
              Variable<String>(windowEndDay),
            ],
          )
          .get();

      final dailyByKey = <String, DailyStudyActivity>{
        for (final row in dailyRows)
          row.read<String>('learning_day'): DailyStudyActivity(
            learningDay: row.read<String>('learning_day'),
            reviewCount: row.read<int>('review_count'),
            recalledCount: row.read<int>('recalled_count'),
            againCount: row.read<int>('again_count'),
          ),
      };
      final recent30Days = [
        for (final day in calendarDays)
          dailyByKey[day] ??
              DailyStudyActivity(
                learningDay: day,
                reviewCount: 0,
                recalledCount: 0,
                againCount: 0,
              ),
      ];
      final todayReviewCount = dailyByKey[todayLearningDay]?.reviewCount ?? 0;

      final retentionRow = await database
          .customSelect(
            'SELECT COUNT(*) AS cross_day_count, '
            "COALESCE(SUM(CASE WHEN rating != 'again' THEN 1 ELSE 0 END), 0) AS cross_day_recalled_count "
            'FROM review_logs '
            'WHERE learning_day >= ? AND learning_day <= ? '
            'AND elapsed_days > 0',
            variables: [
              Variable<String>(windowStartDay),
              Variable<String>(windowEndDay),
            ],
          )
          .getSingle();
      final retention = RetentionSummary(
        crossDayReviewCount: retentionRow.read<int>('cross_day_count'),
        crossDayRecalledCount: retentionRow.read<int>(
          'cross_day_recalled_count',
        ),
        targetRetention: prefs.desiredRetention,
      );

      // 4. Aggregate leech items (roots + words) with verified root anchors.
      final leechItems = await _queryLeechItems();

      return Success(
        ReviewStatsSnapshot(
          generatedAt: effectiveNowUtc,
          todayLearningDay: todayLearningDay,
          rootMastery: rootMastery,
          wordMastery: wordMastery,
          retention: retention,
          totalReviewCount: totalReviewCount,
          todayReviewCount: todayReviewCount,
          recent30Days: recent30Days,
          leechItems: leechItems,
        ),
      );
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.read_failed'),
      );
    }
  }

  Future<MasteryBreakdown> _queryMasteryBreakdown({
    required String contentTable,
    required String contentType,
  }) async {
    final row = await database
        .customSelect(
          'SELECT '
          'COUNT(*) AS total_count, '
          'COALESCE(SUM(CASE '
          "  WHEN ls.fsrs_state = 'review' AND ls.stability IS NOT NULL AND ls.stability >= ? THEN 1 "
          '  ELSE 0 '
          'END), 0) AS stable_count, '
          'COALESCE(SUM(CASE '
          "  WHEN (ls.fsrs_state = 'review' AND (ls.stability IS NULL OR ls.stability < ?)) "
          "    OR (ls.fsrs_state IS NULL AND ls.stage = 'learned') THEN 1 "
          '  ELSE 0 '
          'END), 0) AS reviewing_count, '
          'COALESCE(SUM(CASE '
          "  WHEN ls.fsrs_state IN ('learning', 'relearning') "
          "    OR (ls.fsrs_state IS NULL AND ls.stage = 'learning') THEN 1 "
          '  ELSE 0 '
          'END), 0) AS learning_count, '
          'COALESCE(SUM(CASE WHEN ls.is_leech = 1 THEN 1 ELSE 0 END), 0) AS leech_count '
          'FROM $contentTable c '
          'LEFT JOIN learning_states ls '
          '  ON ls.content_type = ? AND ls.content_id = c.id',
          variables: [
            const Variable<double>(_stableStabilityThreshold),
            const Variable<double>(_stableStabilityThreshold),
            Variable<String>(contentType),
          ],
        )
        .getSingle();

    return MasteryBreakdown(
      totalCount: row.read<int>('total_count'),
      learningCount: row.read<int>('learning_count'),
      reviewingCount: row.read<int>('reviewing_count'),
      stableCount: row.read<int>('stable_count'),
      leechCount: row.read<int>('leech_count'),
    );
  }

  Future<List<LeechReviewItem>> _queryLeechItems() async {
    final rootRows = await database
        .customSelect(
          'SELECT r.id AS content_id, r.display_form AS display_text, '
          'r.meaning AS meaning, ls.lapses AS lapses, ls.reps AS reps, '
          'ls.last_studied_at AS last_studied_at '
          'FROM learning_states ls '
          'INNER JOIN roots r ON r.id = ls.content_id '
          "WHERE ls.content_type = 'root' AND ls.is_leech = 1",
        )
        .get();

    final wordRows = await database
        .customSelect(
          'SELECT w.id AS content_id, w.word AS display_text, '
          'w.translation AS translation, w.definition AS definition, '
          'ls.lapses AS lapses, ls.reps AS reps, '
          'ls.last_studied_at AS last_studied_at '
          'FROM learning_states ls '
          'INNER JOIN words w ON w.id = ls.content_id '
          "WHERE ls.content_type = 'word' AND ls.is_leech = 1",
        )
        .get();

    final wordIds = [for (final r in wordRows) r.read<String>('content_id')];
    final anchorsByWordId = await _queryVerifiedPrimaryRootAnchors(wordIds);

    final items = <LeechReviewItem>[
      for (final row in rootRows)
        LeechReviewItem(
          contentType: ContentType.root,
          contentId: row.read<String>('content_id'),
          displayText: row.read<String>('display_text'),
          meaning: row.read<String>('meaning'),
          lapses: row.read<int>('lapses'),
          reps: row.read<int>('reps'),
          lastStudiedAt: _utcFromNullableMs(
            row.readNullable<int>('last_studied_at'),
          ),
        ),
      for (final row in wordRows)
        () {
          final wordId = row.read<String>('content_id');
          final anchor = anchorsByWordId[wordId];
          final translation = row.readNullable<String>('translation')?.trim();
          final meaning = (translation != null && translation.isNotEmpty)
              ? translation
              : row.read<String>('definition');
          return LeechReviewItem(
            contentType: ContentType.word,
            contentId: wordId,
            displayText: row.read<String>('display_text'),
            meaning: meaning,
            lapses: row.read<int>('lapses'),
            reps: row.read<int>('reps'),
            lastStudiedAt: _utcFromNullableMs(
              row.readNullable<int>('last_studied_at'),
            ),
            anchorRootId: anchor?.rootId,
            anchorRootDisplayForm: anchor?.displayForm,
            anchorRootMeaning: anchor?.meaning,
          );
        }(),
    ];

    items.sort((a, b) {
      final byLapses = b.lapses.compareTo(a.lapses);
      if (byLapses != 0) return byLapses;
      final aMs = a.lastStudiedAt?.millisecondsSinceEpoch;
      final bMs = b.lastStudiedAt?.millisecondsSinceEpoch;
      if (aMs != bMs) {
        if (aMs == null) return 1;
        if (bMs == null) return -1;
        return bMs.compareTo(aMs);
      }
      final byId = a.contentId.compareTo(b.contentId);
      if (byId != 0) return byId;
      return a.contentType.name.compareTo(b.contentType.name);
    });
    return items;
  }

  Future<Map<String, _VerifiedRootAnchor>> _queryVerifiedPrimaryRootAnchors(
    List<String> wordIds,
  ) async {
    if (wordIds.isEmpty) return const {};

    final anchors = <String, _VerifiedRootAnchor>{};
    for (
      var start = 0;
      start < wordIds.length;
      start += _maxInClauseBatchSize
    ) {
      final end = (start + _maxInClauseBatchSize) > wordIds.length
          ? wordIds.length
          : start + _maxInClauseBatchSize;
      final batch = wordIds.sublist(start, end);
      final placeholders = List.filled(batch.length, '?').join(', ');

      final rows = await database
          .customSelect(
            'SELECT wc.word_id AS word_id, wc.component_id AS root_id, '
            'r.display_form AS root_display_form, r.meaning AS root_meaning '
            'FROM word_components wc '
            'INNER JOIN roots r ON r.id = wc.component_id '
            "WHERE wc.component_type = 'root' "
            "AND r.verification_status = 'verified' "
            'AND wc.word_id IN ($placeholders) '
            'ORDER BY wc.word_id ASC, '
            'CASE WHEN wc.confidence IS NULL THEN 1 ELSE 0 END ASC, '
            'wc.confidence DESC, '
            'wc.component_id ASC',
            variables: [for (final id in batch) Variable<String>(id)],
          )
          .get();

      for (final row in rows) {
        final wordId = row.read<String>('word_id');
        anchors.putIfAbsent(
          wordId,
          () => _VerifiedRootAnchor(
            rootId: row.read<String>('root_id'),
            displayForm: row.read<String>('root_display_form'),
            meaning: row.read<String>('root_meaning'),
          ),
        );
      }
    }
    return anchors;
  }

  static List<String> _buildRollingWindowDays(
    String todayLearningDay,
    int length,
  ) {
    final parts = todayLearningDay.split('-');
    final endDate = DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
    return [
      for (var offset = length - 1; offset >= 0; offset--)
        _formatYmd(endDate.subtract(Duration(days: offset))),
    ];
  }

  static String _formatYmd(DateTime utcDate) {
    final y = utcDate.year.toString().padLeft(4, '0');
    final m = utcDate.month.toString().padLeft(2, '0');
    final d = utcDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? _utcFromNullableMs(int? ms) =>
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
}

final class _VerifiedRootAnchor {
  const _VerifiedRootAnchor({
    required this.rootId,
    required this.displayForm,
    required this.meaning,
  });

  final String rootId;
  final String displayForm;
  final String meaning;
}

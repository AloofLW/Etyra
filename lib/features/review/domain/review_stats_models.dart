import '../../shared/domain/content_types.dart';

/// Mutually exclusive mastery-stage distribution for roots or words currently
/// present in the local vocabulary catalog.
final class MasteryBreakdown {
  const MasteryBreakdown({
    required this.totalCount,
    required this.learningCount,
    required this.reviewingCount,
    required this.stableCount,
    required this.leechCount,
  });

  static const empty = MasteryBreakdown(
    totalCount: 0,
    learningCount: 0,
    reviewingCount: 0,
    stableCount: 0,
    leechCount: 0,
  );

  /// Total items of this type present in the local catalog.
  final int totalCount;

  /// Learning / relearning: `fsrs_state IN ('learning', 'relearning')`, or
  /// v1-only `fsrs_state IS NULL && stage == 'learning'`.
  final int learningCount;

  /// Consolidating review: `fsrs_state == 'review'` with
  /// `stability == null || stability < 21.0`, or v1-only
  /// `fsrs_state IS NULL && stage == 'learned'`.
  final int reviewingCount;

  /// Long-term stable: `fsrs_state == 'review'` with `stability >= 21.0`.
  final int stableCount;

  /// Current leech count (`is_leech == true`), orthogonal to stage buckets.
  final int leechCount;

  int get studiedCount => learningCount + reviewingCount + stableCount;
  int get unstudiedCount => (totalCount - studiedCount).clamp(0, totalCount);

  @override
  bool operator ==(Object other) =>
      other is MasteryBreakdown &&
      other.totalCount == totalCount &&
      other.learningCount == learningCount &&
      other.reviewingCount == reviewingCount &&
      other.stableCount == stableCount &&
      other.leechCount == leechCount;

  @override
  int get hashCode => Object.hash(
    totalCount,
    learningCount,
    reviewingCount,
    stableCount,
    leechCount,
  );
}

/// Review activity counts for a single local learning day (`YYYY-MM-DD`).
final class DailyStudyActivity {
  const DailyStudyActivity({
    required this.learningDay,
    required this.reviewCount,
    required this.recalledCount,
    required this.againCount,
  });

  final String learningDay;
  final int reviewCount;
  final int recalledCount;
  final int againCount;

  @override
  bool operator ==(Object other) =>
      other is DailyStudyActivity &&
      other.learningDay == learningDay &&
      other.reviewCount == reviewCount &&
      other.recalledCount == recalledCount &&
      other.againCount == againCount;

  @override
  int get hashCode =>
      Object.hash(learningDay, reviewCount, recalledCount, againCount);
}

/// Observed cross-day (`elapsed_days > 0`) retention summary over the last 30
/// learning days.
final class RetentionSummary {
  const RetentionSummary({
    required this.crossDayReviewCount,
    required this.crossDayRecalledCount,
    required this.targetRetention,
  });

  final int crossDayReviewCount;
  final int crossDayRecalledCount;
  final double targetRetention;

  /// Returns `null` when there are no cross-day samples (never fabricates
  /// 0% or 100%).
  double? get observedRetention => crossDayReviewCount == 0
      ? null
      : crossDayRecalledCount / crossDayReviewCount;

  @override
  bool operator ==(Object other) =>
      other is RetentionSummary &&
      other.crossDayReviewCount == crossDayReviewCount &&
      other.crossDayRecalledCount == crossDayRecalledCount &&
      other.targetRetention == targetRetention;

  @override
  int get hashCode =>
      Object.hash(crossDayReviewCount, crossDayRecalledCount, targetRetention);
}

/// Leech (`is_leech == true`) entry for targeted review, with an optional
/// verified primary root anchor for word items.
final class LeechReviewItem {
  LeechReviewItem({
    required this.contentType,
    required this.contentId,
    required this.displayText,
    required this.meaning,
    required this.lapses,
    required this.reps,
    DateTime? lastStudiedAt,
    this.anchorRootId,
    this.anchorRootDisplayForm,
    this.anchorRootMeaning,
  }) : lastStudiedAt = lastStudiedAt?.toUtc();

  final ContentType contentType;
  final String contentId;
  final String displayText;
  final String meaning;
  final int lapses;
  final int reps;
  final DateTime? lastStudiedAt;

  /// Non-null only when a verified `word_components(root)` -> `roots` anchor
  /// exists in the local database; never fabricated.
  final String? anchorRootId;
  final String? anchorRootDisplayForm;
  final String? anchorRootMeaning;

  bool get hasAnchorRoot => anchorRootId != null && anchorRootId!.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is LeechReviewItem &&
      other.contentType == contentType &&
      other.contentId == contentId &&
      other.displayText == displayText &&
      other.meaning == meaning &&
      other.lapses == lapses &&
      other.reps == reps &&
      other.lastStudiedAt == lastStudiedAt &&
      other.anchorRootId == anchorRootId &&
      other.anchorRootDisplayForm == anchorRootDisplayForm &&
      other.anchorRootMeaning == anchorRootMeaning;

  @override
  int get hashCode => Object.hash(
    contentType,
    contentId,
    displayText,
    meaning,
    lapses,
    reps,
    lastStudiedAt,
    anchorRootId,
    anchorRootDisplayForm,
    anchorRootMeaning,
  );
}

/// Complete read-only snapshot of review statistics and leech review items.
final class ReviewStatsSnapshot {
  ReviewStatsSnapshot({
    required DateTime generatedAt,
    required this.todayLearningDay,
    required this.rootMastery,
    required this.wordMastery,
    required this.retention,
    required this.totalReviewCount,
    required this.todayReviewCount,
    required Iterable<DailyStudyActivity> recent30Days,
    required Iterable<LeechReviewItem> leechItems,
  }) : generatedAt = generatedAt.toUtc(),
       recent30Days = List.unmodifiable(recent30Days),
       leechItems = List.unmodifiable(leechItems);

  final DateTime generatedAt;
  final String todayLearningDay;
  final MasteryBreakdown rootMastery;
  final MasteryBreakdown wordMastery;
  final RetentionSummary retention;
  final int totalReviewCount;
  final int todayReviewCount;

  /// Fixed 30 consecutive local learning days in ascending order, ending with
  /// [todayLearningDay].
  final List<DailyStudyActivity> recent30Days;

  /// Ordered by `lapses DESC, last_studied_at DESC, content_id ASC`.
  final List<LeechReviewItem> leechItems;

  int get activeDaysLast30 =>
      recent30Days.where((day) => day.reviewCount > 0).length;
}

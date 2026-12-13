import '../../shared/domain/content_types.dart';

enum ReviewRatingMode {
  threeKey('three_key'),
  twoKey('two_key');

  const ReviewRatingMode(this.storageValue);
  final String storageValue;

  static ReviewRatingMode? fromStorage(String raw) {
    for (final mode in values) {
      if (mode.storageValue == raw || mode.name == raw) return mode;
    }
    return null;
  }
}

enum PronunciationAccent {
  enUs('en-US'),
  enGb('en-GB');

  const PronunciationAccent(this.bcp47Tag);
  final String bcp47Tag;

  static PronunciationAccent? fromStorage(String raw) => switch (raw) {
    'en-US' => PronunciationAccent.enUs,
    'en-GB' => PronunciationAccent.enGb,
    _ => null,
  };
}

enum FsrsRating {
  again(1),
  hard(2),
  good(3),
  easy(4);

  const FsrsRating(this.numericValue);
  final int numericValue;
}

enum FsrsMemoryState {
  newCard('new'),
  learning('learning'),
  review('review'),
  relearning('relearning');

  const FsrsMemoryState(this.storageValue);
  final String storageValue;

  static FsrsMemoryState? fromStorage(String raw) {
    for (final value in values) {
      if (value.storageValue == raw || value.name == raw) return value;
    }
    return null;
  }
}

enum PlannedCardReason {
  leechRootAnchorRecall,
  dueReview,
  anchoredNewWord,
  newRootAnchor,
  unanchoredNewWord,
}

final class FsrsEngineInfo {
  const FsrsEngineInfo({
    required this.engineName,
    required this.engineVersion,
    required this.algorithmVersion,
  });

  final String engineName;
  final String engineVersion;
  final String algorithmVersion;

  @override
  bool operator ==(Object other) =>
      other is FsrsEngineInfo &&
      other.engineName == engineName &&
      other.engineVersion == engineVersion &&
      other.algorithmVersion == algorithmVersion;

  @override
  int get hashCode => Object.hash(engineName, engineVersion, algorithmVersion);
}

final class FsrsParameters {
  FsrsParameters({
    required this.profileId,
    required this.paramsVersion,
    required Iterable<double> weights,
    required this.desiredRetention,
    required this.isDefault,
  }) : weights = List.unmodifiable(weights);

  final String profileId;
  final String paramsVersion;
  final List<double> weights;
  final double desiredRetention;
  final bool isDefault;
}

final class FsrsCardState {
  FsrsCardState({
    required this.state,
    this.stability,
    this.difficulty,
    required this.reps,
    required this.lapses,
    this.scheduledDays,
    DateTime? dueAtUtc,
    DateTime? lastReviewAtUtc,
    required this.consecutiveLapses,
    required this.consecutiveGoodAfterLeech,
    required this.isLeech,
    this.buriedUntilDay,
    this.step,
  }) : dueAtUtc = dueAtUtc?.toUtc(),
       lastReviewAtUtc = lastReviewAtUtc?.toUtc();

  final FsrsMemoryState state;
  final double? stability;
  final double? difficulty;
  final int reps;
  final int lapses;
  final int? scheduledDays;
  final DateTime? dueAtUtc;
  final DateTime? lastReviewAtUtc;
  final int consecutiveLapses;
  final int consecutiveGoodAfterLeech;
  final bool isLeech;
  final String? buriedUntilDay;

  /// Internal short-term learning/relearning step index preserved across
  /// restarts for faithful FSRS-6 step progression. Null in `review`/`newCard`.
  final int? step;

  FsrsCardState copyWith({
    FsrsMemoryState? state,
    double? Function()? stability,
    double? Function()? difficulty,
    int? reps,
    int? lapses,
    int? Function()? scheduledDays,
    DateTime? Function()? dueAtUtc,
    DateTime? Function()? lastReviewAtUtc,
    int? consecutiveLapses,
    int? consecutiveGoodAfterLeech,
    bool? isLeech,
    String? Function()? buriedUntilDay,
    int? Function()? step,
  }) => FsrsCardState(
    state: state ?? this.state,
    stability: stability != null ? stability() : this.stability,
    difficulty: difficulty != null ? difficulty() : this.difficulty,
    reps: reps ?? this.reps,
    lapses: lapses ?? this.lapses,
    scheduledDays: scheduledDays != null ? scheduledDays() : this.scheduledDays,
    dueAtUtc: dueAtUtc != null ? dueAtUtc() : this.dueAtUtc,
    lastReviewAtUtc: lastReviewAtUtc != null
        ? lastReviewAtUtc()
        : this.lastReviewAtUtc,
    consecutiveLapses: consecutiveLapses ?? this.consecutiveLapses,
    consecutiveGoodAfterLeech:
        consecutiveGoodAfterLeech ?? this.consecutiveGoodAfterLeech,
    isLeech: isLeech ?? this.isLeech,
    buriedUntilDay: buriedUntilDay != null
        ? buriedUntilDay()
        : this.buriedUntilDay,
    step: step != null ? step() : this.step,
  );

  Map<String, Object?> toJsonMap() => {
    'state': state.storageValue,
    'step': step,
    'stability': stability,
    'difficulty': difficulty,
    'reps': reps,
    'lapses': lapses,
    'scheduledDays': scheduledDays,
    'dueAtUtc': dueAtUtc?.toIso8601String(),
    'lastReviewAtUtc': lastReviewAtUtc?.toIso8601String(),
    'consecutiveLapses': consecutiveLapses,
    'consecutiveGoodAfterLeech': consecutiveGoodAfterLeech,
    'isLeech': isLeech,
    'buriedUntilDay': buriedUntilDay,
  };
}

final class FsrsScheduleOutcome {
  const FsrsScheduleOutcome({
    required this.nextState,
    required this.elapsedDays,
    required this.scheduledDays,
    required this.stateBeforeJson,
    required this.stateAfterJson,
  });

  final FsrsCardState nextState;
  final int elapsedDays;
  final int scheduledDays;
  final String stateBeforeJson;
  final String stateAfterJson;
}

final class FsrsTrainingReview {
  const FsrsTrainingReview({required this.rating, required this.deltaDays});

  final FsrsRating rating;
  final int deltaDays;
}

final class FsrsTrainingItem {
  FsrsTrainingItem({required Iterable<FsrsTrainingReview> reviews})
    : reviews = List.unmodifiable(reviews);

  final List<FsrsTrainingReview> reviews;
}

final class FsrsEvaluationMetrics {
  const FsrsEvaluationMetrics({
    required this.logLoss,
    required this.rmseBins,
    required this.sampleCount,
  });

  final double logLoss;
  final double rmseBins;
  final int sampleCount;
}

final class FsrsOptimizationResult {
  FsrsOptimizationResult({
    required this.engineInfo,
    required Iterable<double> optimizedWeights,
    required this.baselineMetrics,
    required this.optimizedMetrics,
    required this.improvedOverBaseline,
    required this.elapsedMilliseconds,
  }) : optimizedWeights = List.unmodifiable(optimizedWeights);

  final FsrsEngineInfo engineInfo;
  final List<double> optimizedWeights;
  final FsrsEvaluationMetrics baselineMetrics;
  final FsrsEvaluationMetrics optimizedMetrics;
  final bool improvedOverBaseline;
  final int elapsedMilliseconds;
}

final class StudyPreferences {
  const StudyPreferences({
    this.dailyNewLimit = defaultDailyNewLimit,
    this.dailyReviewSoftCap = defaultDailyReviewSoftCap,
    this.desiredRetention = defaultDesiredRetention,
    this.ratingMode = ReviewRatingMode.threeKey,
    this.siblingBuryingEnabled = true,
    this.learningDayStartHour = defaultLearningDayStartHour,
    this.dailyReminderEnabled = defaultDailyReminderEnabled,
    this.dailyReminderHour = defaultDailyReminderHour,
    this.dailyReminderMinute = defaultDailyReminderMinute,
    this.pronunciationAccent = defaultPronunciationAccent,
    this.autoPlayPronunciation = defaultAutoPlayPronunciation,
  });

  static const defaultDailyNewLimit = 15;
  static const minDailyNewLimit = 5;
  static const maxDailyNewLimit = 50;

  static const defaultDailyReviewSoftCap = 100;
  static const minDailyReviewSoftCap = 20;
  static const maxDailyReviewSoftCap = 300;

  static const defaultDesiredRetention = 0.90;
  static const minDesiredRetention = 0.85;
  static const maxDesiredRetention = 0.92;

  static const defaultLearningDayStartHour = 4;
  static const minLearningDayStartHour = 0;
  static const maxLearningDayStartHour = 6;

  static const defaultDailyReminderEnabled = false;
  static const defaultDailyReminderHour = 20;
  static const minDailyReminderHour = 0;
  static const maxDailyReminderHour = 23;
  static const defaultDailyReminderMinute = 0;
  static const minDailyReminderMinute = 0;
  static const maxDailyReminderMinute = 59;

  static const defaultPronunciationAccent = PronunciationAccent.enUs;
  static const defaultAutoPlayPronunciation = false;

  static const defaults = StudyPreferences();

  final int dailyNewLimit;
  final int dailyReviewSoftCap;
  final double desiredRetention;
  final ReviewRatingMode ratingMode;
  final bool siblingBuryingEnabled;
  final int learningDayStartHour;
  final bool dailyReminderEnabled;
  final int dailyReminderHour;
  final int dailyReminderMinute;
  final PronunciationAccent pronunciationAccent;
  final bool autoPlayPronunciation;

  bool get isValid =>
      dailyNewLimit >= minDailyNewLimit &&
      dailyNewLimit <= maxDailyNewLimit &&
      dailyReviewSoftCap >= minDailyReviewSoftCap &&
      dailyReviewSoftCap <= maxDailyReviewSoftCap &&
      desiredRetention.isFinite &&
      desiredRetention >= minDesiredRetention &&
      desiredRetention <= maxDesiredRetention &&
      learningDayStartHour >= minLearningDayStartHour &&
      learningDayStartHour <= maxLearningDayStartHour &&
      dailyReminderHour >= minDailyReminderHour &&
      dailyReminderHour <= maxDailyReminderHour &&
      dailyReminderMinute >= minDailyReminderMinute &&
      dailyReminderMinute <= maxDailyReminderMinute;

  StudyPreferences copyWith({
    int? dailyNewLimit,
    int? dailyReviewSoftCap,
    double? desiredRetention,
    ReviewRatingMode? ratingMode,
    bool? siblingBuryingEnabled,
    int? learningDayStartHour,
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    PronunciationAccent? pronunciationAccent,
    bool? autoPlayPronunciation,
  }) => StudyPreferences(
    dailyNewLimit: dailyNewLimit ?? this.dailyNewLimit,
    dailyReviewSoftCap: dailyReviewSoftCap ?? this.dailyReviewSoftCap,
    desiredRetention: desiredRetention ?? this.desiredRetention,
    ratingMode: ratingMode ?? this.ratingMode,
    siblingBuryingEnabled: siblingBuryingEnabled ?? this.siblingBuryingEnabled,
    learningDayStartHour: learningDayStartHour ?? this.learningDayStartHour,
    dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
    dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
    dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
    pronunciationAccent: pronunciationAccent ?? this.pronunciationAccent,
    autoPlayPronunciation: autoPlayPronunciation ?? this.autoPlayPronunciation,
  );

  @override
  bool operator ==(Object other) =>
      other is StudyPreferences &&
      other.dailyNewLimit == dailyNewLimit &&
      other.dailyReviewSoftCap == dailyReviewSoftCap &&
      other.desiredRetention == desiredRetention &&
      other.ratingMode == ratingMode &&
      other.siblingBuryingEnabled == siblingBuryingEnabled &&
      other.learningDayStartHour == learningDayStartHour &&
      other.dailyReminderEnabled == dailyReminderEnabled &&
      other.dailyReminderHour == dailyReminderHour &&
      other.dailyReminderMinute == dailyReminderMinute &&
      other.pronunciationAccent == pronunciationAccent &&
      other.autoPlayPronunciation == autoPlayPronunciation;

  @override
  int get hashCode => Object.hash(
    dailyNewLimit,
    dailyReviewSoftCap,
    desiredRetention,
    ratingMode,
    siblingBuryingEnabled,
    learningDayStartHour,
    dailyReminderEnabled,
    dailyReminderHour,
    dailyReminderMinute,
    pronunciationAccent,
    autoPlayPronunciation,
  );
}

final class PlannedStudyItem {
  const PlannedStudyItem({
    required this.contentType,
    required this.contentId,
    required this.reason,
    this.anchorRootId,
    this.retrievability,
  });

  final ContentType contentType;
  final String contentId;
  final PlannedCardReason reason;
  final String? anchorRootId;
  final double? retrievability;
}

final class DailyStudyPlan {
  DailyStudyPlan({
    required this.learningDay,
    required Iterable<PlannedStudyItem> items,
    required this.totalDueCount,
    required this.plannedReviewCount,
    required this.plannedNewCount,
    required this.buriedSiblingCount,
    required this.backlogRecoveryRecommended,
  }) : items = List.unmodifiable(items);

  final String learningDay;
  final List<PlannedStudyItem> items;
  final int totalDueCount;
  final int plannedReviewCount;
  final int plannedNewCount;
  final int buriedSiblingCount;
  final bool backlogRecoveryRecommended;
}

final class ReviewSubmissionInput {
  ReviewSubmissionInput({
    required this.contentType,
    required this.contentId,
    required this.rating,
    this.usedHint = false,
    this.responseMilliseconds,
    this.sessionId,
    DateTime? reviewedAtUtc,
    this.localUtcOffset,
  }) : reviewedAtUtc = reviewedAtUtc?.toUtc();

  final ContentType contentType;
  final String contentId;
  final FsrsRating rating;
  final bool usedHint;
  final int? responseMilliseconds;
  final String? sessionId;
  final DateTime? reviewedAtUtc;
  final Duration? localUtcOffset;
}

final class ReviewSubmissionResult {
  ReviewSubmissionResult({
    required this.reviewLogId,
    required this.contentType,
    required this.contentId,
    required this.updatedState,
    required this.elapsedDays,
    required this.scheduledDays,
    required this.learningDay,
    Iterable<String> buriedSiblingWordIds = const [],
    this.triggeredAnchorRootId,
  }) : buriedSiblingWordIds = List.unmodifiable(buriedSiblingWordIds);

  final String reviewLogId;
  final ContentType contentType;
  final String contentId;
  final FsrsCardState updatedState;
  final int elapsedDays;
  final int scheduledDays;
  final String learningDay;
  final List<String> buriedSiblingWordIds;
  final String? triggeredAnchorRootId;
}

/// Computes the local learning day (`YYYY-MM-DD`) by applying [localUtcOffset]
/// and rolling the day boundary to [learningDayStartHour] (default 04:00).
String computeLearningDay(
  DateTime utcInstant, {
  required Duration localUtcOffset,
  int learningDayStartHour = StudyPreferences.defaultLearningDayStartHour,
}) {
  final shifted = utcInstant
      .toUtc()
      .add(localUtcOffset)
      .subtract(Duration(hours: learningDayStartHour));
  final y = shifted.year.toString().padLeft(4, '0');
  final m = shifted.month.toString().padLeft(2, '0');
  final d = shifted.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Returns the next `YYYY-MM-DD` day after [learningDay].
String nextLearningDay(String learningDay) {
  final parts = learningDay.split('-');
  final date = DateTime.utc(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  ).add(const Duration(days: 1));
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

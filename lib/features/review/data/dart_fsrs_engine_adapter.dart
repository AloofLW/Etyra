import 'dart:convert';
import 'dart:math' as math;

import 'package:fsrs/fsrs.dart' as fsrs;

import '../../shared/domain/result.dart';
import '../domain/fsrs_adapter.dart';
import '../domain/review_models.dart';

/// Pure-Dart FSRS-6 (21-weight) adapter wrapping official `package:fsrs` 2.0.1.
/// Third-party `package:fsrs` types stay strictly inside this data file.
final class DartFsrsEngineAdapter implements FsrsEngineAdapter {
  const DartFsrsEngineAdapter({
    this.learningSteps = _defaultLearningSteps,
    this.relearningSteps = _defaultRelearningSteps,
    this.maximumIntervalDays = _defaultMaximumIntervalDays,
    this.enableFuzzing = false,
  });

  static const engineNameValue = 'dart-fsrs';
  static const engineVersionValue = '2.0.1';
  static const algorithmVersionValue = 'fsrs-6';
  static const defaultProfileId = 'fsrs-6-default';

  static const _defaultLearningSteps = [
    Duration(minutes: 1),
    Duration(minutes: 10),
  ];
  static const _defaultRelearningSteps = [Duration(minutes: 10)];
  static const _defaultMaximumIntervalDays = 36500;
  static final _defaultSchedulerCache = Expando<fsrs.Scheduler>();

  final List<Duration> learningSteps;
  final List<Duration> relearningSteps;
  final int maximumIntervalDays;
  final bool enableFuzzing;

  bool get _usesDefaultConfig =>
      identical(learningSteps, _defaultLearningSteps) &&
      identical(relearningSteps, _defaultRelearningSteps) &&
      maximumIntervalDays == _defaultMaximumIntervalDays &&
      !enableFuzzing;

  @override
  FsrsEngineInfo get info => const FsrsEngineInfo(
    engineName: engineNameValue,
    engineVersion: engineVersionValue,
    algorithmVersion: algorithmVersionValue,
  );

  @override
  FsrsParameters defaultParameters({
    double desiredRetention = StudyPreferences.defaultDesiredRetention,
  }) => FsrsParameters(
    profileId: defaultProfileId,
    paramsVersion: defaultProfileId,
    weights: fsrs.defaultParameters,
    desiredRetention: desiredRetention,
    isDefault: true,
  );

  @override
  FsrsCardState initialState() => FsrsCardState(
    state: FsrsMemoryState.newCard,
    stability: null,
    difficulty: null,
    reps: 0,
    lapses: 0,
    scheduledDays: null,
    dueAtUtc: null,
    lastReviewAtUtc: null,
    consecutiveLapses: 0,
    consecutiveGoodAfterLeech: 0,
    isLeech: false,
    buriedUntilDay: null,
    step: 0,
  );

  @override
  Result<FsrsScheduleOutcome> schedule({
    required FsrsCardState current,
    required FsrsRating rating,
    required DateTime reviewedAtUtc,
    required FsrsParameters parameters,
  }) {
    final schedulerResult = _buildScheduler(parameters);
    if (schedulerResult case Failure(:final error)) {
      return Failure(error);
    }
    final scheduler = (schedulerResult as Success<fsrs.Scheduler>).value;
    final reviewedUtc = reviewedAtUtc.toUtc();
    final stateBeforeJson = jsonEncode(current.toJsonMap());

    final fsrsCard = _toFsrsCard(current, fallbackDueUtc: reviewedUtc);
    final reviewed = scheduler.reviewCard(
      fsrsCard,
      _toFsrsRating(rating),
      reviewDateTime: reviewedUtc,
    );

    final elapsedDays = current.lastReviewAtUtc == null
        ? 0
        : math.max(0, reviewedUtc.difference(current.lastReviewAtUtc!).inDays);
    final nextDueUtc = reviewed.card.due.toUtc();
    final scheduledDays = math.max(
      0,
      nextDueUtc.difference(reviewedUtc).inDays,
    );

    final wasReviewStage = current.state == FsrsMemoryState.review;
    final nextReps = current.reps + 1;
    final isLapse = wasReviewStage && rating == FsrsRating.again;
    final nextLapses = isLapse ? current.lapses + 1 : current.lapses;

    int nextConsecutiveLapses = current.consecutiveLapses;
    int nextConsecutiveGoodAfterLeech = current.consecutiveGoodAfterLeech;
    bool nextIsLeech = current.isLeech;

    if (wasReviewStage) {
      if (rating == FsrsRating.again) {
        nextConsecutiveLapses = current.consecutiveLapses + 1;
        nextConsecutiveGoodAfterLeech = 0;
        if (nextConsecutiveLapses >= 2 || nextLapses >= 4) {
          nextIsLeech = true;
        }
      } else if (rating == FsrsRating.good || rating == FsrsRating.easy) {
        nextConsecutiveLapses = 0;
        if (current.isLeech) {
          final goods = current.consecutiveGoodAfterLeech + 1;
          if (goods >= 2) {
            nextIsLeech = false;
            nextConsecutiveGoodAfterLeech = 0;
          } else {
            nextIsLeech = true;
            nextConsecutiveGoodAfterLeech = goods;
          }
        } else {
          nextConsecutiveGoodAfterLeech = 0;
        }
      } else {
        // Hard in cross-day review neither lapses nor counts as clean recall
        // towards clearing an active leech flag.
        nextConsecutiveLapses = 0;
        nextConsecutiveGoodAfterLeech = 0;
      }
    }

    final nextState = FsrsCardState(
      state: _fromFsrsState(reviewed.card.state),
      stability: reviewed.card.stability,
      difficulty: reviewed.card.difficulty,
      reps: nextReps,
      lapses: nextLapses,
      scheduledDays: scheduledDays,
      dueAtUtc: nextDueUtc,
      lastReviewAtUtc: (reviewed.card.lastReview ?? reviewedUtc).toUtc(),
      consecutiveLapses: nextConsecutiveLapses,
      consecutiveGoodAfterLeech: nextConsecutiveGoodAfterLeech,
      isLeech: nextIsLeech,
      buriedUntilDay: null,
      step: reviewed.card.step,
    );

    return Success(
      FsrsScheduleOutcome(
        nextState: nextState,
        elapsedDays: elapsedDays,
        scheduledDays: scheduledDays,
        stateBeforeJson: stateBeforeJson,
        stateAfterJson: jsonEncode(nextState.toJsonMap()),
      ),
    );
  }

  @override
  double? retrievability({
    required FsrsCardState state,
    required DateTime asOfUtc,
    required FsrsParameters parameters,
  }) {
    if (state.state == FsrsMemoryState.newCard ||
        state.stability == null ||
        state.lastReviewAtUtc == null) {
      return null;
    }
    final schedulerResult = _buildScheduler(parameters);
    if (schedulerResult is! Success<fsrs.Scheduler>) return null;
    final asOf = asOfUtc.toUtc();
    final fsrsCard = _toFsrsCard(state, fallbackDueUtc: asOf);
    return schedulerResult.value.getCardRetrievability(
      fsrsCard,
      currentDateTime: asOf,
    );
  }

  @override
  Result<Map<FsrsRating, FsrsScheduleOutcome>> preview({
    required FsrsCardState current,
    required DateTime reviewedAtUtc,
    required FsrsParameters parameters,
  }) {
    final map = <FsrsRating, FsrsScheduleOutcome>{};
    for (final rating in FsrsRating.values) {
      final result = schedule(
        current: current,
        rating: rating,
        reviewedAtUtc: reviewedAtUtc,
        parameters: parameters,
      );
      switch (result) {
        case Success(:final value):
          map[rating] = value;
        case Failure(:final error):
          return Failure(error);
      }
    }
    return Success(Map.unmodifiable(map));
  }

  Result<fsrs.Scheduler> _buildScheduler(FsrsParameters parameters) {
    if (!parameters.desiredRetention.isFinite ||
        parameters.desiredRetention <= 0 ||
        parameters.desiredRetention >= 1) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.invalid_parameters'),
      );
    }
    if (_usesDefaultConfig) {
      final cached = _defaultSchedulerCache[parameters];
      if (cached != null) {
        return Success(cached);
      }
    }
    try {
      final scheduler = fsrs.Scheduler(
        parameters: parameters.weights,
        desiredRetention: parameters.desiredRetention,
        learningSteps: learningSteps,
        relearningSteps: relearningSteps,
        maximumInterval: maximumIntervalDays,
        enableFuzzing: enableFuzzing,
      );
      if (_usesDefaultConfig) {
        _defaultSchedulerCache[parameters] = scheduler;
      }
      return Success(scheduler);
    } on ArgumentError {
      return const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.invalid_parameters'),
      );
    }
  }

  fsrs.Card _toFsrsCard(
    FsrsCardState state, {
    required DateTime fallbackDueUtc,
  }) {
    if (state.state == FsrsMemoryState.newCard ||
        state.stability == null ||
        state.difficulty == null) {
      return fsrs.Card(
        cardId: 0,
        state: fsrs.State.learning,
        step: state.step ?? 0,
        stability: null,
        difficulty: null,
        due: fallbackDueUtc,
        lastReview: null,
      );
    }
    return fsrs.Card(
      cardId: 0,
      state: _toFsrsState(state.state),
      step: state.state == FsrsMemoryState.review ? null : (state.step ?? 0),
      stability: state.stability,
      difficulty: state.difficulty,
      due: state.dueAtUtc ?? fallbackDueUtc,
      lastReview: state.lastReviewAtUtc,
    );
  }

  fsrs.State _toFsrsState(FsrsMemoryState state) => switch (state) {
    FsrsMemoryState.newCard || FsrsMemoryState.learning => fsrs.State.learning,
    FsrsMemoryState.review => fsrs.State.review,
    FsrsMemoryState.relearning => fsrs.State.relearning,
  };

  FsrsMemoryState _fromFsrsState(fsrs.State state) => switch (state) {
    fsrs.State.learning => FsrsMemoryState.learning,
    fsrs.State.review => FsrsMemoryState.review,
    fsrs.State.relearning => FsrsMemoryState.relearning,
  };

  fsrs.Rating _toFsrsRating(FsrsRating rating) => switch (rating) {
    FsrsRating.again => fsrs.Rating.again,
    FsrsRating.hard => fsrs.Rating.hard,
    FsrsRating.good => fsrs.Rating.good,
    FsrsRating.easy => fsrs.Rating.easy,
  };
}

/// Honest placeholder shipped in ET-09B until ET-09D integrates `fsrs-rs`.
final class UnavailableFsrsOptimizerAdapter
    implements LocalFsrsOptimizerAdapter {
  const UnavailableFsrsOptimizerAdapter();

  static const defaultMinimumReviewCount = 400;

  @override
  bool get isAvailable => false;

  @override
  int get minimumReviewCount => defaultMinimumReviewCount;

  @override
  FsrsEngineInfo? get info => null;

  @override
  Future<Result<FsrsOptimizationResult>> optimize({
    required List<FsrsTrainingItem> items,
    required FsrsParameters baselineParameters,
    void Function(double progress)? onProgress,
  }) async => const Failure(
    DomainFailure(FailureKind.unsupported, 'fsrs.optimizer_unavailable'),
  );

  @override
  Future<Result<FsrsEvaluationMetrics>> evaluate({
    required List<FsrsTrainingItem> items,
    required FsrsParameters parameters,
  }) async => const Failure(
    DomainFailure(FailureKind.unsupported, 'fsrs.optimizer_unavailable'),
  );
}

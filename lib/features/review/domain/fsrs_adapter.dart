import '../../shared/domain/result.dart';
import 'review_models.dart';

/// Pure domain boundary for FSRS scheduling. Concrete implementations live in
/// `data/` and isolate third-party types from domain and presentation layers.
abstract interface class FsrsEngineAdapter {
  FsrsEngineInfo get info;

  FsrsParameters defaultParameters({
    double desiredRetention = StudyPreferences.defaultDesiredRetention,
  });

  FsrsCardState initialState();

  Result<FsrsScheduleOutcome> schedule({
    required FsrsCardState current,
    required FsrsRating rating,
    required DateTime reviewedAtUtc,
    required FsrsParameters parameters,
  });

  /// Returns current predicted retrievability in [0, 1], or null for cards that
  /// have not yet been reviewed with FSRS.
  double? retrievability({
    required FsrsCardState state,
    required DateTime asOfUtc,
    required FsrsParameters parameters,
  });

  Result<Map<FsrsRating, FsrsScheduleOutcome>> preview({
    required FsrsCardState current,
    required DateTime reviewedAtUtc,
    required FsrsParameters parameters,
  });
}

/// Pure domain boundary for local offline FSRS parameter optimization.
/// ET-09B ships `UnavailableFsrsOptimizerAdapter`; ET-09D plugs in `fsrs-rs`.
abstract interface class LocalFsrsOptimizerAdapter {
  bool get isAvailable;
  int get minimumReviewCount;
  FsrsEngineInfo? get info;

  Future<Result<FsrsOptimizationResult>> optimize({
    required List<FsrsTrainingItem> items,
    required FsrsParameters baselineParameters,
    void Function(double progress)? onProgress,
  });

  Future<Result<FsrsEvaluationMetrics>> evaluate({
    required List<FsrsTrainingItem> items,
    required FsrsParameters parameters,
  });
}

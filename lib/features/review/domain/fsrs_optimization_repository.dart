import '../../shared/domain/result.dart';
import 'review_models.dart';

/// Domain boundary for local offline FSRS-6 parameter optimization, explicit
/// profile activation, and one-click rollback to official default parameters.
///
/// Kept independent from `ReviewRepository` so existing review repository
/// consumers and test doubles remain source-compatible (CONTRACTS_V0_2 §8.2).
abstract interface class FsrsOptimizationRepository {
  /// Builds chronological per-card FSRS training samples from valid
  /// `review_logs` (`rating` in 1..4). Read-only.
  Future<Result<List<FsrsTrainingItem>>> loadTrainingItems();

  /// Runs offline FSRS-6 optimization in a background Isolate and returns
  /// baseline vs. optimized evaluation metrics without writing to the database.
  ///
  /// Returns `Failure(FailureKind.validation, 'fsrs.not_enough_data')` when
  /// valid review logs are below `LocalFsrsOptimizerAdapter.minimumReviewCount`
  /// (default 400).
  Future<Result<FsrsOptimizationResult>> previewOptimization();

  /// Atomically persists and activates an optimized FSRS-6 parameter profile
  /// in a single transaction, deactivating previously active profiles while
  /// never rewriting historical `review_logs` or `learning_states`.
  Future<Result<FsrsParameters>> activateOptimizedParameters(
    FsrsOptimizationResult optimization,
  );

  /// Atomically reactivates the official default FSRS-6 parameter profile,
  /// preserving historical custom profile records and never modifying
  /// `review_logs`. Idempotent when the default profile is already active.
  Future<Result<FsrsParameters>> rollbackToDefaultParameters();
}

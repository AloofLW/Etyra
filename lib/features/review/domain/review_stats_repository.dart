import '../../shared/domain/result.dart';
import 'review_stats_models.dart';

/// Pure-Dart read-only boundary for review statistics and leech review
/// aggregation (ET-11 / ADR-036).
abstract interface class ReviewStatsRepository {
  /// Aggregates a read-only statistics snapshot as of [now] (defaults to
  /// current local time when omitted). Never writes to any table.
  Future<Result<ReviewStatsSnapshot>> getReviewStats({DateTime? now});
}

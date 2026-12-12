import '../../shared/domain/result.dart';
import '../domain/review_stats_models.dart';
import '../domain/review_stats_repository.dart';

final class GetReviewStats {
  const GetReviewStats(this.repository);

  final ReviewStatsRepository repository;

  Future<Result<ReviewStatsSnapshot>> call({DateTime? now}) =>
      repository.getReviewStats(now: now);
}

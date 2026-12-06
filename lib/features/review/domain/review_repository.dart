import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import 'review_models.dart';

abstract interface class ReviewRepository {
  Future<Result<FsrsParameters>> getActiveProfile();

  Future<Result<FsrsCardState>> getCardState(
    ContentType contentType,
    String contentId,
  );

  Future<Result<ReviewSubmissionResult>> submitReview(
    ReviewSubmissionInput input,
  );

  Future<Result<DailyStudyPlan>> buildDailyStudyPlan({
    DateTime? asOfUtc,
    Duration? localUtcOffset,
    bool pauseNewWordsForCatchUp = false,
  });

  Future<Result<int>> getValidReviewLogCount();
}

abstract interface class StudyPreferencesRepository {
  Future<Result<StudyPreferences>> getPreferences();

  Future<Result<StudyPreferences>> updatePreferences(
    StudyPreferences preferences,
  );
}

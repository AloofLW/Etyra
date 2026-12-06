import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import '../domain/review_models.dart';
import '../domain/review_repository.dart';

final class GetDailyStudyPlan {
  const GetDailyStudyPlan(this.repository);
  final ReviewRepository repository;

  Future<Result<DailyStudyPlan>> call({
    DateTime? asOfUtc,
    Duration? localUtcOffset,
    bool pauseNewWordsForCatchUp = false,
  }) => repository.buildDailyStudyPlan(
    asOfUtc: asOfUtc,
    localUtcOffset: localUtcOffset,
    pauseNewWordsForCatchUp: pauseNewWordsForCatchUp,
  );
}

final class SubmitReviewRating {
  const SubmitReviewRating(this.repository);
  final ReviewRepository repository;

  Future<Result<ReviewSubmissionResult>> call(ReviewSubmissionInput input) {
    if (input.contentId.trim().isEmpty ||
        (input.responseMilliseconds != null &&
            input.responseMilliseconds! < 0)) {
      return Future.value(
        const Failure(
          DomainFailure(FailureKind.validation, 'review.invalid_input'),
        ),
      );
    }
    return repository.submitReview(input);
  }
}

final class GetReviewCardState {
  const GetReviewCardState(this.repository);
  final ReviewRepository repository;

  Future<Result<FsrsCardState>> call(
    ContentType contentType,
    String contentId,
  ) {
    if (contentId.trim().isEmpty) {
      return Future.value(
        const Failure(
          DomainFailure(FailureKind.validation, 'content.invalid_id'),
        ),
      );
    }
    return repository.getCardState(contentType, contentId);
  }
}

final class GetActiveFsrsProfile {
  const GetActiveFsrsProfile(this.repository);
  final ReviewRepository repository;

  Future<Result<FsrsParameters>> call() => repository.getActiveProfile();
}

final class GetValidReviewLogCount {
  const GetValidReviewLogCount(this.repository);
  final ReviewRepository repository;

  Future<Result<int>> call() => repository.getValidReviewLogCount();
}

final class GetStudyPreferences {
  const GetStudyPreferences(this.repository);
  final StudyPreferencesRepository repository;

  Future<Result<StudyPreferences>> call() => repository.getPreferences();
}

final class UpdateStudyPreferences {
  const UpdateStudyPreferences(this.repository);
  final StudyPreferencesRepository repository;

  Future<Result<StudyPreferences>> call(StudyPreferences preferences) {
    if (!preferences.isValid) {
      return Future.value(
        const Failure(
          DomainFailure(FailureKind.validation, 'review.invalid_preferences'),
        ),
      );
    }
    return repository.updatePreferences(preferences);
  }
}

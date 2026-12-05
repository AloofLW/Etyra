import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import 'study_models.dart';

abstract interface class StudyRepository {
  Future<Result<StudySessionStart>> startStudySession(
    StudyMode mode, {
    List<String>? contentIds,
  });
  Future<Result<AnswerResult>> submitAnswer(AnswerInput input);
  Future<Result<AnswerResult>> skipItem(String sessionId, String itemId);
  Future<Result<SessionSummary>> finishSession(String sessionId);
  Future<Result<SessionSummary>> abandonSession(String sessionId);
}

/// Cross-restart discovery and stale cleanup for unfinished study sessions.
/// Kept as a separate interface so existing `StudyRepository` decorators/fakes
/// remain source-compatible while concrete study repositories implement both.
abstract interface class StudySessionRecoveryRepository {
  Future<Result<ResumableSession?>> findResumableSession();
  Future<Result<int>> abandonStaleSessions({
    Duration olderThan = const Duration(hours: 24),
  });
}

abstract interface class LearningStateRepository {
  /// Missing state for existing content is represented as newItem / count 0.
  Future<Result<LearningState>> getState(
    ContentType contentType,
    String contentId,
  );
}

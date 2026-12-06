/// Record counts across the 7 user tables covered by `etyra-study-backup`.
final class StudyBackupCounts {
  const StudyBackupCounts({
    this.learningStates = 0,
    this.studySessions = 0,
    this.studySessionItems = 0,
    this.studyLogs = 0,
    this.reviewLogs = 0,
    this.fsrsParameterProfiles = 0,
    this.studyPreferences = 0,
  });

  static const empty = StudyBackupCounts();

  final int learningStates;
  final int studySessions;
  final int studySessionItems;
  final int studyLogs;
  final int reviewLogs;
  final int fsrsParameterProfiles;
  final int studyPreferences;

  int get total =>
      learningStates +
      studySessions +
      studySessionItems +
      studyLogs +
      reviewLogs +
      fsrsParameterProfiles +
      studyPreferences;

  @override
  bool operator ==(Object other) =>
      other is StudyBackupCounts &&
      other.learningStates == learningStates &&
      other.studySessions == studySessions &&
      other.studySessionItems == studySessionItems &&
      other.studyLogs == studyLogs &&
      other.reviewLogs == reviewLogs &&
      other.fsrsParameterProfiles == fsrsParameterProfiles &&
      other.studyPreferences == studyPreferences;

  @override
  int get hashCode => Object.hash(
    learningStates,
    studySessions,
    studySessionItems,
    studyLogs,
    reviewLogs,
    fsrsParameterProfiles,
    studyPreferences,
  );
}

/// One structured validation, conflict, or compatibility finding.
/// Never contains user learning content or vocabulary text.
final class StudyBackupIssue {
  const StudyBackupIssue(this.path, this.code);

  final String path;
  final String code;

  @override
  bool operator ==(Object other) =>
      other is StudyBackupIssue && other.path == path && other.code == code;

  @override
  int get hashCode => Object.hash(path, code);

  @override
  String toString() => '$path: $code';
}

/// Merge diff summary computed during read-only inspection and returned as
/// applied counts after a committed merge-only import.
final class StudyBackupMergePreview {
  const StudyBackupMergePreview({
    this.newLearningStates = 0,
    this.updatedLearningStates = 0,
    this.newReviewLogs = 0,
    this.newStudySessions = 0,
    this.newStudySessionItems = 0,
    this.newStudyLogs = 0,
    this.newProfiles = 0,
    this.updatedPreferences = 0,
    this.skippedIdentical = 0,
    this.conflictCount = 0,
    this.missingContentCount = 0,
    this.unknownSchedulerCount = 0,
  });

  static const empty = StudyBackupMergePreview();

  final int newLearningStates;
  final int updatedLearningStates;
  final int newReviewLogs;
  final int newStudySessions;
  final int newStudySessionItems;
  final int newStudyLogs;
  final int newProfiles;
  final int updatedPreferences;
  final int skippedIdentical;
  final int conflictCount;
  final int missingContentCount;
  final int unknownSchedulerCount;

  int get totalChanges =>
      newLearningStates +
      updatedLearningStates +
      newReviewLogs +
      newStudySessions +
      newStudySessionItems +
      newStudyLogs +
      newProfiles +
      updatedPreferences;

  @override
  bool operator ==(Object other) =>
      other is StudyBackupMergePreview &&
      other.newLearningStates == newLearningStates &&
      other.updatedLearningStates == updatedLearningStates &&
      other.newReviewLogs == newReviewLogs &&
      other.newStudySessions == newStudySessions &&
      other.newStudySessionItems == newStudySessionItems &&
      other.newStudyLogs == newStudyLogs &&
      other.newProfiles == newProfiles &&
      other.updatedPreferences == updatedPreferences &&
      other.skippedIdentical == skippedIdentical &&
      other.conflictCount == conflictCount &&
      other.missingContentCount == missingContentCount &&
      other.unknownSchedulerCount == unknownSchedulerCount;

  @override
  int get hashCode => Object.hash(
    newLearningStates,
    updatedLearningStates,
    newReviewLogs,
    newStudySessions,
    newStudySessionItems,
    newStudyLogs,
    newProfiles,
    updatedPreferences,
    skippedIdentical,
    conflictCount,
    missingContentCount,
    unknownSchedulerCount,
  );
}

final class StudyBackupExportResult {
  StudyBackupExportResult({
    required this.json,
    required this.payloadSha256,
    required DateTime exportedAtUtc,
    required this.counts,
  }) : exportedAtUtc = exportedAtUtc.toUtc();

  final String json;
  final String payloadSha256;
  final DateTime exportedAtUtc;
  final StudyBackupCounts counts;
}

final class StudyBackupInspection {
  StudyBackupInspection({
    required this.isValid,
    this.payloadSha256,
    DateTime? exportedAtUtc,
    required this.incomingCounts,
    required this.preview,
    Iterable<StudyBackupIssue> issues = const [],
  }) : exportedAtUtc = exportedAtUtc?.toUtc(),
       issues = List.unmodifiable(issues);

  final bool isValid;
  final String? payloadSha256;
  final DateTime? exportedAtUtc;
  final StudyBackupCounts incomingCounts;
  final StudyBackupMergePreview preview;
  final List<StudyBackupIssue> issues;
}

final class StudyBackupImportReceipt {
  StudyBackupImportReceipt({
    required this.payloadSha256,
    required DateTime importedAtUtc,
    required this.applied,
    required this.alreadyApplied,
  }) : importedAtUtc = importedAtUtc.toUtc();

  final String payloadSha256;
  final DateTime importedAtUtc;
  final StudyBackupMergePreview applied;
  final bool alreadyApplied;
}

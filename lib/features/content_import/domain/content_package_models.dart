enum ContentPackageStatus {
  /// Brand-new `packageId`, validated with zero conflicts, ready to import.
  newPackage,

  /// Existing `packageId` with `version` higher than installed max version,
  /// zero conflicts, ready for additive incremental import.
  upgrade,

  /// Same `(packageId, version)` with byte-identical canonical payload;
  /// idempotent no-op.
  alreadyImported,

  /// Same `(packageId, version)` with different payload; rejected.
  versionPayloadConflict,

  /// Existing `packageId` with `version` lower than installed max version;
  /// downgrade rejected.
  downgradeRejected,

  /// At least one record conflicts with an existing row sharing the same
  /// stable ID; rejected to prevent silent overwrite.
  contentConflict,

  /// Malformed JSON or failed schema/review/license/attribution/reference gate.
  invalid,
}

final class ContentPackageIssue {
  const ContentPackageIssue({required this.path, required this.code});

  /// Exact JSON or record locator (e.g. `words[3].translation`,
  /// `root:root.act`, `$`). Never includes vocabulary content text.
  final String path;

  /// Stable error code (e.g. `seed.malformed_json`, `seed.record_not_approved`,
  /// `seed.existing_content_changed`).
  final String code;

  @override
  bool operator ==(Object other) =>
      other is ContentPackageIssue && other.path == path && other.code == code;

  @override
  int get hashCode => Object.hash(path, code);

  @override
  String toString() => '$path: $code';
}

final class ContentPackageSourceSummary {
  const ContentPackageSourceSummary({
    required this.sourceName,
    required this.licenseName,
    this.attributionText,
  });

  final String sourceName;
  final String licenseName;
  final String? attributionText;

  @override
  bool operator ==(Object other) =>
      other is ContentPackageSourceSummary &&
      other.sourceName == sourceName &&
      other.licenseName == licenseName &&
      other.attributionText == attributionText;

  @override
  int get hashCode => Object.hash(sourceName, licenseName, attributionText);
}

final class ContentPackageDiffSummary {
  const ContentPackageDiffSummary({
    this.newRoots = 0,
    this.unchangedRoots = 0,
    this.newAffixes = 0,
    this.unchangedAffixes = 0,
    this.newWords = 0,
    this.unchangedWords = 0,
    this.newComponents = 0,
    this.unchangedComponents = 0,
    this.newExamples = 0,
    this.unchangedExamples = 0,
    this.conflictCount = 0,
  });

  static const empty = ContentPackageDiffSummary();

  final int newRoots;
  final int unchangedRoots;
  final int newAffixes;
  final int unchangedAffixes;
  final int newWords;
  final int unchangedWords;
  final int newComponents;
  final int unchangedComponents;
  final int newExamples;
  final int unchangedExamples;
  final int conflictCount;

  int get totalNewItems =>
      newRoots + newAffixes + newWords + newComponents + newExamples;

  int get totalUnchangedItems =>
      unchangedRoots +
      unchangedAffixes +
      unchangedWords +
      unchangedComponents +
      unchangedExamples;

  int get totalPackageItems =>
      totalNewItems + totalUnchangedItems + conflictCount;

  @override
  bool operator ==(Object other) =>
      other is ContentPackageDiffSummary &&
      other.newRoots == newRoots &&
      other.unchangedRoots == unchangedRoots &&
      other.newAffixes == newAffixes &&
      other.unchangedAffixes == unchangedAffixes &&
      other.newWords == newWords &&
      other.unchangedWords == unchangedWords &&
      other.newComponents == newComponents &&
      other.unchangedComponents == unchangedComponents &&
      other.newExamples == newExamples &&
      other.unchangedExamples == unchangedExamples &&
      other.conflictCount == conflictCount;

  @override
  int get hashCode => Object.hash(
    newRoots,
    unchangedRoots,
    newAffixes,
    unchangedAffixes,
    newWords,
    unchangedWords,
    newComponents,
    unchangedComponents,
    newExamples,
    unchangedExamples,
    conflictCount,
  );
}

final class ContentPackageInspection {
  ContentPackageInspection({
    required this.status,
    required this.diff,
    Iterable<ContentPackageSourceSummary> sources = const [],
    Iterable<ContentPackageIssue> issues = const [],
    this.packageId,
    this.version,
    this.installedVersion,
    this.reviewedBy,
    this.reviewReference,
    DateTime? reviewedAt,
    this.payloadSha256,
  }) : reviewedAt = reviewedAt?.toUtc(),
       sources = List.unmodifiable(sources),
       issues = List.unmodifiable(issues);

  final ContentPackageStatus status;
  final ContentPackageDiffSummary diff;
  final List<ContentPackageSourceSummary> sources;
  final List<ContentPackageIssue> issues;

  final String? packageId;
  final int? version;

  /// Highest currently installed version for the same `packageId`, or `null`.
  final int? installedVersion;

  final String? reviewedBy;
  final String? reviewReference;
  final DateTime? reviewedAt;

  /// Lowercase 64-hex SHA-256 over the canonical package payload (non-null
  /// only when the package JSON passed format & schema validation).
  final String? payloadSha256;

  /// True when the package can be safely submitted to `importPackageJson`
  /// (including idempotent re-import of an already-installed version).
  bool get canImport =>
      issues.isEmpty &&
      diff.conflictCount == 0 &&
      (status == ContentPackageStatus.newPackage ||
          status == ContentPackageStatus.upgrade ||
          status == ContentPackageStatus.alreadyImported);
}

final class ContentPackageImportReceipt {
  const ContentPackageImportReceipt({
    required this.packageId,
    required this.version,
    required this.payloadSha256,
    required this.appliedDiff,
    required this.alreadyImported,
  });

  final String packageId;
  final int version;
  final String payloadSha256;
  final ContentPackageDiffSummary appliedDiff;
  final bool alreadyImported;
}

final class InstalledContentPackage {
  InstalledContentPackage({
    required this.packageId,
    required this.version,
    required this.reviewedBy,
    required this.reviewReference,
    required DateTime reviewedAt,
    required DateTime importedAt,
    required this.itemCount,
  }) : reviewedAt = reviewedAt.toUtc(),
       importedAt = importedAt.toUtc();

  final String packageId;
  final int version;
  final String reviewedBy;
  final String reviewReference;
  final DateTime reviewedAt;
  final DateTime importedAt;
  final int itemCount;
}

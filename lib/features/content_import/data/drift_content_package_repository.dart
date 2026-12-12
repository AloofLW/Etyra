import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../../shared/domain/result.dart';
import '../../shared/domain/source_ref.dart';
import '../domain/content_package_models.dart';
import '../domain/content_package_repository.dart';
import 'seed_importer.dart';
import 'seed_package.dart';
import 'seed_package_loader.dart';

/// SQLite-backed implementation of [ContentPackageRepository] (ET-10C).
///
/// Guarantees:
/// - Reuses [SeedPackageLoader] and [SeedImporter] canonicalization/validation
///   so manual imports enforce the exact same review, license, attribution,
///   reference, and field-equality gates as bundled seed imports.
/// - `inspectPackageJson` is strictly read-only and never writes to any table.
/// - `importPackageJson` runs inside a single SQLite transaction, rolls back
///   completely on any validation/conflict/storage failure, and never touches
///   any user learning table (`learning_states`, `study_sessions`,
///   `study_session_items`, `study_logs`, `review_logs`,
///   `fsrs_parameter_profiles`, `study_preferences`).
final class DriftContentPackageRepository implements ContentPackageRepository {
  DriftContentPackageRepository(
    this.database, {
    this.loader = const SeedPackageLoader(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const _tableOrder = [
    'roots',
    'affixes',
    'words',
    'word_components',
    'examples',
  ];

  final GeneratedDatabase database;
  final SeedPackageLoader loader;
  final DateTime Function() _clock;

  @override
  Future<Result<List<InstalledContentPackage>>> listInstalledPackages() async {
    try {
      final rows = await database
          .customSelect(
            'SELECT package_id, version, reviewed_by, review_reference, '
            'reviewed_at, imported_at, item_count '
            'FROM seed_imports '
            'ORDER BY imported_at DESC, package_id ASC, version DESC',
          )
          .get();
      final packages = [
        for (final row in rows)
          InstalledContentPackage(
            packageId: row.read<String>('package_id'),
            version: row.read<int>('version'),
            reviewedBy: row.read<String>('reviewed_by'),
            reviewReference: row.read<String>('review_reference'),
            reviewedAt: DateTime.fromMillisecondsSinceEpoch(
              row.read<int>('reviewed_at'),
              isUtc: true,
            ),
            importedAt: DateTime.fromMillisecondsSinceEpoch(
              row.read<int>('imported_at'),
              isUtc: true,
            ),
            itemCount: row.read<int>('item_count'),
          ),
      ];
      return Success(List.unmodifiable(packages));
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.read_failed'),
      );
    }
  }

  @override
  Future<Result<ContentPackageInspection>> inspectPackageJson(
    String rawJson,
  ) async {
    final parsed = loader.inspect(rawJson);
    final package = parsed.package;
    if (!parsed.isValid || package == null) {
      return Success(
        ContentPackageInspection(
          status: ContentPackageStatus.invalid,
          diff: ContentPackageDiffSummary.empty,
          issues: [
            for (final issue in parsed.issues)
              ContentPackageIssue(path: issue.path, code: issue.code),
          ],
        ),
      );
    }

    final validationFailure = SeedImporter.validatePackage(package);
    if (validationFailure != null) {
      return Success(
        ContentPackageInspection(
          status: ContentPackageStatus.invalid,
          diff: ContentPackageDiffSummary.empty,
          issues: [
            ContentPackageIssue(path: r'$', code: validationFailure.messageKey),
          ],
        ),
      );
    }

    final groups = SeedImporter.canonicalTableRows(package);
    final payloadJson = SeedImporter.encodeCanonicalPayload(package, groups);
    final payloadSha256 = _computeSha256(payloadJson);
    final sources = _summarizeSources(package);

    try {
      final evaluation = await _evaluateAgainstDatabase(
        package: package,
        groups: groups,
        payloadJson: payloadJson,
        payloadSha256: payloadSha256,
        sources: sources,
      );
      return Success(evaluation.inspection);
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.read_failed'),
      );
    }
  }

  @override
  Future<Result<ContentPackageImportReceipt>> importPackageJson(
    String rawJson,
  ) async {
    final parsed = loader.inspect(rawJson);
    final package = parsed.package;
    if (!parsed.isValid || package == null) {
      final code = parsed.issues.isEmpty
          ? 'seed.invalid_package'
          : parsed.issues.first.code;
      return Failure(DomainFailure(FailureKind.validation, code));
    }

    final validationFailure = SeedImporter.validatePackage(package);
    if (validationFailure != null) {
      return Failure(validationFailure);
    }

    final groups = SeedImporter.canonicalTableRows(package);
    final payloadJson = SeedImporter.encodeCanonicalPayload(package, groups);
    final payloadSha256 = _computeSha256(payloadJson);
    final sources = _summarizeSources(package);
    final totalItemCount = groups.values.fold<int>(
      0,
      (sum, rows) => sum + rows.length,
    );

    try {
      return await database.transaction(() async {
        final evaluation = await _evaluateAgainstDatabase(
          package: package,
          groups: groups,
          payloadJson: payloadJson,
          payloadSha256: payloadSha256,
          sources: sources,
        );
        final inspection = evaluation.inspection;

        switch (inspection.status) {
          case ContentPackageStatus.alreadyImported:
            return Success(
              ContentPackageImportReceipt(
                packageId: package.packageId,
                version: package.version,
                payloadSha256: payloadSha256,
                appliedDiff: inspection.diff,
                alreadyImported: true,
              ),
            );
          case ContentPackageStatus.versionPayloadConflict:
            throw const _PackageImportRejected(
              DomainFailure(
                FailureKind.conflict,
                'seed.version_payload_changed',
              ),
            );
          case ContentPackageStatus.downgradeRejected:
            throw const _PackageImportRejected(
              DomainFailure(FailureKind.conflict, 'seed.downgrade_rejected'),
            );
          case ContentPackageStatus.contentConflict:
            throw const _PackageImportRejected(
              DomainFailure(
                FailureKind.conflict,
                'seed.existing_content_changed',
              ),
            );
          case ContentPackageStatus.invalid:
            final code = inspection.issues.isEmpty
                ? 'seed.invalid_package'
                : inspection.issues.first.code;
            throw _PackageImportRejected(
              DomainFailure(FailureKind.validation, code),
            );
          case ContentPackageStatus.newPackage:
          case ContentPackageStatus.upgrade:
            final now = _clock().toUtc().millisecondsSinceEpoch;
            for (final table in _tableOrder) {
              final newRows = evaluation.newRowsByTable[table] ?? const [];
              if (newRows.isEmpty) continue;
              final rowsToInsert = table == 'roots'
                  ? [
                      for (final row in newRows)
                        <String, Object?>{
                          ...row,
                          'created_at': now,
                          'updated_at': now,
                        },
                    ]
                  : newRows;
              await SeedImporter.insertRowsChunked(
                database,
                table,
                rowsToInsert,
              );
            }
            await database.customStatement(
              'INSERT INTO seed_imports ('
              'package_id, version, payload_json, reviewed_by, review_reference, '
              'reviewed_at, imported_at, item_count'
              ') VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
              [
                package.packageId,
                package.version,
                payloadJson,
                package.reviewedBy,
                package.reviewReference,
                package.reviewedAt.millisecondsSinceEpoch,
                now,
                totalItemCount,
              ],
            );
            return Success(
              ContentPackageImportReceipt(
                packageId: package.packageId,
                version: package.version,
                payloadSha256: payloadSha256,
                appliedDiff: inspection.diff,
                alreadyImported: false,
              ),
            );
        }
      });
    } on _PackageImportRejected catch (rejected) {
      return Failure(rejected.error);
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'seed.import_failed'),
      );
    }
  }

  Future<_DatabaseEvaluation> _evaluateAgainstDatabase({
    required SeedPackage package,
    required Map<String, List<Map<String, Object?>>> groups,
    required String payloadJson,
    required String payloadSha256,
    required List<ContentPackageSourceSummary> sources,
  }) async {
    final existingReceipts = await database
        .customSelect(
          'SELECT version, payload_json FROM seed_imports '
          'WHERE package_id = ? '
          'ORDER BY version DESC',
          variables: [Variable<String>(package.packageId)],
        )
        .get();

    final installedVersion = existingReceipts.isEmpty
        ? null
        : existingReceipts.first.read<int>('version');

    QueryRow? sameVersionRow;
    for (final row in existingReceipts) {
      if (row.read<int>('version') == package.version) {
        sameVersionRow = row;
        break;
      }
    }

    if (sameVersionRow != null) {
      if (sameVersionRow.read<String>('payload_json') == payloadJson) {
        final unchangedDiff = ContentPackageDiffSummary(
          unchangedRoots: groups['roots']!.length,
          unchangedAffixes: groups['affixes']!.length,
          unchangedWords: groups['words']!.length,
          unchangedComponents: groups['word_components']!.length,
          unchangedExamples: groups['examples']!.length,
        );
        return _DatabaseEvaluation(
          inspection: ContentPackageInspection(
            status: ContentPackageStatus.alreadyImported,
            diff: unchangedDiff,
            sources: sources,
            packageId: package.packageId,
            version: package.version,
            installedVersion: installedVersion,
            reviewedBy: package.reviewedBy,
            reviewReference: package.reviewReference,
            reviewedAt: package.reviewedAt,
            payloadSha256: payloadSha256,
          ),
          newRowsByTable: const {},
        );
      }

      final tableDiff = await _diffAllTables(groups);
      return _DatabaseEvaluation(
        inspection: ContentPackageInspection(
          status: ContentPackageStatus.versionPayloadConflict,
          diff: tableDiff.summary,
          sources: sources,
          issues: const [
            ContentPackageIssue(
              path: 'packageId',
              code: 'seed.version_payload_changed',
            ),
          ],
          packageId: package.packageId,
          version: package.version,
          installedVersion: installedVersion,
          reviewedBy: package.reviewedBy,
          reviewReference: package.reviewReference,
          reviewedAt: package.reviewedAt,
          payloadSha256: payloadSha256,
        ),
        newRowsByTable: const {},
      );
    }

    if (installedVersion != null && installedVersion > package.version) {
      final tableDiff = await _diffAllTables(groups);
      return _DatabaseEvaluation(
        inspection: ContentPackageInspection(
          status: ContentPackageStatus.downgradeRejected,
          diff: tableDiff.summary,
          sources: sources,
          issues: const [
            ContentPackageIssue(
              path: 'version',
              code: 'seed.downgrade_rejected',
            ),
          ],
          packageId: package.packageId,
          version: package.version,
          installedVersion: installedVersion,
          reviewedBy: package.reviewedBy,
          reviewReference: package.reviewReference,
          reviewedAt: package.reviewedAt,
          payloadSha256: payloadSha256,
        ),
        newRowsByTable: const {},
      );
    }

    final tableDiff = await _diffAllTables(groups);
    if (tableDiff.summary.conflictCount > 0) {
      return _DatabaseEvaluation(
        inspection: ContentPackageInspection(
          status: ContentPackageStatus.contentConflict,
          diff: tableDiff.summary,
          sources: sources,
          issues: tableDiff.conflictIssues,
          packageId: package.packageId,
          version: package.version,
          installedVersion: installedVersion,
          reviewedBy: package.reviewedBy,
          reviewReference: package.reviewReference,
          reviewedAt: package.reviewedAt,
          payloadSha256: payloadSha256,
        ),
        newRowsByTable: const {},
      );
    }

    return _DatabaseEvaluation(
      inspection: ContentPackageInspection(
        status: installedVersion == null
            ? ContentPackageStatus.newPackage
            : ContentPackageStatus.upgrade,
        diff: tableDiff.summary,
        sources: sources,
        packageId: package.packageId,
        version: package.version,
        installedVersion: installedVersion,
        reviewedBy: package.reviewedBy,
        reviewReference: package.reviewReference,
        reviewedAt: package.reviewedAt,
        payloadSha256: payloadSha256,
      ),
      newRowsByTable: tableDiff.newRowsByTable,
    );
  }

  Future<_TableDiffResult> _diffAllTables(
    Map<String, List<Map<String, Object?>>> groups,
  ) async {
    var newRoots = 0;
    var unchangedRoots = 0;
    var newAffixes = 0;
    var unchangedAffixes = 0;
    var newWords = 0;
    var unchangedWords = 0;
    var newComponents = 0;
    var unchangedComponents = 0;
    var newExamples = 0;
    var unchangedExamples = 0;
    var conflictCount = 0;

    final conflictIssues = <ContentPackageIssue>[];
    final newRowsByTable = <String, List<Map<String, Object?>>>{};

    for (final table in _tableOrder) {
      final rows = groups[table] ?? const [];
      if (rows.isEmpty) {
        newRowsByTable[table] = const [];
        continue;
      }

      final isComponentTable = table == 'word_components';
      final existingRows = await database
          .customSelect('SELECT * FROM $table')
          .get();
      final existingByKey = <Object, Map<String, Object?>>{};
      for (final existing in existingRows) {
        final data = existing.data;
        final key = isComponentTable
            ? (
                data['word_id']! as String,
                data['component_type']! as String,
                data['component_id']! as String,
                data['role']! as String,
              )
            : data['id']! as String;
        existingByKey[key] = data;
      }

      final tableNewRows = <Map<String, Object?>>[];
      var tableNewCount = 0;
      var tableUnchangedCount = 0;

      for (final row in rows) {
        final key = isComponentTable
            ? (
                row['word_id']! as String,
                row['component_type']! as String,
                row['component_id']! as String,
                row['role']! as String,
              )
            : row['id']! as String;
        final existing = existingByKey[key];
        if (existing == null) {
          tableNewRows.add(row);
          tableNewCount++;
        } else if (row.entries.any((e) => existing[e.key] != e.value)) {
          conflictCount++;
          if (conflictIssues.length < SeedPackageLoader.maxReportedIssues) {
            conflictIssues.add(
              ContentPackageIssue(
                path: _conflictPath(table, row),
                code: 'seed.existing_content_changed',
              ),
            );
          }
        } else {
          tableUnchangedCount++;
        }
      }

      newRowsByTable[table] = tableNewRows;
      switch (table) {
        case 'roots':
          newRoots = tableNewCount;
          unchangedRoots = tableUnchangedCount;
        case 'affixes':
          newAffixes = tableNewCount;
          unchangedAffixes = tableUnchangedCount;
        case 'words':
          newWords = tableNewCount;
          unchangedWords = tableUnchangedCount;
        case 'word_components':
          newComponents = tableNewCount;
          unchangedComponents = tableUnchangedCount;
        case 'examples':
          newExamples = tableNewCount;
          unchangedExamples = tableUnchangedCount;
      }
    }

    return _TableDiffResult(
      summary: ContentPackageDiffSummary(
        newRoots: newRoots,
        unchangedRoots: unchangedRoots,
        newAffixes: newAffixes,
        unchangedAffixes: unchangedAffixes,
        newWords: newWords,
        unchangedWords: unchangedWords,
        newComponents: newComponents,
        unchangedComponents: unchangedComponents,
        newExamples: newExamples,
        unchangedExamples: unchangedExamples,
        conflictCount: conflictCount,
      ),
      conflictIssues: conflictIssues,
      newRowsByTable: newRowsByTable,
    );
  }

  static String _conflictPath(String table, Map<String, Object?> row) =>
      switch (table) {
        'roots' => 'root:${row['id']}',
        'affixes' => 'affix:${row['id']}',
        'words' => 'word:${row['id']}',
        'word_components' =>
          'word_component:${row['word_id']}:${row['component_type']}:'
              '${row['component_id']}:${row['role']}',
        'examples' => 'example:${row['id']}',
        _ => '$table:${row['id']}',
      };

  static List<ContentPackageSourceSummary> _summarizeSources(
    SeedPackage package,
  ) {
    final byId = <String, SourceRef>{};
    void collect(Iterable<List<SourceRef>> groups) {
      for (final list in groups) {
        for (final source in list) {
          byId.putIfAbsent(source.id, () => source);
        }
      }
    }

    collect(package.roots.map((r) => r.sources));
    collect(package.affixes.map((a) => a.sources));
    collect(package.words.map((w) => w.sources));
    collect(package.components.map((c) => c.sources));
    collect(package.examples.map((e) => e.sources));

    final unique = <ContentPackageSourceSummary>{
      for (final source in byId.values)
        ContentPackageSourceSummary(
          sourceName: source.title,
          licenseName: source.licenseName ?? '',
          attributionText: source.attributionText,
        ),
    }.toList();

    unique.sort((a, b) {
      final byName = a.sourceName.compareTo(b.sourceName);
      if (byName != 0) return byName;
      final byLicense = a.licenseName.compareTo(b.licenseName);
      if (byLicense != 0) return byLicense;
      return (a.attributionText ?? '').compareTo(b.attributionText ?? '');
    });
    return List.unmodifiable(unique);
  }

  static String _computeSha256(String canonicalPayloadJson) =>
      sha256.convert(utf8.encode(canonicalPayloadJson)).toString();
}

final class _DatabaseEvaluation {
  const _DatabaseEvaluation({
    required this.inspection,
    required this.newRowsByTable,
  });

  final ContentPackageInspection inspection;
  final Map<String, List<Map<String, Object?>>> newRowsByTable;
}

final class _TableDiffResult {
  const _TableDiffResult({
    required this.summary,
    required this.conflictIssues,
    required this.newRowsByTable,
  });

  final ContentPackageDiffSummary summary;
  final List<ContentPackageIssue> conflictIssues;
  final Map<String, List<Map<String, Object?>>> newRowsByTable;
}

final class _PackageImportRejected implements Exception {
  const _PackageImportRejected(this.error);
  final DomainFailure error;
}

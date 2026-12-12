import 'dart:convert';

import 'package:drift/drift.dart';

import '../../shared/data/content_mapper.dart';
import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import '../../shared/domain/source_ref.dart';
import 'seed_package.dart';
import 'seed_package_loader.dart';

/// Additive-only v1 importer. Changed content under an existing stable ID is
/// rejected until an audited content-upgrade policy is agreed. Never REPLACE,
/// delete content, or write user tables. Each package is self-contained.
final class SeedImporter {
  SeedImporter(this.database, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final GeneratedDatabase database;
  final DateTime Function() _clock;
  static const _mapper = ContentMapper();

  Future<Result<SeedImportReceipt>> importPackage(SeedPackage package) async {
    final invalid = validatePackage(package);
    if (invalid != null) return Failure(invalid);
    try {
      final groups = canonicalTableRows(package);
      // The canonical payload includes human-review metadata as audit evidence.
      final payload = encodeCanonicalPayload(package, groups);
      final count = groups.values.fold<int>(0, (n, rows) => n + rows.length);
      return await database.transaction(() async {
        final previous = await database
            .customSelect(
              'SELECT payload_json FROM seed_imports WHERE package_id = ? AND version = ?',
              variables: [
                Variable<String>(package.packageId),
                Variable<int>(package.version),
              ],
            )
            .get();
        if (previous.isNotEmpty) {
          if (previous.single.read<String>('payload_json') != payload) {
            throw const _ImportRejected(
              DomainFailure(
                FailureKind.conflict,
                'seed.version_payload_changed',
              ),
            );
          }
          return Success(
            SeedImportReceipt(
              packageId: package.packageId,
              version: package.version,
              itemCount: count,
              alreadyImported: true,
            ),
          );
        }
        final newer = await database
            .customSelect(
              'SELECT version FROM seed_imports WHERE package_id = ? AND version > ? LIMIT 1',
              variables: [
                Variable<String>(package.packageId),
                Variable<int>(package.version),
              ],
            )
            .get();
        if (newer.isNotEmpty) {
          throw const _ImportRejected(
            DomainFailure(FailureKind.conflict, 'seed.downgrade_rejected'),
          );
        }
        final now = _clock().toUtc().millisecondsSinceEpoch;
        for (final group in groups.entries) {
          await _insertTableGroup(group.key, group.value, now);
        }
        await database.customStatement(
          'INSERT INTO seed_imports (package_id, version, payload_json, reviewed_by, review_reference, reviewed_at, imported_at, item_count) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          [
            package.packageId,
            package.version,
            payload,
            package.reviewedBy,
            package.reviewReference,
            package.reviewedAt.millisecondsSinceEpoch,
            now,
            count,
          ],
        );
        return Success(
          SeedImportReceipt(
            packageId: package.packageId,
            version: package.version,
            itemCount: count,
            alreadyImported: false,
          ),
        );
      });
    } on _ImportRejected catch (failure) {
      return Failure(failure.error);
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'seed.import_failed'),
      );
    }
  }

  static const _maxBindParamsPerStatement = 900;

  Future<void> _insertTableGroup(
    String table,
    List<Map<String, Object?>> rows,
    int now,
  ) async {
    if (rows.isEmpty) return;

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

    final toInsert = <Map<String, Object?>>[];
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
      if (existing != null) {
        if (row.entries.any((e) => existing[e.key] != e.value)) {
          throw const _ImportRejected(
            DomainFailure(
              FailureKind.conflict,
              'seed.existing_content_changed',
            ),
          );
        }
        continue;
      }
      toInsert.add(
        table == 'roots'
            ? <String, Object?>{...row, 'created_at': now, 'updated_at': now}
            : row,
      );
    }

    if (toInsert.isEmpty) return;
    await insertRowsChunked(database, table, toInsert);
  }

  /// Inserts [rows] into [table] using chunked multi-row `INSERT` statements
  /// respecting SQLite's bind-variable ceiling. Caller must hold a transaction.
  static Future<void> insertRowsChunked(
    GeneratedDatabase database,
    String table,
    List<Map<String, Object?>> rows,
  ) async {
    if (rows.isEmpty) return;

    final columns = rows.first.keys.toList(growable: false);
    final columnListSql = columns.join(', ');
    final singleRowPlaceholder =
        '(${List.filled(columns.length, '?').join(', ')})';
    final chunkSize = (_maxBindParamsPerStatement ~/ columns.length).clamp(
      1,
      rows.length,
    );

    for (var start = 0; start < rows.length; start += chunkSize) {
      final end = (start + chunkSize) > rows.length
          ? rows.length
          : start + chunkSize;
      final batchCount = end - start;
      final valuesPlaceholder = List.filled(
        batchCount,
        singleRowPlaceholder,
      ).join(', ');
      final args = <Object?>[];
      for (var i = start; i < end; i++) {
        final row = rows[i];
        for (final col in columns) {
          args.add(row[col]);
        }
      }
      await database.customStatement(
        'INSERT INTO $table ($columnListSql) VALUES $valuesPlaceholder',
        args,
      );
    }
  }

  static String encodeCanonicalPayload(
    SeedPackage package,
    Map<String, List<Map<String, Object?>>> groups,
  ) => jsonEncode({
    'packageId': package.packageId,
    'version': package.version,
    'reviewedBy': package.reviewedBy,
    'reviewReference': package.reviewReference,
    'reviewedAt': package.reviewedAt.toIso8601String(),
    'tables': groups,
  });

  static DomainFailure? validatePackage(SeedPackage package) {
    DomainFailure invalid(String key) =>
        DomainFailure(FailureKind.validation, key);
    if (package.packageId.trim().isEmpty || package.version <= 0) {
      return invalid('seed.invalid_manifest');
    }
    if (!package.approvedForRedistribution ||
        package.reviewedBy.trim().isEmpty ||
        package.reviewReference.trim().isEmpty) {
      return invalid('seed.review_required');
    }
    bool validIds(Iterable<String> ids) {
      final values = ids.toList();
      return values.every((id) => id.trim().isNotEmpty) &&
          values.toSet().length == values.length;
    }

    if (!validIds(package.roots.map((r) => r.id)) ||
        !validIds(package.affixes.map((a) => a.id)) ||
        !validIds(package.words.map((w) => w.id)) ||
        !validIds(package.examples.map((e) => e.id))) {
      return invalid('seed.invalid_or_duplicate_id');
    }
    final sourcesById = <String, String>{};
    final validatedInstances = Set<SourceRef>.identity();
    DomainFailure? validateSources(List<SourceRef> sources) {
      if (sources.isEmpty) return invalid('seed.source_or_license_missing');
      for (final source in sources) {
        if (validatedInstances.contains(source)) continue;
        final licenseName = (source.licenseName ?? '').trim();
        if (source.id.trim().isEmpty ||
            source.title.trim().isEmpty ||
            ((source.url ?? '').trim().isEmpty &&
                (source.locator ?? '').trim().isEmpty) ||
            licenseName.isEmpty) {
          return invalid('seed.source_or_license_missing');
        }
        if (SeedPackageLoader.requiresAttribution(licenseName) &&
            (source.attributionText ?? '').trim().isEmpty) {
          return invalid('seed.attribution_required');
        }
        final serialized = jsonEncode(_mapper.sourceToJson(source));
        if (sourcesById.containsKey(source.id) &&
            sourcesById[source.id] != serialized) {
          return invalid('seed.source_or_license_missing');
        }
        sourcesById[source.id] = serialized;
        validatedInstances.add(source);
      }
      return null;
    }

    for (final sources in [
      ...package.roots.map((r) => r.sources),
      ...package.affixes.map((a) => a.sources),
      ...package.words.map((w) => w.sources),
      ...package.components.map((c) => c.sources),
      ...package.examples.map((e) => e.sources),
    ]) {
      final failure = validateSources(sources);
      if (failure != null) {
        return failure;
      }
    }
    if (package.roots.any(
          (r) => [
            r.lemma,
            r.displayForm,
            r.language,
            r.meaning,
          ].any((s) => s.trim().isEmpty),
        ) ||
        package.affixes.any(
          (a) => a.form.trim().isEmpty || a.meaning.trim().isEmpty,
        ) ||
        package.words.any(
          (w) => [
            w.word,
            w.normalizedWord,
            w.definition,
          ].any((s) => s.trim().isEmpty),
        ) ||
        package.examples.any((e) => e.sentence.trim().isEmpty)) {
      return invalid('seed.required_text_missing');
    }
    final roots = package.roots.map((r) => r.id).toSet();
    final affixes = package.affixes.map((a) => a.id).toSet();
    final words = package.words.map((w) => w.id).toSet();
    final componentKeys = <(String, ComponentType, String, ComponentRole)>{};
    for (final component in package.components) {
      if (!words.contains(component.wordId) ||
          !(component.componentType == ComponentType.root ? roots : affixes)
              .contains(component.componentId)) {
        return invalid('seed.dangling_component');
      }
      if (!componentKeys.add((
        component.wordId,
        component.componentType,
        component.componentId,
        component.role,
      ))) {
        return invalid('seed.duplicate_component');
      }
      final confidence = component.confidence;
      if (confidence != null &&
          (!confidence.isFinite || confidence < 0 || confidence > 1)) {
        return invalid('seed.invalid_confidence');
      }
    }
    if (package.examples.any((e) => !words.contains(e.wordId))) {
      return invalid('seed.dangling_example');
    }
    return null;
  }

  static Map<String, List<Map<String, Object?>>> canonicalTableRows(
    SeedPackage package,
  ) {
    // Stable list ordering, including source IDs, makes equivalent packages
    // independent of the order in which their content records were supplied.
    // Cache single-source JSON by identity and precompute row sort keys once
    // (O(N) jsonEncode instead of O(N log N)) with identical canonical output.
    final singleSourceJsonCache = Map<SourceRef, String>.identity();
    String sources(List<SourceRef> values) {
      if (values.length == 1) {
        final single = values.first;
        return singleSourceJsonCache.putIfAbsent(
          single,
          () => _mapper.sourcesToJson(values),
        );
      }
      return _mapper.sourcesToJson(
        values.toList()..sort((a, b) => a.id.compareTo(b.id)),
      );
    }

    List<Map<String, Object?>> sorted(Iterable<Map<String, Object?>> values) {
      final keyed = [for (final row in values) (row, jsonEncode(row))];
      keyed.sort((a, b) => a.$2.compareTo(b.$2));
      return [for (final entry in keyed) entry.$1];
    }

    return {
      'roots': sorted(
        package.roots.map(
          (r) => <String, Object?>{
            'id': r.id,
            'lemma': r.lemma,
            'display_form': r.displayForm,
            'language': r.language,
            'meaning': r.meaning,
            'origin_note': r.originNote,
            'verification_status': r.verificationStatus.name,
            'source_refs': sources(r.sources),
          },
        ),
      ),
      'affixes': sorted(
        package.affixes.map(
          (a) => <String, Object?>{
            'id': a.id,
            'form': a.form,
            'kind': a.kind.name,
            'meaning': a.meaning,
            'verification_status': a.verificationStatus.name,
            'source_refs': sources(a.sources),
          },
        ),
      ),
      'words': sorted(
        package.words.map(
          (w) => <String, Object?>{
            'id': w.id,
            'word': w.word,
            'normalized_word': w.normalizedWord,
            'part_of_speech': w.partOfSpeech,
            'definition': w.definition,
            'translation': w.translation,
            'pronunciation_ref': w.pronunciationRef,
            'source_refs': sources(w.sources),
          },
        ),
      ),
      'word_components': sorted(
        package.components.map(
          (c) => <String, Object?>{
            'word_id': c.wordId,
            'component_type': c.componentType.name,
            'component_id': c.componentId,
            'role': c.role.name,
            'confidence': c.confidence,
            'source_refs': sources(c.sources),
          },
        ),
      ),
      'examples': sorted(
        package.examples.map(
          (e) => <String, Object?>{
            'id': e.id,
            'word_id': e.wordId,
            'sentence': e.sentence,
            'translation': e.translation,
            'source_refs': sources(e.sources),
          },
        ),
      ),
    };
  }
}

final class _ImportRejected implements Exception {
  const _ImportRejected(this.error);
  final DomainFailure error;
}

import 'dart:convert';

import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/application/content_package_use_cases.dart';
import 'package:etyra/features/content_import/data/drift_content_package_repository.dart';
import 'package:etyra/features/content_import/domain/content_package_models.dart';
import 'package:etyra/features/review/application/review_use_cases.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/review/data/drift_study_preferences_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/study/data/drift_study_repository.dart';
import 'package:etyra/features/study/domain/study_models.dart';
import 'package:flutter_test/flutter_test.dart';

T _value<T>(Result<T> result) => switch (result) {
  Success(:final value) => value,
  Failure(:final error) => fail(
    'Expected Success<$T>, got Failure(${error.kind}, ${error.messageKey})',
  ),
};

DomainFailure _failure<T>(Result<T> result, FailureKind expectedKind) =>
    switch (result) {
      Failure(:final error) => (() {
        expect(error.kind, expectedKind);
        return error;
      })(),
      Success(:final value) => fail(
        'Expected Failure($expectedKind), got Success($value)',
      ),
    };

Map<String, Object?> _makePackageMap({
  required String packageId,
  required int version,
  String reviewedBy = 'auditor-a',
  String reviewReference = 'AUDIT-ET10C-001',
  String reviewedAt = '2026-12-12T08:00:00Z',
  List<Map<String, Object?>>? sources,
  List<Map<String, Object?>>? roots,
  List<Map<String, Object?>>? affixes,
  List<Map<String, Object?>>? words,
  List<Map<String, Object?>>? components,
  List<Map<String, Object?>>? examples,
}) => {
  'format': 'etyra-seed-package',
  'formatVersion': 1,
  'packageId': packageId,
  'version': version,
  'review': {
    'reviewedBy': reviewedBy,
    'reviewReference': reviewReference,
    'reviewedAt': reviewedAt,
    'approvedForRedistribution': true,
  },
  'sources':
      sources ??
      [
        {
          'id': 'src-cc-by-sa',
          'title': 'Wiktionary Open Etymology',
          'url': 'https://example.invalid/wiktionary',
          'licenseName': 'CC BY-SA 4.0',
          'attributionText': 'Wiktionary Contributors (CC BY-SA 4.0)',
          'redistributionDecision': 'approved_for_redistribution',
        },
        {
          'id': 'src-cc0',
          'title': 'Core CC0 Lexicon',
          'url': 'https://example.invalid/cc0',
          'licenseName': 'CC0 1.0',
          'redistributionDecision': 'approved_for_redistribution',
        },
      ],
  'roots':
      roots ??
      [
        {
          'id': 'root.port',
          'lemma': 'port',
          'displayForm': 'port-',
          'language': 'Latin',
          'meaning': 'carry',
          'originNote': 'Latin portare',
          'reviewStatus': 'approved',
          'verificationStatus': 'verified',
          'sourceIds': ['src-cc0'],
        },
      ],
  'affixes':
      affixes ??
      [
        {
          'id': 'affix.ex',
          'form': 'ex-',
          'kind': 'prefix',
          'meaning': 'out of',
          'reviewStatus': 'approved',
          'verificationStatus': 'verified',
          'sourceIds': ['src-cc-by-sa'],
        },
      ],
  'words':
      words ??
      [
        {
          'id': 'word.export',
          'word': 'export',
          'normalizedWord': 'export',
          'partOfSpeech': 'v.',
          'definition': 'send goods out of a country',
          'translation': '出口；输出',
          'pronunciationRef': null,
          'reviewStatus': 'approved',
          'sourceIds': ['src-cc0', 'src-cc-by-sa'],
        },
      ],
  'components':
      components ??
      [
        {
          'wordId': 'word.export',
          'componentType': 'root',
          'componentId': 'root.port',
          'role': 'root',
          'confidence': 0.98,
          'reviewStatus': 'approved',
          'sourceIds': ['src-cc0'],
        },
        {
          'wordId': 'word.export',
          'componentType': 'affix',
          'componentId': 'affix.ex',
          'role': 'prefix',
          'confidence': 0.95,
          'reviewStatus': 'approved',
          'sourceIds': ['src-cc-by-sa'],
        },
      ],
  'examples':
      examples ??
      [
        {
          'id': 'ex.export.1',
          'wordId': 'word.export',
          'sentence': 'They export tea across Asia.',
          'translation': '他们向亚洲各地出口茶叶。',
          'reviewStatus': 'approved',
          'sourceIds': ['src-cc0'],
        },
      ],
};

Future<int> _count(AppDatabase db, String table) async =>
    (await db.customSelect('SELECT COUNT(*) AS n FROM $table').getSingle())
        .read<int>('n');

Future<List<Map<String, Object?>>> _snapshot(
  AppDatabase db,
  String sql,
) async => (await db.customSelect(sql).get()).map((r) => r.data).toList();

void main() {
  late AppDatabase db;
  late DateTime clockNow;
  late DriftContentPackageRepository repo;

  setUp(() {
    clockNow = DateTime.utc(2026, 12, 12, 10, 0, 0);
    db = AppDatabase(NativeDatabase.memory());
    repo = DriftContentPackageRepository(db, clock: () => clockNow);
  });

  tearDown(() async {
    await db.close();
  });

  test('listInstalledPackages returns empty on fresh DB and sorts multiple packages by imported_at DESC, package_id ASC, version DESC', () async {
    final listUseCase = ListInstalledContentPackages(repo);
    expect(_value(await listUseCase()), isEmpty);

    final importUseCase = ImportContentPackage(repo);

    // Import pack-b v1 at t0
    final packB1 = jsonEncode(
      _makePackageMap(
        packageId: 'pack-b',
        version: 1,
        roots: [
          {
            'id': 'root.b1',
            'lemma': 'duc',
            'displayForm': 'duc-',
            'language': 'Latin',
            'meaning': 'lead',
            'reviewStatus': 'approved',
            'verificationStatus': 'verified',
            'sourceIds': ['src-cc0'],
          },
        ],
        affixes: const [],
        words: const [],
        components: const [],
        examples: const [],
      ),
    );
    _value(await importUseCase(packB1));

    // Import pack-a v1 and pack-c v1 at the SAME timestamp t0 + 1m to test
    // tie-breaking by package_id ASC.
    clockNow = clockNow.add(const Duration(minutes: 1));
    final packC1 = jsonEncode(
      _makePackageMap(
        packageId: 'pack-c',
        version: 1,
        roots: [
          {
            'id': 'root.c1',
            'lemma': 'spec',
            'displayForm': 'spec-',
            'language': 'Latin',
            'meaning': 'look',
            'reviewStatus': 'approved',
            'verificationStatus': 'verified',
            'sourceIds': ['src-cc0'],
          },
        ],
        affixes: const [],
        words: const [],
        components: const [],
        examples: const [],
      ),
    );
    final packA1 = jsonEncode(
      _makePackageMap(
        packageId: 'pack-a',
        version: 1,
        roots: [
          {
            'id': 'root.a1',
            'lemma': 'act',
            'displayForm': 'act-',
            'language': 'Latin',
            'meaning': 'do',
            'reviewStatus': 'approved',
            'verificationStatus': 'verified',
            'sourceIds': ['src-cc0'],
          },
        ],
        affixes: const [],
        words: const [],
        components: const [],
        examples: const [],
      ),
    );
    _value(await importUseCase(packC1));
    _value(await importUseCase(packA1));

    // Upgrade pack-a to v2 at same timestamp to test version DESC tie-break.
    final packA2 = jsonEncode(
      _makePackageMap(
        packageId: 'pack-a',
        version: 2,
        roots: [
          {
            'id': 'root.a1',
            'lemma': 'act',
            'displayForm': 'act-',
            'language': 'Latin',
            'meaning': 'do',
            'reviewStatus': 'approved',
            'verificationStatus': 'verified',
            'sourceIds': ['src-cc0'],
          },
          {
            'id': 'root.a2',
            'lemma': 'fer',
            'displayForm': 'fer-',
            'language': 'Latin',
            'meaning': 'bear',
            'reviewStatus': 'approved',
            'verificationStatus': 'verified',
            'sourceIds': ['src-cc0'],
          },
        ],
        affixes: const [],
        words: const [],
        components: const [],
        examples: const [],
      ),
    );
    _value(await importUseCase(packA2));

    final installed = _value(await listUseCase());
    expect(installed.map((p) => (p.packageId, p.version)).toList(), [
      ('pack-a', 2),
      ('pack-a', 1),
      ('pack-c', 1),
      ('pack-b', 1),
    ]);
    expect(installed.first.importedAt.isUtc, isTrue);
    expect(installed.first.reviewedAt.isUtc, isTrue);
    expect(installed.first.itemCount, 2);
    expect(installed.first.reviewedBy, 'auditor-a');
    expect(installed.first.reviewReference, 'AUDIT-ET10C-001');
  });

  test('brand-new package inspect writes nothing, import commits atomically, and re-import is 100% idempotent', () async {
    final rawJson = jsonEncode(
      _makePackageMap(packageId: 'etyra-core', version: 1),
    );
    final inspectUseCase = InspectContentPackage(repo);
    final importUseCase = ImportContentPackage(repo);

    // 1. Read-only inspect on empty DB.
    final inspection = _value(await inspectUseCase(rawJson));
    expect(inspection.status, ContentPackageStatus.newPackage);
    expect(inspection.canImport, isTrue);
    expect(inspection.issues, isEmpty);
    expect(inspection.packageId, 'etyra-core');
    expect(inspection.version, 1);
    expect(inspection.installedVersion, isNull);
    expect(inspection.reviewedBy, 'auditor-a');
    expect(inspection.reviewReference, 'AUDIT-ET10C-001');
    expect(inspection.reviewedAt, DateTime.utc(2026, 12, 12, 8, 0, 0));
    expect(inspection.payloadSha256, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(inspection.sources, const [
      ContentPackageSourceSummary(
        sourceName: 'Core CC0 Lexicon',
        licenseName: 'CC0 1.0',
      ),
      ContentPackageSourceSummary(
        sourceName: 'Wiktionary Open Etymology',
        licenseName: 'CC BY-SA 4.0',
        attributionText: 'Wiktionary Contributors (CC BY-SA 4.0)',
      ),
    ]);
    expect(
      inspection.diff,
      const ContentPackageDiffSummary(
        newRoots: 1,
        newAffixes: 1,
        newWords: 1,
        newComponents: 2,
        newExamples: 1,
      ),
    );
    expect(inspection.diff.totalNewItems, 6);
    expect(inspection.diff.totalUnchangedItems, 0);
    expect(inspection.diff.totalPackageItems, 6);

    // Verify zero DB writes during inspect.
    for (final table in [
      'roots',
      'affixes',
      'words',
      'word_components',
      'examples',
      'seed_imports',
    ]) {
      expect(await _count(db, table), 0, reason: table);
    }

    // 2. Single-transaction import.
    final receipt1 = _value(await importUseCase(rawJson));
    expect(receipt1.alreadyImported, isFalse);
    expect(receipt1.packageId, 'etyra-core');
    expect(receipt1.version, 1);
    expect(receipt1.payloadSha256, inspection.payloadSha256);
    expect(receipt1.appliedDiff, inspection.diff);

    expect(await _count(db, 'roots'), 1);
    expect(await _count(db, 'affixes'), 1);
    expect(await _count(db, 'words'), 1);
    expect(await _count(db, 'word_components'), 2);
    expect(await _count(db, 'examples'), 1);
    expect(await _count(db, 'seed_imports'), 1);

    // 3. Re-inspect reports alreadyImported with all items unchanged.
    final reinspect = _value(await inspectUseCase(rawJson));
    expect(reinspect.status, ContentPackageStatus.alreadyImported);
    expect(reinspect.canImport, isTrue);
    expect(reinspect.installedVersion, 1);
    expect(reinspect.diff.totalNewItems, 0);
    expect(reinspect.diff.totalUnchangedItems, 6);
    expect(reinspect.diff.conflictCount, 0);
    expect(reinspect.issues, isEmpty);

    // 4. Re-import is 100% idempotent.
    final receipt2 = _value(await importUseCase(rawJson));
    expect(receipt2.alreadyImported, isTrue);
    expect(receipt2.payloadSha256, receipt1.payloadSha256);
    expect(receipt2.appliedDiff.totalNewItems, 0);
    expect(receipt2.appliedDiff.totalUnchangedItems, 6);
    expect(await _count(db, 'seed_imports'), 1);
  });

  test('v2 incremental upgrade package distinguishes unchanged vs new items accurately and overlays additively', () async {
    final v1Json = jsonEncode(
      _makePackageMap(packageId: 'etyra-core', version: 1),
    );
    _value(await ImportContentPackage(repo)(v1Json));

    final v2Map = _makePackageMap(packageId: 'etyra-core', version: 2);
    (v2Map['roots']! as List).add({
      'id': 'root.duc',
      'lemma': 'duc',
      'displayForm': 'duc-',
      'language': 'Latin',
      'meaning': 'lead',
      'reviewStatus': 'approved',
      'verificationStatus': 'verified',
      'sourceIds': ['src-cc0'],
    });
    (v2Map['words']! as List).add({
      'id': 'word.produce',
      'word': 'produce',
      'normalizedWord': 'produce',
      'partOfSpeech': 'v.',
      'definition': 'bring forward or create',
      'translation': '生产；产生',
      'pronunciationRef': null,
      'reviewStatus': 'approved',
      'sourceIds': ['src-cc0'],
    });
    (v2Map['components']! as List).add({
      'wordId': 'word.produce',
      'componentType': 'root',
      'componentId': 'root.duc',
      'role': 'root',
      'confidence': 0.96,
      'reviewStatus': 'approved',
      'sourceIds': ['src-cc0'],
    });
    final v2Json = jsonEncode(v2Map);

    final inspected = _value(await InspectContentPackage(repo)(v2Json));
    expect(inspected.status, ContentPackageStatus.upgrade);
    expect(inspected.canImport, isTrue);
    expect(inspected.installedVersion, 1);
    expect(inspected.version, 2);
    expect(
      inspected.diff,
      const ContentPackageDiffSummary(
        newRoots: 1,
        unchangedRoots: 1,
        newAffixes: 0,
        unchangedAffixes: 1,
        newWords: 1,
        unchangedWords: 1,
        newComponents: 1,
        unchangedComponents: 2,
        newExamples: 0,
        unchangedExamples: 1,
      ),
    );
    expect(inspected.diff.totalNewItems, 3);
    expect(inspected.diff.totalUnchangedItems, 6);

    final receipt = _value(await ImportContentPackage(repo)(v2Json));
    expect(receipt.alreadyImported, isFalse);
    expect(receipt.appliedDiff, inspected.diff);

    expect(await _count(db, 'roots'), 2);
    expect(await _count(db, 'words'), 2);
    expect(await _count(db, 'word_components'), 3);
    expect(await _count(db, 'seed_imports'), 2);
  });

  test('blocks versionPayloadConflict, downgradeRejected, and contentConflict fail-closed with zero writes', () async {
    final v2Json = jsonEncode(
      _makePackageMap(packageId: 'etyra-core', version: 2),
    );
    _value(await ImportContentPackage(repo)(v2Json));

    // 1. Same (packageId, version) with different payload -> versionPayloadConflict.
    final alteredSameVersion = _makePackageMap(
      packageId: 'etyra-core',
      version: 2,
      reviewedBy: 'different-auditor',
    );
    final alteredJson = jsonEncode(alteredSameVersion);
    final sameVerInspect = _value(
      await InspectContentPackage(repo)(alteredJson),
    );
    expect(sameVerInspect.status, ContentPackageStatus.versionPayloadConflict);
    expect(sameVerInspect.canImport, isFalse);
    expect(sameVerInspect.installedVersion, 2);
    expect(sameVerInspect.issues, const [
      ContentPackageIssue(
        path: 'packageId',
        code: 'seed.version_payload_changed',
      ),
    ]);
    expect(
      _failure(
        await ImportContentPackage(repo)(alteredJson),
        FailureKind.conflict,
      ).messageKey,
      'seed.version_payload_changed',
    );

    // 2. Lower version (v1) when v2 is already installed -> downgradeRejected.
    final v1Json = jsonEncode(
      _makePackageMap(packageId: 'etyra-core', version: 1),
    );
    final downgradeInspect = _value(await InspectContentPackage(repo)(v1Json));
    expect(downgradeInspect.status, ContentPackageStatus.downgradeRejected);
    expect(downgradeInspect.canImport, isFalse);
    expect(downgradeInspect.installedVersion, 2);
    expect(downgradeInspect.issues, const [
      ContentPackageIssue(path: 'version', code: 'seed.downgrade_rejected'),
    ]);
    expect(
      _failure(
        await ImportContentPackage(repo)(v1Json),
        FailureKind.conflict,
      ).messageKey,
      'seed.downgrade_rejected',
    );

    // 3. New packageId modifying an existing stable ID field -> contentConflict.
    final conflictingMap = _makePackageMap(
      packageId: 'etyra-addon',
      version: 1,
      roots: [
        {
          'id': 'root.port',
          'lemma': 'port',
          'displayForm': 'port-',
          'language': 'Latin',
          'meaning': 'MUTATED MEANING',
          'originNote': 'Latin portare',
          'reviewStatus': 'approved',
          'verificationStatus': 'verified',
          'sourceIds': ['src-cc0'],
        },
        {
          'id': 'root.new',
          'lemma': 'mit',
          'displayForm': 'mit-',
          'language': 'Latin',
          'meaning': 'send',
          'reviewStatus': 'approved',
          'verificationStatus': 'verified',
          'sourceIds': ['src-cc0'],
        },
      ],
      affixes: const [],
      words: const [],
      components: const [],
      examples: const [],
    );
    final conflictJson = jsonEncode(conflictingMap);
    final conflictInspect = _value(
      await InspectContentPackage(repo)(conflictJson),
    );
    expect(conflictInspect.status, ContentPackageStatus.contentConflict);
    expect(conflictInspect.canImport, isFalse);
    expect(conflictInspect.diff.conflictCount, 1);
    expect(conflictInspect.diff.newRoots, 1);
    expect(conflictInspect.issues, const [
      ContentPackageIssue(
        path: 'root:root.port',
        code: 'seed.existing_content_changed',
      ),
    ]);
    expect(
      _failure(
        await ImportContentPackage(repo)(conflictJson),
        FailureKind.conflict,
      ).messageKey,
      'seed.existing_content_changed',
    );

    // Confirm zero new rows or receipts were written by any rejected attempt.
    expect(await _count(db, 'roots'), 1);
    expect(await _count(db, 'seed_imports'), 1);
  });

  test('rejects malformed JSON, fake xlsx text, candidate_only, unverified, unapproved redistribution, missing CC BY attribution, and dangling refs', () async {
    final cases = <(String name, String json, String expectedCode)>[
      ('malformed JSON', '{not valid json', 'seed.malformed_json'),
      (
        'fake xlsx payload',
        'PK\x03\x04fake-xlsx-content',
        'seed.malformed_json',
      ),
      (
        'candidate_only record',
        jsonEncode(() {
          final m = _makePackageMap(packageId: 'bad-1', version: 1);
          ((m['words']! as List).first as Map)['reviewStatus'] =
              'candidate_only';
          return m;
        }()),
        'seed.record_not_approved',
      ),
      (
        'unverified root',
        jsonEncode(() {
          final m = _makePackageMap(packageId: 'bad-2', version: 1);
          ((m['roots']! as List).first as Map)['verificationStatus'] =
              'unverified';
          return m;
        }()),
        'seed.record_not_verified',
      ),
      (
        'unapproved redistribution source',
        jsonEncode(() {
          final m = _makePackageMap(packageId: 'bad-3', version: 1);
          ((m['sources']! as List).first as Map)['redistributionDecision'] =
              'internal_only';
          return m;
        }()),
        'seed.source_not_redistributable',
      ),
      (
        'CC BY-SA missing attributionText',
        jsonEncode(() {
          final m = _makePackageMap(packageId: 'bad-4', version: 1);
          ((m['sources']! as List).first as Map).remove('attributionText');
          return m;
        }()),
        'seed.attribution_required',
      ),
      (
        'dangling component reference',
        jsonEncode(() {
          final m = _makePackageMap(packageId: 'bad-5', version: 1);
          (m['components']! as List).add({
            'wordId': 'word.export',
            'componentType': 'root',
            'componentId': 'root.does-not-exist',
            'role': 'root',
            'confidence': 0.8,
            'reviewStatus': 'approved',
            'sourceIds': ['src-cc0'],
          });
          return m;
        }()),
        'seed.dangling_component',
      ),
    ];

    for (final (name, payload, expectedCode) in cases) {
      final inspected = _value(await InspectContentPackage(repo)(payload));
      expect(inspected.status, ContentPackageStatus.invalid, reason: name);
      expect(inspected.canImport, isFalse, reason: name);
      expect(
        inspected.issues.any((i) => i.code == expectedCode),
        isTrue,
        reason: '$name issues=${inspected.issues}',
      );
      expect(
        _failure(
          await ImportContentPackage(repo)(payload),
          FailureKind.validation,
        ).messageKey,
        expectedCode,
        reason: name,
      );
    }

    // Zero writes across all content tables and seed_imports.
    for (final table in [
      'roots',
      'affixes',
      'words',
      'word_components',
      'examples',
      'seed_imports',
    ]) {
      expect(await _count(db, table), 0, reason: table);
    }
  });

  test(
    'never modifies any of the 7 user tables during inspect or additive import',
    () async {
      // Seed initial content package so we can create realistic user progress.
      final baseJson = jsonEncode(
        _makePackageMap(packageId: 'etyra-base', version: 1),
      );
      _value(await ImportContentPackage(repo)(baseJson));

      // Populate ALL 7 user tables:
      // 1. study_preferences
      _value(
        await UpdateStudyPreferences(
          DriftStudyPreferencesRepository(db, clock: () => clockNow),
        )(StudyPreferences.defaults.copyWith(dailyNewLimit: 25)),
      );
      // 2-4. study_sessions, study_session_items, study_logs
      final studyRepo = DriftStudyRepository(db, clock: () => clockNow);
      final started = _value(
        await studyRepo.startStudySession(
          StudyMode.roots,
          contentIds: const ['root.port'],
        ),
      );
      _value(
        await studyRepo.submitAnswer(
          AnswerInput(
            sessionId: started.session!.id,
            itemId: 'root.port',
            rating: AnswerRating.recalled,
            responseMilliseconds: 500,
          ),
        ),
      );
      // 5-7. learning_states, review_logs, fsrs_parameter_profiles
      _value(
        await SubmitReviewRating(
          DriftReviewRepository(db, clock: () => clockNow),
        )(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'word.export',
            rating: FsrsRating.good,
            localUtcOffset: const Duration(hours: 8),
          ),
        ),
      );

      final userQueries = <String, String>{
        'learning_states':
            'SELECT * FROM learning_states ORDER BY content_type, content_id',
        'study_sessions': 'SELECT * FROM study_sessions ORDER BY id',
        'study_session_items': 'SELECT * FROM study_session_items ORDER BY session_id, position, item_id',
        'study_logs': 'SELECT * FROM study_logs ORDER BY id',
        'review_logs': 'SELECT * FROM review_logs ORDER BY id',
        'fsrs_parameter_profiles':
            'SELECT * FROM fsrs_parameter_profiles ORDER BY id',
        'study_preferences': 'SELECT * FROM study_preferences ORDER BY key',
      };

      final before = <String, List<Map<String, Object?>>>{};
      for (final entry in userQueries.entries) {
        final rows = await _snapshot(db, entry.value);
        expect(rows, isNotEmpty, reason: 'Expected ${entry.key} populated');
        before[entry.key] = rows;
      }

      // Inspect & import a brand-new expansion package.
      final addonJson = jsonEncode(
        _makePackageMap(
          packageId: 'etyra-expansion',
          version: 1,
          roots: [
            {
              'id': 'root.spect',
              'lemma': 'spect',
              'displayForm': 'spect-',
              'language': 'Latin',
              'meaning': 'look',
              'reviewStatus': 'approved',
              'verificationStatus': 'verified',
              'sourceIds': ['src-cc0'],
            },
          ],
          affixes: const [],
          words: [
            {
              'id': 'word.inspect',
              'word': 'inspect',
              'normalizedWord': 'inspect',
              'partOfSpeech': 'v.',
              'definition': 'look closely at',
              'translation': '检查',
              'reviewStatus': 'approved',
              'sourceIds': ['src-cc0'],
            },
          ],
          components: [
            {
              'wordId': 'word.inspect',
              'componentType': 'root',
              'componentId': 'root.spect',
              'role': 'root',
              'confidence': 0.99,
              'reviewStatus': 'approved',
              'sourceIds': ['src-cc0'],
            },
          ],
          examples: const [],
        ),
      );

      expect(
        _value(await InspectContentPackage(repo)(addonJson)).canImport,
        isTrue,
      );
      expect(
        _value(await ImportContentPackage(repo)(addonJson)).alreadyImported,
        isFalse,
      );
      expect(await _count(db, 'words'), 2);

      // Assert byte-for-byte row equality on ALL 7 user tables.
      for (final entry in userQueries.entries) {
        expect(
          await _snapshot(db, entry.value),
          equals(before[entry.key]),
          reason: '${entry.key} must never be modified by content import',
        );
      }
    },
  );

  test('mid-transaction SQLite failure rolls back every content table and seed_imports atomically', () async {
    final rawJson = jsonEncode(
      _makePackageMap(packageId: 'etyra-atomic', version: 1),
    );

    // `examples` is inserted AFTER `roots`, `affixes`, `words`, and
    // `word_components` inside the single transaction.
    await db.customStatement(
      "CREATE TRIGGER fail_example_insert BEFORE INSERT ON examples "
      "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
    );

    final failure = _failure(
      await ImportContentPackage(repo)(rawJson),
      FailureKind.storage,
    );
    expect(failure.messageKey, 'seed.import_failed');

    for (final table in [
      'roots',
      'affixes',
      'words',
      'word_components',
      'examples',
      'seed_imports',
    ]) {
      expect(
        await _count(db, table),
        0,
        reason: '$table should be rolled back completely',
      );
    }

    // Drop trigger and confirm retry commits cleanly.
    await db.customStatement('DROP TRIGGER fail_example_insert');
    final retry = _value(await ImportContentPackage(repo)(rawJson));
    expect(retry.alreadyImported, isFalse);
    expect(await _count(db, 'roots'), 1);
    expect(await _count(db, 'examples'), 1);
    expect(await _count(db, 'seed_imports'), 1);
  });
}

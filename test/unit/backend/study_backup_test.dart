import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/backup/application/study_backup_use_cases.dart';
import 'package:etyra/features/backup/data/drift_study_backup_repository.dart';
import 'package:etyra/features/backup/domain/study_backup_models.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/review/application/fsrs_optimization_use_cases.dart';
import 'package:etyra/features/review/application/review_use_cases.dart';
import 'package:etyra/features/review/data/dart_fsrs_engine_adapter.dart';
import 'package:etyra/features/review/data/drift_fsrs_optimization_repository.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/review/data/drift_study_preferences_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/study/data/drift_study_repository.dart';
import 'package:etyra/features/study/domain/study_models.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_test_support.dart';

T _value<T>(Result<T> result) {
  expect(result, isA<Success<T>>());
  return (result as Success<T>).value;
}

DomainFailure _failure<T>(Result<T> result, FailureKind kind) {
  expect(result, isA<Failure<T>>());
  final error = (result as Failure<T>).error;
  expect(error.kind, kind);
  return error;
}

Object? _canonicalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k as String).toList()..sort();
    return <String, Object?>{for (final k in keys) k: _canonicalize(value[k])};
  }
  if (value is List) {
    return [for (final item in value) _canonicalize(item)];
  }
  return value;
}

/// Recomputes `payloadSha256` after test mutations so checksum passes when
/// testing schema, conflict, or unsupported-scheduler gates specifically.
String _resign(Map<String, dynamic> envelope) {
  final canonicalPayload = _canonicalize(envelope['payload']);
  envelope['payloadSha256'] = sha256
      .convert(utf8.encode(jsonEncode(canonicalPayload)))
      .toString();
  return jsonEncode(envelope);
}

Future<void> _seedSampleCatalog(AppDatabase db, DateTime now) async {
  final source = SourceRef(
    id: 'src-cc0',
    title: 'TEST_ONLY_SOURCE_TITLE',
    url: 'https://example.invalid/cc0',
    licenseName: 'CC0 1.0',
  );
  final receipt = await SeedImporter(db, clock: () => now).importPackage(
    SeedPackage(
      packageId: 'test-pack',
      version: 1,
      reviewedBy: 'tester',
      reviewReference: 'TEST_REF',
      reviewedAt: now,
      approvedForRedistribution: true,
      roots: [
        Root(
          id: 'root-port',
          lemma: 'port',
          displayForm: 'port',
          language: 'la',
          meaning: 'carry',
          originNote: 'SECRET_ORIGIN_NOTE',
          verificationStatus: VerificationStatus.verified,
          sources: [source],
        ),
        Root(
          id: 'root-unstudied',
          lemma: 'duc',
          displayForm: 'duc',
          language: 'la',
          meaning: 'SECRET_ROOT_MEANING_DO_NOT_EXPORT',
          originNote: 'SECRET_UNSTUDIED_ORIGIN',
          verificationStatus: VerificationStatus.verified,
          sources: [source],
        ),
      ],
      words: [
        Word(
          id: 'word-export',
          word: 'export',
          normalizedWord: 'export',
          partOfSpeech: 'v.',
          definition: 'SECRET_WORD_DEFINITION_DO_NOT_EXPORT',
          translation: 'SECRET_ZH_TRANSLATION',
          sources: [source],
        ),
        Word(
          id: 'word-import',
          word: 'import',
          normalizedWord: 'import',
          partOfSpeech: 'v.',
          definition: 'SECRET_IMPORT_DEFINITION',
          translation: '导入释义',
          sources: [source],
        ),
      ],
      components: [
        WordComponent(
          wordId: 'word-export',
          componentType: ComponentType.root,
          componentId: 'root-port',
          role: ComponentRole.root,
          confidence: 0.95,
          sources: [source],
        ),
      ],
      examples: [
        ExampleSentence(
          id: 'ex-1',
          wordId: 'word-export',
          sentence: 'SECRET_EXAMPLE_SENTENCE_DO_NOT_EXPORT',
          translation: '例句翻译',
          sources: [source],
        ),
      ],
    ),
  );
  expect(receipt, isA<Success<SeedImportReceipt>>());
}

Future<void> _populateRichUserData(AppDatabase db, DateTime t0) async {
  // 1. Preferences
  final prefsRepo = DriftStudyPreferencesRepository(db, clock: () => t0);
  _value(
    await UpdateStudyPreferences(prefsRepo)(
      StudyPreferences.defaults.copyWith(
        dailyNewLimit: 20,
        desiredRetention: 0.88,
        ratingMode: ReviewRatingMode.twoKey,
      ),
    ),
  );

  // 2. v0.1 study session + study_session_items + study_logs
  final studyRepo = DriftStudyRepository(db, clock: () => t0);
  final started = _value(
    await studyRepo.startStudySession(
      StudyMode.roots,
      contentIds: const ['root-port'],
    ),
  );
  _value(
    await studyRepo.submitAnswer(
      AnswerInput(
        sessionId: started.session!.id,
        itemId: 'root-port',
        rating: AnswerRating.recalled,
        responseMilliseconds: 450,
      ),
    ),
  );

  // 3. v0.2 FSRS review_logs + learning_states + fsrs_parameter_profiles
  final reviewRepo = DriftReviewRepository(db, clock: () => t0);
  _value(
    await SubmitReviewRating(reviewRepo)(
      ReviewSubmissionInput(
        contentType: ContentType.word,
        contentId: 'word-export',
        rating: FsrsRating.good,
        usedHint: true,
        responseMilliseconds: 920,
        localUtcOffset: const Duration(hours: 8),
      ),
    ),
  );
}

Future<int> _tableCount(AppDatabase db, String table) async =>
    (await db.customSelect('SELECT COUNT(*) AS n FROM $table').getSingle())
        .read<int>('n');

void main() {
  final t0 = DateTime.utc(2026, 12, 6, 5, 0);

  test(
    'empty database exports valid backup and imports idempotently',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftStudyBackupRepository(db, clock: () => t0);

      final exported = _value(await ExportStudyBackup(repo)());
      expect(exported.counts, StudyBackupCounts.empty);
      expect(exported.payloadSha256, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(exported.exportedAtUtc, t0);

      final inspected = _value(await InspectStudyBackup(repo)(exported.json));
      expect(inspected.isValid, isTrue);
      expect(inspected.issues, isEmpty);
      expect(inspected.payloadSha256, exported.payloadSha256);
      expect(inspected.incomingCounts, StudyBackupCounts.empty);

      final receipt = _value(await ImportStudyBackup(repo)(exported.json));
      expect(receipt.alreadyApplied, isTrue);
      expect(receipt.applied.totalChanges, 0);
    },
  );

  test('export excludes all vocabulary text, inspect writes nothing, import restores & is 100% idempotent', () async {
    allowIntentionalMultipleDatabases();
    final sourceDb = AppDatabase(NativeDatabase.memory());
    final targetDb = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await sourceDb.close();
      await targetDb.close();
    });

    await _seedSampleCatalog(sourceDb, t0);
    await _populateRichUserData(sourceDb, t0);
    await _seedSampleCatalog(targetDb, t0);

    final sourceBackup = DriftStudyBackupRepository(sourceDb, clock: () => t0);
    final targetBackup = DriftStudyBackupRepository(targetDb, clock: () => t0);

    final exported = _value(await ExportStudyBackup(sourceBackup)());
    expect(exported.counts.learningStates, 2);
    expect(exported.counts.studySessions, 1);
    expect(exported.counts.studySessionItems, 1);
    expect(exported.counts.studyLogs, 1);
    expect(exported.counts.reviewLogs, 1);
    expect(exported.counts.fsrsParameterProfiles, 1);
    expect(exported.counts.studyPreferences, 11);

    // Verify zero vocabulary content tables or seed payload_json leaked.
    for (final forbidden in [
      'SECRET_ROOT_MEANING_DO_NOT_EXPORT',
      'SECRET_ORIGIN_NOTE',
      'SECRET_WORD_DEFINITION_DO_NOT_EXPORT',
      'SECRET_ZH_TRANSLATION',
      'SECRET_EXAMPLE_SENTENCE_DO_NOT_EXPORT',
      'TEST_ONLY_SOURCE_TITLE',
    ]) {
      expect(exported.json, isNot(contains(forbidden)));
    }
    final parsedEnvelope = jsonDecode(exported.json) as Map<String, dynamic>;
    expect(parsedEnvelope['contentPackageRefs'], [
      {'packageId': 'test-pack', 'version': 1},
    ]);

    // Inspect on targetDb must be strictly read-only.
    final inspected = _value(
      await InspectStudyBackup(targetBackup)(exported.json),
    );
    expect(inspected.isValid, isTrue);
    expect(inspected.preview.newLearningStates, 2);
    expect(inspected.preview.newStudySessions, 1);
    expect(inspected.preview.newStudySessionItems, 1);
    expect(inspected.preview.newStudyLogs, 1);
    expect(inspected.preview.newReviewLogs, 1);
    expect(inspected.preview.newProfiles, 1);
    expect(inspected.preview.updatedPreferences, 11);
    expect(inspected.preview.missingContentCount, 0);
    expect(await _tableCount(targetDb, 'learning_states'), 0);
    expect(await _tableCount(targetDb, 'review_logs'), 0);
    expect(await _tableCount(targetDb, 'study_preferences'), 0);

    // First import applies everything cleanly.
    final first = _value(await ImportStudyBackup(targetBackup)(exported.json));
    expect(first.alreadyApplied, isFalse);
    expect(first.applied, inspected.preview);
    expect(await _tableCount(targetDb, 'learning_states'), 2);
    expect(await _tableCount(targetDb, 'review_logs'), 1);
    expect(await _tableCount(targetDb, 'study_sessions'), 1);
    expect(await _tableCount(targetDb, 'study_session_items'), 1);
    expect(await _tableCount(targetDb, 'study_logs'), 1);
    expect(await _tableCount(targetDb, 'fsrs_parameter_profiles'), 1);
    expect(await _tableCount(targetDb, 'study_preferences'), 11);

    // Second import of identical backup is 100% idempotent.
    final repeat = _value(await ImportStudyBackup(targetBackup)(exported.json));
    expect(repeat.alreadyApplied, isTrue);
    expect(repeat.applied.totalChanges, 0);
    expect(repeat.applied.skippedIdentical, exported.counts.total);
    expect(await _tableCount(targetDb, 'review_logs'), 1);
  });

  test('rejects malformed JSON, tampered SHA-256, unsupported versions, unknown fields, and bad preferences with zero writes', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = DriftStudyBackupRepository(db, clock: () => t0);
    final base = _value(await repo.exportBackup()).json;

    // 1. Malformed JSON
    final malformedInspect = _value(await repo.inspectBackup('{broken'));
    expect(malformedInspect.isValid, isFalse);
    expect(
      _failure(
        await repo.importBackup('{broken'),
        FailureKind.validation,
      ).messageKey,
      'backup.malformed_json',
    );

    // 2. Tampered payload (SHA-256 mismatch)
    final tampered = jsonDecode(base) as Map<String, dynamic>;
    (tampered['payload']['studyPreferences'] as List).add({
      'key': 'daily_new_limit',
      'value': '25',
      'valueType': 'int',
      'updatedAt': 1000,
    });
    final tamperedJson = jsonEncode(tampered);
    expect(_value(await repo.inspectBackup(tamperedJson)).isValid, isFalse);
    expect(
      _failure(
        await repo.importBackup(tamperedJson),
        FailureKind.validation,
      ).messageKey,
      'backup.checksum_mismatch',
    );

    // 3. Unsupported formatVersion & schemaVersion
    final badFormatVer = jsonDecode(base) as Map<String, dynamic>
      ..['formatVersion'] = 99;
    expect(
      _failure(
        await repo.importBackup(jsonEncode(badFormatVer)),
        FailureKind.unsupported,
      ).messageKey,
      'backup.unsupported_format_version',
    );

    final badSchemaVer = jsonDecode(base) as Map<String, dynamic>
      ..['schemaVersion'] = 99;
    expect(
      _failure(
        await repo.importBackup(jsonEncode(badSchemaVer)),
        FailureKind.unsupported,
      ).messageKey,
      'backup.unsupported_schema_version',
    );

    // 4. Unknown top-level field
    final extraField = jsonDecode(base) as Map<String, dynamic>
      ..['unexpectedField'] = true;
    expect(
      _failure(
        await repo.importBackup(jsonEncode(extraField)),
        FailureKind.validation,
      ).messageKey,
      'backup.unknown_field',
    );

    // 5. Non-allowlisted preference key (even with valid re-signed SHA-256)
    final badPref = jsonDecode(base) as Map<String, dynamic>;
    (badPref['payload']['studyPreferences'] as List).add({
      'key': 'evil_unknown_pref',
      'value': '1',
      'valueType': 'string',
      'updatedAt': 1000,
    });
    expect(
      _failure(
        await repo.importBackup(_resign(badPref)),
        FailureKind.validation,
      ).messageKey,
      'backup.invalid_preference',
    );

    expect(await _tableCount(db, 'study_preferences'), 0);
    expect(await _tableCount(db, 'learning_states'), 0);
  });

  test('rejects immutable same-ID different-payload conflicts and divergent learning_states; merges monotonic progress & newer preferences', () async {
    allowIntentionalMultipleDatabases();
    final sourceDb = AppDatabase(NativeDatabase.memory());
    final targetDb = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await sourceDb.close();
      await targetDb.close();
    });

    await _seedSampleCatalog(sourceDb, t0);
    await _populateRichUserData(sourceDb, t0);
    await _seedSampleCatalog(targetDb, t0);

    final sourceRepo = DriftStudyBackupRepository(sourceDb, clock: () => t0);
    final targetRepo = DriftStudyBackupRepository(targetDb, clock: () => t0);

    // Initial restore into targetDb.
    final v1Backup = _value(await sourceRepo.exportBackup()).json;
    _value(await targetRepo.importBackup(v1Backup));

    // 1. Immutable review_log same ID with altered rating -> Conflict!
    final conflictLog = jsonDecode(v1Backup) as Map<String, dynamic>;
    (conflictLog['payload']['reviewLogs'][0] as Map)['rating'] = 'again';
    final conflictJson = _resign(conflictLog);
    final conflictInspect = _value(
      await targetRepo.inspectBackup(conflictJson),
    );
    expect(conflictInspect.isValid, isFalse);
    expect(conflictInspect.preview.conflictCount, 1);
    expect(
      _failure(
        await targetRepo.importBackup(conflictJson),
        FailureKind.conflict,
      ).messageKey,
      'backup.record_conflict',
    );

    // 2. Monotonic progress on sourceDb (2nd review + newer preference) -> merges cleanly!
    final t1 = t0.add(const Duration(minutes: 15));
    _value(
      await SubmitReviewRating(
        DriftReviewRepository(sourceDb, clock: () => t1),
      )(
        ReviewSubmissionInput(
          contentType: ContentType.word,
          contentId: 'word-export',
          rating: FsrsRating.good,
          localUtcOffset: const Duration(hours: 8),
        ),
      ),
    );
    _value(
      await UpdateStudyPreferences(
        DriftStudyPreferencesRepository(sourceDb, clock: () => t1),
      )(StudyPreferences.defaults.copyWith(dailyNewLimit: 30)),
    );

    final v2Backup = _value(await sourceRepo.exportBackup()).json;
    final mergeReceipt = _value(await targetRepo.importBackup(v2Backup));
    expect(mergeReceipt.applied.updatedLearningStates, 1);
    expect(mergeReceipt.applied.newReviewLogs, 1);
    expect(mergeReceipt.applied.updatedPreferences, greaterThanOrEqualTo(1));
    expect(
      _value(
        await GetStudyPreferences(DriftStudyPreferencesRepository(targetDb))(),
      ).dailyNewLimit,
      30,
    );

    // Re-importing older v1Backup does NOT downgrade targetDb!
    final olderReceipt = _value(await targetRepo.importBackup(v1Backup));
    expect(olderReceipt.alreadyApplied, isTrue);
    expect(olderReceipt.applied.updatedLearningStates, 0);
    expect(
      _value(
        await GetReviewCardState(DriftReviewRepository(targetDb))(
          ContentType.word,
          'word-export',
        ),
      ).reps,
      2,
    );

    // 3. Divergent learning_states (same reps/count/time, different stability) -> Conflict!
    final divergent = jsonDecode(v2Backup) as Map<String, dynamic>;
    for (final ls in divergent['payload']['learningStates'] as List) {
      if (ls['contentId'] == 'word-export') {
        ls['stability'] = 99.5;
      }
    }
    final divJson = _resign(divergent);
    final divInspect = _value(await targetRepo.inspectBackup(divJson));
    expect(divInspect.isValid, isFalse);
    expect(divInspect.preview.conflictCount, 1);
    expect(
      _failure(
        await targetRepo.importBackup(divJson),
        FailureKind.conflict,
      ).messageKey,
      'backup.learning_state_conflict',
    );
  });

  test('preserves progress for missing local catalog content and reports missingContentCount accurately', () async {
    allowIntentionalMultipleDatabases();
    final sourceDb = AppDatabase(NativeDatabase.memory());
    final emptyCatalogTargetDb = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await sourceDb.close();
      await emptyCatalogTargetDb.close();
    });

    await _seedSampleCatalog(sourceDb, t0);
    await _populateRichUserData(sourceDb, t0);

    final exported = _value(
      await DriftStudyBackupRepository(
        sourceDb,
        clock: () => t0,
      ).exportBackup(),
    );
    final targetRepo = DriftStudyBackupRepository(
      emptyCatalogTargetDb,
      clock: () => t0,
    );

    // Target has ZERO roots/words installed -> both root-port & word-export are missing.
    final inspected = _value(await targetRepo.inspectBackup(exported.json));
    expect(inspected.isValid, isTrue);
    expect(inspected.preview.missingContentCount, 2);

    final receipt = _value(await targetRepo.importBackup(exported.json));
    expect(receipt.applied.missingContentCount, 2);
    expect(await _tableCount(emptyCatalogTargetDb, 'learning_states'), 2);
    expect(await _tableCount(emptyCatalogTargetDb, 'review_logs'), 1);
  });

  test('unknown scheduler engine/version/fsrs_state fails closed with Unsupported and zero writes', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = DriftStudyBackupRepository(db, clock: () => t0);
    final base = jsonDecode(
      _value(await repo.exportBackup()).json,
    ) as Map<String, dynamic>;

    (base['payload']['learningStates'] as List).add({
      'contentType': 'word',
      'contentId': 'word-future',
      'stage': 'learned',
      'lastStudiedAt': t0.millisecondsSinceEpoch,
      'studyCount': 2,
      'dueAt': t0.add(const Duration(days: 5)).millisecondsSinceEpoch,
      'fsrsStateJson': '{}',
      'fsrsDueAt': t0.add(const Duration(days: 5)).millisecondsSinceEpoch,
      'fsrsVersion': 'fsrs-99',
      'schedulerEngine': 'future-fsrs-engine',
      'paramsProfileId': 'future-profile',
      'fsrsState': 'hyper_review',
      'stability': 15.0,
      'difficulty': 4.0,
      'reps': 2,
      'lapses': 0,
      'scheduledDays': 5,
      'consecutiveLapses': 0,
      'consecutiveGoodAfterLeech': 0,
      'isLeech': false,
      'buriedUntilDay': null,
    });

    final futureJson = _resign(base);
    final inspected = _value(await repo.inspectBackup(futureJson));
    expect(inspected.isValid, isFalse);
    expect(inspected.preview.unknownSchedulerCount, greaterThan(0));

    expect(
      _failure(
        await repo.importBackup(futureJson),
        FailureKind.unsupported,
      ).messageKey,
      'backup.unsupported_scheduler',
    );
    expect(await _tableCount(db, 'learning_states'), 0);
  });

  test('mid-transaction write failure rolls back all 7 tables atomically; retry succeeds', () async {
    allowIntentionalMultipleDatabases();
    final sourceDb = AppDatabase(NativeDatabase.memory());
    final targetDb = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await sourceDb.close();
      await targetDb.close();
    });

    await _seedSampleCatalog(sourceDb, t0);
    await _populateRichUserData(sourceDb, t0);
    final exported = _value(
      await DriftStudyBackupRepository(
        sourceDb,
        clock: () => t0,
      ).exportBackup(),
    );

    // learning_states is written LAST after profiles, prefs, sessions, items,
    // study_logs, and review_logs.
    await targetDb.customStatement(
      "CREATE TRIGGER fail_backup_ls BEFORE INSERT ON learning_states "
      "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
    );

    final targetRepo = DriftStudyBackupRepository(targetDb, clock: () => t0);
    expect(
      _failure(
        await targetRepo.importBackup(exported.json),
        FailureKind.storage,
      ).messageKey,
      'backup.import_failed',
    );

    for (final table in [
      'learning_states',
      'study_sessions',
      'study_session_items',
      'study_logs',
      'review_logs',
      'fsrs_parameter_profiles',
      'study_preferences',
    ]) {
      expect(await _tableCount(targetDb, table), 0, reason: table);
    }

    // Drop trigger and retry: succeeds cleanly.
    await targetDb.customStatement('DROP TRIGGER fail_backup_ls');
    final retry = _value(await targetRepo.importBackup(exported.json));
    expect(retry.alreadyApplied, isFalse);
    expect(await _tableCount(targetDb, 'learning_states'), 2);
    expect(await _tableCount(targetDb, 'review_logs'), 1);
  });

  test('restored data persists across file SQLite close and reopen', () async {
    allowIntentionalMultipleDatabases();
    final dir = await Directory.systemTemp.createTemp('etyra_backup_file_');
    final file = File('${dir.path}/restored.sqlite');
    final sourceDb = AppDatabase(NativeDatabase.memory());
    AppDatabase? targetDb;
    try {
      await _seedSampleCatalog(sourceDb, t0);
      await _populateRichUserData(sourceDb, t0);
      final exported = _value(
        await DriftStudyBackupRepository(
          sourceDb,
          clock: () => t0,
        ).exportBackup(),
      );

      targetDb = AppDatabase(NativeDatabase(file));
      await _seedSampleCatalog(targetDb, t0);
      final receipt = _value(
        await DriftStudyBackupRepository(
          targetDb,
          clock: () => t0,
        ).importBackup(exported.json),
      );
      expect(receipt.alreadyApplied, isFalse);
      await targetDb.close();

      // Reopen file database and confirm full persistence.
      targetDb = AppDatabase(NativeDatabase(file));
      expect(await _tableCount(targetDb, 'learning_states'), 2);
      expect(await _tableCount(targetDb, 'review_logs'), 1);
      expect(await _tableCount(targetDb, 'study_sessions'), 1);
      expect(await _tableCount(targetDb, 'fsrs_parameter_profiles'), 1);
      expect(
        _value(
          await GetStudyPreferences(
            DriftStudyPreferencesRepository(targetDb),
          )(),
        ).dailyNewLimit,
        20,
      );
    } finally {
      await sourceDb.close();
      await targetDb?.close();
      await dir.delete(recursive: true);
    }
  });

  test('exports and merges fsrs-rs custom profile cleanly across devices with single-active invariant and idempotency', () async {
    allowIntentionalMultipleDatabases();
    final sourceDb = AppDatabase(NativeDatabase.memory());
    final targetDb = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await sourceDb.close();
      await targetDb.close();
    });

    await _seedSampleCatalog(sourceDb, t0);
    await _seedSampleCatalog(targetDb, t0);

    // Device A bootstraps fsrs-6-default at t0, then activates a locally
    // optimized fsrs-rs 6.6.2 21-weight profile at t0 + 10m.
    final tOpt = t0.add(const Duration(minutes: 10));
    final sourceReviewRepo = DriftReviewRepository(sourceDb, clock: () => t0);
    final sourceDefault = _value(
      await GetActiveFsrsProfile(sourceReviewRepo)(),
    );
    expect(sourceDefault.isDefault, isTrue);

    final customWeights = List<double>.of(sourceDefault.weights);
    customWeights[0] = 0.3125;
    customWeights[2] = 2.8450;

    final optResult = FsrsOptimizationResult(
      engineInfo: const FsrsEngineInfo(
        engineName: 'fsrs-rs',
        engineVersion: '6.6.2',
        algorithmVersion: 'fsrs-6',
      ),
      optimizedWeights: customWeights,
      baselineMetrics: const FsrsEvaluationMetrics(
        logLoss: 0.44,
        rmseBins: 0.055,
        sampleCount: 420,
      ),
      optimizedMetrics: const FsrsEvaluationMetrics(
        logLoss: 0.39,
        rmseBins: 0.041,
        sampleCount: 420,
      ),
      improvedOverBaseline: true,
      elapsedMilliseconds: 185,
    );

    final sourceOptRepo = DriftFsrsOptimizationRepository(
      sourceDb,
      optimizer: const UnavailableFsrsOptimizerAdapter(),
      clock: () => tOpt,
    );
    final activated = _value(
      await ActivateFsrsOptimization(sourceOptRepo)(optResult),
    );
    expect(activated.isDefault, isFalse);

    // Record a review on Device A using the activated fsrs-rs profile.
    _value(
      await SubmitReviewRating(
        DriftReviewRepository(sourceDb, clock: () => tOpt),
      )(
        ReviewSubmissionInput(
          contentType: ContentType.word,
          contentId: 'word-export',
          rating: FsrsRating.good,
          localUtcOffset: const Duration(hours: 8),
        ),
      ),
    );

    // Export from Device A (has fsrs-6-default[inactive] + fsrs-6-opt[active]).
    final exported = _value(
      await ExportStudyBackup(
        DriftStudyBackupRepository(sourceDb, clock: () => tOpt),
      )(),
    );
    expect(exported.counts.fsrsParameterProfiles, 2);

    // Device B bootstraps its own fsrs-6-default at a DIFFERENT timestamp
    // (t0 + 1h), with is_active = 1.
    final tDeviceB = t0.add(const Duration(hours: 1));
    final targetReviewRepo = DriftReviewRepository(
      targetDb,
      clock: () => tDeviceB,
    );
    final targetInitial = _value(
      await GetActiveFsrsProfile(targetReviewRepo)(),
    );
    expect(targetInitial.isDefault, isTrue);

    final targetBackupRepo = DriftStudyBackupRepository(
      targetDb,
      clock: () => tDeviceB,
    );

    // 1. Read-only inspect on Device B: 0 conflicts, 1 new profile, zero writes.
    final inspected = _value(
      await InspectStudyBackup(targetBackupRepo)(exported.json),
    );
    expect(inspected.isValid, isTrue);
    expect(inspected.issues, isEmpty);
    expect(inspected.preview.conflictCount, 0);
    expect(inspected.preview.newProfiles, 1);
    expect(await _tableCount(targetDb, 'fsrs_parameter_profiles'), 1);

    // 2. Import merges cleanly and switches Device B to the custom fsrs-rs profile.
    final firstImport = _value(
      await ImportStudyBackup(targetBackupRepo)(exported.json),
    );
    expect(firstImport.alreadyApplied, isFalse);
    expect(firstImport.applied.newProfiles, 1);

    final activeCount =
        (await targetDb
                .customSelect(
                  'SELECT COUNT(*) AS n FROM fsrs_parameter_profiles WHERE is_active = 1',
                )
                .getSingle())
            .read<int>('n');
    expect(activeCount, 1);
    expect(await _tableCount(targetDb, 'fsrs_parameter_profiles'), 2);

    final defaultRow = await targetDb
        .customSelect(
          'SELECT is_active FROM fsrs_parameter_profiles WHERE is_default = 1',
        )
        .getSingle();
    expect(defaultRow.read<int>('is_active'), 0);

    final restoredProfile = _value(
      await GetActiveFsrsProfile(targetReviewRepo)(),
    );
    expect(restoredProfile.profileId, activated.profileId);
    expect(restoredProfile.isDefault, isFalse);
    expect(restoredProfile.weights, orderedEquals(customWeights));

    // Device B can immediately schedule reviews using the restored fsrs-rs profile.
    final postRestoreReview = _value(
      await SubmitReviewRating(targetReviewRepo)(
        ReviewSubmissionInput(
          contentType: ContentType.word,
          contentId: 'word-import',
          rating: FsrsRating.good,
          localUtcOffset: const Duration(hours: 8),
        ),
      ),
    );
    expect(postRestoreReview.updatedState.reps, 1);

    // 3. Re-importing the exact same backup is 100% idempotent (zero changes).
    final profilesBeforeRepeat =
        (await targetDb
                .customSelect(
                  'SELECT * FROM fsrs_parameter_profiles ORDER BY id ASC',
                )
                .get())
            .map((r) => r.data)
            .toList();
    final repeatImport = _value(
      await ImportStudyBackup(targetBackupRepo)(exported.json),
    );
    expect(repeatImport.alreadyApplied, isTrue);
    expect(repeatImport.applied.totalChanges, 0);
    final profilesAfterRepeat =
        (await targetDb
                .customSelect(
                  'SELECT * FROM fsrs_parameter_profiles ORDER BY id ASC',
                )
                .get())
            .map((r) => r.data)
            .toList();
    expect(profilesAfterRepeat, equals(profilesBeforeRepeat));

    // 4. Same-ID non-default custom profile with altered weights still conflicts.
    final mutated = jsonDecode(exported.json) as Map<String, dynamic>;
    for (final p in mutated['payload']['fsrsParameterProfiles'] as List) {
      if (p['isDefault'] == false) {
        final badWeights = List<double>.of(customWeights)..[0] = 0.9999;
        p['weightsJson'] = jsonEncode(badWeights);
      }
    }
    final conflictJson = _resign(mutated);
    expect(
      _value(await targetBackupRepo.inspectBackup(conflictJson)).isValid,
      isFalse,
    );
    expect(
      _failure(
        await targetBackupRepo.importBackup(conflictJson),
        FailureKind.conflict,
      ).messageKey,
      'backup.record_conflict',
    );
  });

  test('fails closed on unknown profile engine (sm2-legacy), invalid weightsJson, and multiple active profiles with zero writes', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = DriftStudyBackupRepository(db, clock: () => t0);
    final emptyJson = _value(await repo.exportBackup()).json;
    final defaultWeightsJson = jsonEncode(
      const DartFsrsEngineAdapter().defaultParameters().weights,
    );

    // 1. Unknown profile engine_name == 'sm2-legacy' -> Unsupported, zero writes.
    final unknownEngine = jsonDecode(emptyJson) as Map<String, dynamic>;
    (unknownEngine['payload']['fsrsParameterProfiles'] as List).add({
      'id': 'sm2-profile-1',
      'engineName': 'sm2-legacy',
      'engineVersion': '1.0.0',
      'paramsVersion': 'sm2-1',
      'weightsJson': defaultWeightsJson,
      'desiredRetention': 0.90,
      'sampleCount': 0,
      'evalMetricJson': null,
      'isDefault': false,
      'isActive': true,
      'createdAt': t0.millisecondsSinceEpoch,
    });
    final unknownEngineJson = _resign(unknownEngine);
    final unknownInspect = _value(await repo.inspectBackup(unknownEngineJson));
    expect(unknownInspect.isValid, isFalse);
    expect(unknownInspect.preview.unknownSchedulerCount, 1);
    expect(
      _failure(
        await repo.importBackup(unknownEngineJson),
        FailureKind.unsupported,
      ).messageKey,
      'backup.unsupported_scheduler',
    );

    // 2. fsrs-rs profile with non-21 weight vector -> Validation, zero writes.
    final shortWeights = jsonDecode(emptyJson) as Map<String, dynamic>;
    (shortWeights['payload']['fsrsParameterProfiles'] as List).add({
      'id': 'fsrs-6-opt-bad',
      'engineName': 'fsrs-rs',
      'engineVersion': '6.6.2',
      'paramsVersion': 'fsrs-6-local-bad',
      'weightsJson': jsonEncode([0.2, 1.1, 2.3]),
      'desiredRetention': 0.90,
      'sampleCount': 420,
      'evalMetricJson': null,
      'isDefault': false,
      'isActive': true,
      'createdAt': t0.millisecondsSinceEpoch,
    });
    expect(
      _failure(
        await repo.importBackup(_resign(shortWeights)),
        FailureKind.validation,
      ).messageKey,
      'backup.invalid_field',
    );

    // 3. Backup declaring two simultaneously active profiles -> Validation, zero writes.
    final multiActive = jsonDecode(emptyJson) as Map<String, dynamic>;
    (multiActive['payload']['fsrsParameterProfiles'] as List).addAll([
      {
        'id': 'fsrs-6-default',
        'engineName': 'dart-fsrs',
        'engineVersion': '2.0.1',
        'paramsVersion': 'fsrs-6-default',
        'weightsJson': defaultWeightsJson,
        'desiredRetention': 0.90,
        'sampleCount': 0,
        'evalMetricJson': null,
        'isDefault': true,
        'isActive': true,
        'createdAt': t0.millisecondsSinceEpoch,
      },
      {
        'id': 'fsrs-6-opt-2',
        'engineName': 'fsrs-rs',
        'engineVersion': '6.6.2',
        'paramsVersion': 'fsrs-6-local-2',
        'weightsJson': defaultWeightsJson,
        'desiredRetention': 0.90,
        'sampleCount': 420,
        'evalMetricJson': null,
        'isDefault': false,
        'isActive': true,
        'createdAt': t0.add(const Duration(minutes: 5)).millisecondsSinceEpoch,
      },
    ]);
    expect(
      _failure(
        await repo.importBackup(_resign(multiActive)),
        FailureKind.validation,
      ).messageKey,
      'backup.invalid_field',
    );

    expect(await _tableCount(db, 'fsrs_parameter_profiles'), 0);
  });
}

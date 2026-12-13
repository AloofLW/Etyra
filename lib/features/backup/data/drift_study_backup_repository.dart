import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../../../database/migrations/schema_migrations.dart';
import '../../review/data/dart_fsrs_engine_adapter.dart';
import '../../review/data/drift_study_preferences_repository.dart';
import '../../review/domain/review_models.dart';
import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import '../../study/domain/study_models.dart';
import '../domain/study_backup_models.dart';
import '../domain/study_backup_repository.dart';

/// SQLite-backed implementation of `etyra-study-backup` v1 export, read-only
/// inspection, and atomic merge-only restore.
///
/// Never reads or exports vocabulary content tables (`roots`, `affixes`,
/// `words`, `word_components`, `examples`, or `seed_imports.payload_json`).
final class DriftStudyBackupRepository implements StudyBackupRepository {
  DriftStudyBackupRepository(
    this.database, {
    DateTime Function()? clock,
    this.appVersion = '0.2.0',
  }) : _clock = clock ?? DateTime.now;

  static const formatName = 'etyra-study-backup';
  static const supportedFormatVersion = 1;
  static const supportedSchemaVersion = currentSchemaVersion; // 2
  static const checksumAlgorithm = 'sha256';
  static const maxReportedIssues = 200;

  static const _supportedSchedulerEngines = {
    DartFsrsEngineAdapter.engineNameValue,
  };
  static const _supportedProfileEngines = {
    DartFsrsEngineAdapter.engineNameValue,
    'fsrs-rs',
  };
  static const _supportedVersions = {
    DartFsrsEngineAdapter.algorithmVersionValue,
  };
  static const _expectedFsrsWeightCount = 21;
  static final _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
  static final _tzPattern = RegExp(r'(Z|[+-]\d{2}:\d{2})$');

  static const _allowedPreferenceKeys = {
    DriftStudyPreferencesRepository.keyDailyNewLimit,
    DriftStudyPreferencesRepository.keyDailyReviewSoftCap,
    DriftStudyPreferencesRepository.keyDesiredRetention,
    DriftStudyPreferencesRepository.keyRatingMode,
    DriftStudyPreferencesRepository.keySiblingBuryingEnabled,
    DriftStudyPreferencesRepository.keyLearningDayStartHour,
    DriftStudyPreferencesRepository.keyDailyReminderEnabled,
    DriftStudyPreferencesRepository.keyDailyReminderHour,
    DriftStudyPreferencesRepository.keyDailyReminderMinute,
    DriftStudyPreferencesRepository.keyPronunciationAccent,
    DriftStudyPreferencesRepository.keyAutoPlayPronunciation,
  };

  final GeneratedDatabase database;
  final DateTime Function() _clock;
  final String appVersion;

  @override
  Future<Result<StudyBackupExportResult>> exportBackup() async {
    try {
      return await database.transaction(() async {
        final exportedAt = _clock().toUtc();

        final packageRefRows = await database
            .customSelect(
              'SELECT package_id, version FROM seed_imports '
              'ORDER BY package_id ASC, version ASC',
            )
            .get();
        final learningStateRows = await database
            .customSelect(
              'SELECT * FROM learning_states '
              'ORDER BY content_type ASC, content_id ASC',
            )
            .get();
        final sessionRows = await database
            .customSelect('SELECT * FROM study_sessions ORDER BY id ASC')
            .get();
        final sessionItemRows = await database
            .customSelect(
              'SELECT * FROM study_session_items '
              'ORDER BY session_id ASC, position ASC, item_id ASC',
            )
            .get();
        final studyLogRows = await database
            .customSelect('SELECT * FROM study_logs ORDER BY id ASC')
            .get();
        final reviewLogRows = await database
            .customSelect('SELECT * FROM review_logs ORDER BY id ASC')
            .get();
        final profileRows = await database
            .customSelect(
              'SELECT * FROM fsrs_parameter_profiles ORDER BY id ASC',
            )
            .get();
        final prefRows = await database
            .customSelect('SELECT * FROM study_preferences ORDER BY key ASC')
            .get();

        final contentPackageRefs = [
          for (final r in packageRefRows)
            <String, Object?>{
              'packageId': r.read<String>('package_id'),
              'version': r.read<int>('version'),
            },
        ];

        final learningStates = [
          for (final r in learningStateRows) _learningStateRowToJson(r),
        ];
        final studySessions = [
          for (final r in sessionRows) _studySessionRowToJson(r),
        ];
        final studySessionItems = [
          for (final r in sessionItemRows) _studySessionItemRowToJson(r),
        ];
        final studyLogs = [for (final r in studyLogRows) _studyLogRowToJson(r)];
        final reviewLogs = [
          for (final r in reviewLogRows) _reviewLogRowToJson(r),
        ];
        final profiles = [for (final r in profileRows) _profileRowToJson(r)];
        final preferences = [
          for (final r in prefRows)
            if (_allowedPreferenceKeys.contains(r.read<String>('key')))
              _preferenceRowToJson(r),
        ];

        final payload = _canonicalizeJson(<String, Object?>{
          'learningStates': learningStates,
          'studySessions': studySessions,
          'studySessionItems': studySessionItems,
          'studyLogs': studyLogs,
          'reviewLogs': reviewLogs,
          'fsrsParameterProfiles': profiles,
          'studyPreferences': preferences,
        });

        final payloadSha256 = _computeSha256(payload);
        final envelope = <String, Object?>{
          'format': formatName,
          'formatVersion': supportedFormatVersion,
          'schemaVersion': supportedSchemaVersion,
          'appVersion': appVersion,
          'exportedAtUtc': exportedAt.toIso8601String(),
          'checksumAlgorithm': checksumAlgorithm,
          'payloadSha256': payloadSha256,
          'contentPackageRefs': contentPackageRefs,
          'payload': payload,
        };

        final counts = StudyBackupCounts(
          learningStates: learningStates.length,
          studySessions: studySessions.length,
          studySessionItems: studySessionItems.length,
          studyLogs: studyLogs.length,
          reviewLogs: reviewLogs.length,
          fsrsParameterProfiles: profiles.length,
          studyPreferences: preferences.length,
        );

        return Success(
          StudyBackupExportResult(
            json: jsonEncode(envelope),
            payloadSha256: payloadSha256,
            exportedAtUtc: exportedAt,
            counts: counts,
          ),
        );
      });
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'backup.export_failed'),
      );
    }
  }

  @override
  Future<Result<StudyBackupInspection>> inspectBackup(String json) async {
    final parsed = _parseAndValidate(json);
    if (parsed.payload == null) {
      return Success(
        StudyBackupInspection(
          isValid: false,
          payloadSha256: parsed.payloadSha256,
          exportedAtUtc: parsed.exportedAtUtc,
          incomingCounts: parsed.counts,
          preview: StudyBackupMergePreview(
            unknownSchedulerCount: parsed.unknownSchedulerCount,
          ),
          issues: parsed.issues,
        ),
      );
    }
    try {
      return await database.transaction(() async {
        final plan = await _buildMergePlan(parsed);
        return Success(
          StudyBackupInspection(
            isValid: plan.issues.isEmpty,
            payloadSha256: parsed.payloadSha256,
            exportedAtUtc: parsed.exportedAtUtc,
            incomingCounts: parsed.counts,
            preview: plan.preview,
            issues: plan.issues,
          ),
        );
      });
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'backup.inspect_failed'),
      );
    }
  }

  @override
  Future<Result<StudyBackupImportReceipt>> importBackup(String json) async {
    final parsed = _parseAndValidate(json);
    if (parsed.payload == null) {
      return Failure(_classifyFailure(parsed.issues));
    }
    try {
      return await database.transaction(() async {
        final plan = await _buildMergePlan(parsed);
        if (plan.issues.isNotEmpty) {
          throw _BackupRejected(_classifyFailure(plan.issues));
        }
        await _applyMergePlan(plan);
        final importedAt = _clock().toUtc();
        return Success(
          StudyBackupImportReceipt(
            payloadSha256: parsed.payloadSha256!,
            importedAtUtc: importedAt,
            applied: plan.preview,
            alreadyApplied:
                plan.preview.totalChanges == 0 && !plan.needsActiveProfileSync,
          ),
        );
      });
    } on _BackupRejected catch (rejected) {
      return Failure(rejected.failure);
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'backup.import_failed'),
      );
    }
  }

  DomainFailure _classifyFailure(List<StudyBackupIssue> issues) {
    if (issues.isEmpty) {
      return const DomainFailure(FailureKind.validation, 'backup.invalid');
    }
    for (final issue in issues) {
      if (issue.code == 'backup.unsupported_format_version' ||
          issue.code == 'backup.unsupported_schema_version' ||
          issue.code == 'backup.unsupported_scheduler') {
        return DomainFailure(FailureKind.unsupported, issue.code);
      }
    }
    for (final issue in issues) {
      if (issue.code == 'backup.record_conflict' ||
          issue.code == 'backup.learning_state_conflict') {
        return DomainFailure(FailureKind.conflict, issue.code);
      }
    }
    return DomainFailure(FailureKind.validation, issues.first.code);
  }

  Future<_MergePlan> _buildMergePlan(_ParsedBackup parsed) async {
    final payload = parsed.payload!;
    final issues = List<StudyBackupIssue>.of(parsed.issues);
    void addIssue(String path, String code) {
      if (issues.length < maxReportedIssues) {
        issues.add(StudyBackupIssue(path, code));
      }
    }

    // Read local state inside the enclosing transaction.
    final localRootIds =
        (await database.customSelect('SELECT id FROM roots').get())
            .map((r) => r.read<String>('id'))
            .toSet();
    final localWordIds =
        (await database.customSelect('SELECT id FROM words').get())
            .map((r) => r.read<String>('id'))
            .toSet();

    final localLearningStates = <(String, String), Map<String, Object?>>{
      for (final r
          in await database.customSelect('SELECT * FROM learning_states').get())
        (r.read<String>('content_type'), r.read<String>('content_id')):
            _learningStateRowToJson(r),
    };
    final localSessions = <String, Map<String, Object?>>{
      for (final r
          in await database.customSelect('SELECT * FROM study_sessions').get())
        r.read<String>('id'): _studySessionRowToJson(r),
    };
    final localSessionItems = <(String, String), Map<String, Object?>>{
      for (final r
          in await database
              .customSelect('SELECT * FROM study_session_items')
              .get())
        (r.read<String>('session_id'), r.read<String>('item_id')):
            _studySessionItemRowToJson(r),
    };
    final localStudyLogs = <String, Map<String, Object?>>{
      for (final r
          in await database.customSelect('SELECT * FROM study_logs').get())
        r.read<String>('id'): _studyLogRowToJson(r),
    };
    final localStudyLogsBySessionItem = <(String, String), String>{
      for (final entry in localStudyLogs.entries)
        (
          entry.value['sessionId']! as String,
          entry.value['contentId']! as String,
        ): entry.key,
    };
    final localReviewLogs = <String, Map<String, Object?>>{
      for (final r
          in await database.customSelect('SELECT * FROM review_logs').get())
        r.read<String>('id'): _reviewLogRowToJson(r),
    };
    final localProfiles = <String, Map<String, Object?>>{
      for (final r
          in await database
              .customSelect('SELECT * FROM fsrs_parameter_profiles')
              .get())
        r.read<String>('id'): _profileRowToJson(r),
    };
    final localPrefs = <String, Map<String, Object?>>{
      for (final r
          in await database
              .customSelect('SELECT * FROM study_preferences')
              .get())
        r.read<String>('key'): _preferenceRowToJson(r),
    };

    var newLearningStates = 0;
    var updatedLearningStates = 0;
    var newReviewLogs = 0;
    var newStudySessions = 0;
    var newStudySessionItems = 0;
    var newStudyLogs = 0;
    var newProfiles = 0;
    var updatedPreferences = 0;
    var skippedIdentical = 0;
    var conflictCount = 0;
    var unknownSchedulerCount = parsed.unknownSchedulerCount;

    final insertProfiles = <Map<String, Object?>>[];
    final upsertPrefs = <Map<String, Object?>>[];
    final insertSessions = <Map<String, Object?>>[];
    final insertSessionItems = <Map<String, Object?>>[];
    final insertStudyLogs = <Map<String, Object?>>[];
    final insertReviewLogs = <Map<String, Object?>>[];
    final insertLearningStates = <Map<String, Object?>>[];
    final updateLearningStates = <Map<String, Object?>>[];

    // 1. fsrs_parameter_profiles (immutable parameters by id; single active
    //    profile invariant enforced deterministically across devices).
    for (var i = 0; i < payload.fsrsParameterProfiles.length; i++) {
      final incoming = payload.fsrsParameterProfiles[i];
      final id = incoming['id']! as String;
      final local = localProfiles[id];
      if (local == null) {
        insertProfiles.add(incoming);
        newProfiles++;
      } else if (_profileMatches(local, incoming)) {
        skippedIdentical++;
      } else {
        conflictCount++;
        addIssue(
          '\$.payload.fsrsParameterProfiles[$i]',
          'backup.record_conflict',
        );
      }
    }

    final localActiveProfiles = localProfiles.values
        .where((p) => p['isActive'] == true)
        .toList();
    final localActive = localActiveProfiles.isEmpty
        ? null
        : localActiveProfiles.first;
    Map<String, Object?>? incomingActive;
    for (final p in payload.fsrsParameterProfiles) {
      if (p['isActive'] == true) {
        incomingActive = p;
        break;
      }
    }
    final desiredActiveProfileId = _resolveActiveProfileId(
      localActive: localActive,
      incomingActive: incomingActive,
    );
    final needsActiveProfileSync =
        desiredActiveProfileId != null &&
        (localActiveProfiles.length != 1 ||
            localActiveProfiles.single['id'] != desiredActiveProfileId);

    // 2. study_preferences (allowlisted key, newer updated_at wins)
    for (final incoming in payload.studyPreferences) {
      final key = incoming['key']! as String;
      final local = localPrefs[key];
      if (local == null) {
        upsertPrefs.add(incoming);
        updatedPreferences++;
      } else if (local['value'] == incoming['value'] &&
          local['valueType'] == incoming['valueType']) {
        skippedIdentical++;
      } else if ((incoming['updatedAt']! as int) >
          (local['updatedAt']! as int)) {
        upsertPrefs.add(incoming);
        updatedPreferences++;
      } else {
        skippedIdentical++;
      }
    }

    // 3. study_sessions (immutable by id)
    final allSessionIds = <String>{...localSessions.keys};
    for (var i = 0; i < payload.studySessions.length; i++) {
      final incoming = payload.studySessions[i];
      final id = incoming['id']! as String;
      allSessionIds.add(id);
      final local = localSessions[id];
      if (local == null) {
        insertSessions.add(incoming);
        newStudySessions++;
      } else if (_mapsEqual(local, incoming)) {
        skippedIdentical++;
      } else {
        conflictCount++;
        addIssue('\$.payload.studySessions[$i]', 'backup.record_conflict');
      }
    }

    // 4. study_session_items (immutable by (session_id, item_id))
    final allSessionItemKeys = <(String, String)>{...localSessionItems.keys};
    for (var i = 0; i < payload.studySessionItems.length; i++) {
      final incoming = payload.studySessionItems[i];
      final sid = incoming['sessionId']! as String;
      final iid = incoming['itemId']! as String;
      if (!allSessionIds.contains(sid)) {
        addIssue(
          '\$.payload.studySessionItems[$i].sessionId',
          'backup.dangling_session_ref',
        );
        continue;
      }
      allSessionItemKeys.add((sid, iid));
      final local = localSessionItems[(sid, iid)];
      if (local == null) {
        insertSessionItems.add(incoming);
        newStudySessionItems++;
      } else if (_mapsEqual(local, incoming)) {
        skippedIdentical++;
      } else {
        conflictCount++;
        addIssue('\$.payload.studySessionItems[$i]', 'backup.record_conflict');
      }
    }

    // 5. study_logs (immutable by id + unique (session_id, content_id))
    for (var i = 0; i < payload.studyLogs.length; i++) {
      final incoming = payload.studyLogs[i];
      final id = incoming['id']! as String;
      final sid = incoming['sessionId']! as String;
      final cid = incoming['contentId']! as String;
      if (!allSessionItemKeys.contains((sid, cid))) {
        addIssue(
          '\$.payload.studyLogs[$i]',
          'backup.dangling_session_item_ref',
        );
        continue;
      }
      final local = localStudyLogs[id];
      if (local != null) {
        if (_mapsEqual(local, incoming)) {
          skippedIdentical++;
        } else {
          conflictCount++;
          addIssue('\$.payload.studyLogs[$i]', 'backup.record_conflict');
        }
      } else if (localStudyLogsBySessionItem.containsKey((sid, cid))) {
        conflictCount++;
        addIssue('\$.payload.studyLogs[$i]', 'backup.record_conflict');
      } else {
        insertStudyLogs.add(incoming);
        newStudyLogs++;
      }
    }

    // 6. review_logs (immutable by id)
    for (var i = 0; i < payload.reviewLogs.length; i++) {
      final incoming = payload.reviewLogs[i];
      final id = incoming['id']! as String;
      final sid = incoming['sessionId'] as String?;
      if (sid != null && !allSessionIds.contains(sid)) {
        addIssue(
          '\$.payload.reviewLogs[$i].sessionId',
          'backup.dangling_session_ref',
        );
        continue;
      }
      final local = localReviewLogs[id];
      if (local == null) {
        insertReviewLogs.add(incoming);
        newReviewLogs++;
      } else if (_mapsEqual(local, incoming)) {
        skippedIdentical++;
      } else {
        conflictCount++;
        addIssue('\$.payload.reviewLogs[$i]', 'backup.record_conflict');
      }
    }

    // 7. learning_states (mutable, monotonic merge-only)
    for (var i = 0; i < payload.learningStates.length; i++) {
      final incoming = payload.learningStates[i];
      final key = (
        incoming['contentType']! as String,
        incoming['contentId']! as String,
      );
      final local = localLearningStates[key];
      if (local == null) {
        insertLearningStates.add(incoming);
        newLearningStates++;
        continue;
      }
      if (!_hasSupportedLearningStateScheduler(local)) {
        unknownSchedulerCount++;
        addIssue(
          '\$.payload.learningStates[$i]',
          'backup.unsupported_scheduler',
        );
        continue;
      }
      if (_mapsEqual(local, incoming)) {
        skippedIdentical++;
      } else if (_isStrictlyAhead(incoming, local)) {
        updateLearningStates.add(incoming);
        updatedLearningStates++;
      } else if (_isStrictlyAhead(local, incoming)) {
        skippedIdentical++;
      } else {
        conflictCount++;
        addIssue(
          '\$.payload.learningStates[$i]',
          'backup.learning_state_conflict',
        );
      }
    }

    // Missing content count (informational; progress is ALWAYS retained).
    final referencedContent = <(String, String)>{
      for (final r in payload.learningStates)
        (r['contentType']! as String, r['contentId']! as String),
      for (final r in payload.reviewLogs)
        (r['contentType']! as String, r['contentId']! as String),
      for (final r in payload.studyLogs)
        (r['contentType']! as String, r['contentId']! as String),
      for (final r in payload.studySessionItems)
        (r['contentType']! as String, r['itemId']! as String),
    };
    var missingContentCount = 0;
    for (final (type, id) in referencedContent) {
      final exists = type == ContentType.root.name
          ? localRootIds.contains(id)
          : localWordIds.contains(id);
      if (!exists) missingContentCount++;
    }

    final preview = StudyBackupMergePreview(
      newLearningStates: newLearningStates,
      updatedLearningStates: updatedLearningStates,
      newReviewLogs: newReviewLogs,
      newStudySessions: newStudySessions,
      newStudySessionItems: newStudySessionItems,
      newStudyLogs: newStudyLogs,
      newProfiles: newProfiles,
      updatedPreferences: updatedPreferences,
      skippedIdentical: skippedIdentical,
      conflictCount: conflictCount,
      missingContentCount: missingContentCount,
      unknownSchedulerCount: unknownSchedulerCount,
    );

    return _MergePlan(
      preview: preview,
      issues: issues,
      insertProfiles: insertProfiles,
      desiredActiveProfileId: desiredActiveProfileId,
      needsActiveProfileSync: needsActiveProfileSync,
      upsertPrefs: upsertPrefs,
      insertSessions: insertSessions,
      insertSessionItems: insertSessionItems,
      insertStudyLogs: insertStudyLogs,
      insertReviewLogs: insertReviewLogs,
      insertLearningStates: insertLearningStates,
      updateLearningStates: updateLearningStates,
    );
  }

  Future<void> _applyMergePlan(_MergePlan plan) async {
    // Strict FK dependency order inside the enclosing single transaction.
    if (plan.needsActiveProfileSync) {
      await database.customStatement(
        'UPDATE fsrs_parameter_profiles SET is_active = 0 WHERE is_active = 1',
      );
    }
    for (final p in plan.insertProfiles) {
      final isActive = plan.desiredActiveProfileId == null
          ? (p['isActive']! as bool)
          : p['id'] == plan.desiredActiveProfileId;
      await database.customStatement(
        'INSERT INTO fsrs_parameter_profiles ('
        'id, engine_name, engine_version, params_version, weights_json, '
        'desired_retention, sample_count, eval_metric_json, is_default, is_active, created_at'
        ') VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          p['id'],
          p['engineName'],
          p['engineVersion'],
          p['paramsVersion'],
          p['weightsJson'],
          p['desiredRetention'],
          p['sampleCount'],
          p['evalMetricJson'],
          (p['isDefault']! as bool) ? 1 : 0,
          isActive ? 1 : 0,
          p['createdAt'],
        ],
      );
    }
    if (plan.needsActiveProfileSync && plan.desiredActiveProfileId != null) {
      await database.customStatement(
        'UPDATE fsrs_parameter_profiles SET is_active = 1 '
        'WHERE id = ? AND is_active = 0',
        [plan.desiredActiveProfileId],
      );
    }

    for (final pref in plan.upsertPrefs) {
      await database.customStatement(
        'INSERT INTO study_preferences (key, value, value_type, updated_at) '
        'VALUES (?, ?, ?, ?) '
        'ON CONFLICT (key) DO UPDATE SET '
        'value = excluded.value, value_type = excluded.value_type, updated_at = excluded.updated_at',
        [pref['key'], pref['value'], pref['valueType'], pref['updatedAt']],
      );
    }

    for (final s in plan.insertSessions) {
      await database.customStatement(
        'INSERT INTO study_sessions ('
        'id, mode, status, started_at, finished_at, item_count, completed_count, skipped_count'
        ') VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          s['id'],
          s['mode'],
          s['status'],
          s['startedAt'],
          s['finishedAt'],
          s['itemCount'],
          s['completedCount'],
          s['skippedCount'],
        ],
      );
    }

    for (final item in plan.insertSessionItems) {
      await database.customStatement(
        'INSERT INTO study_session_items ('
        'session_id, item_id, content_type, prompt, answer, hints_json, position'
        ') VALUES (?, ?, ?, ?, ?, ?, ?)',
        [
          item['sessionId'],
          item['itemId'],
          item['contentType'],
          item['prompt'],
          item['answer'],
          item['hintsJson'],
          item['position'],
        ],
      );
    }

    for (final log in plan.insertStudyLogs) {
      await database.customStatement(
        'INSERT INTO study_logs ('
        'id, session_id, content_type, content_id, outcome, answered_at, response_ms'
        ') VALUES (?, ?, ?, ?, ?, ?, ?)',
        [
          log['id'],
          log['sessionId'],
          log['contentType'],
          log['contentId'],
          log['outcome'],
          log['answeredAt'],
          log['responseMs'],
        ],
      );
    }

    for (final log in plan.insertReviewLogs) {
      await database.customStatement(
        'INSERT INTO review_logs ('
        'id, session_id, content_type, content_id, rating, used_hint, response_ms, '
        'reviewed_at, learning_day, elapsed_days, scheduled_days, '
        'scheduler_engine, scheduler_version, params_profile_id, '
        'state_before_json, state_after_json'
        ') VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          log['id'],
          log['sessionId'],
          log['contentType'],
          log['contentId'],
          log['rating'],
          (log['usedHint']! as bool) ? 1 : 0,
          log['responseMs'],
          log['reviewedAt'],
          log['learningDay'],
          log['elapsedDays'],
          log['scheduledDays'],
          log['schedulerEngine'],
          log['schedulerVersion'],
          log['paramsProfileId'],
          log['stateBeforeJson'],
          log['stateAfterJson'],
        ],
      );
    }

    for (final ls in plan.insertLearningStates) {
      await database.customStatement(
        'INSERT INTO learning_states ('
        'content_type, content_id, stage, last_studied_at, study_count, '
        'due_at, fsrs_state_json, fsrs_due_at, fsrs_version, '
        'scheduler_engine, params_profile_id, fsrs_state, stability, difficulty, '
        'reps, lapses, scheduled_days, consecutive_lapses, '
        'consecutive_good_after_leech, is_leech, buried_until_day'
        ') VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          ls['contentType'],
          ls['contentId'],
          ls['stage'],
          ls['lastStudiedAt'],
          ls['studyCount'],
          ls['dueAt'],
          ls['fsrsStateJson'],
          ls['fsrsDueAt'],
          ls['fsrsVersion'],
          ls['schedulerEngine'],
          ls['paramsProfileId'],
          ls['fsrsState'],
          ls['stability'],
          ls['difficulty'],
          ls['reps'],
          ls['lapses'],
          ls['scheduledDays'],
          ls['consecutiveLapses'],
          ls['consecutiveGoodAfterLeech'],
          (ls['isLeech']! as bool) ? 1 : 0,
          ls['buriedUntilDay'],
        ],
      );
    }

    for (final ls in plan.updateLearningStates) {
      await database.customStatement(
        'UPDATE learning_states SET '
        'stage = ?, last_studied_at = ?, study_count = ?, '
        'due_at = ?, fsrs_state_json = ?, fsrs_due_at = ?, fsrs_version = ?, '
        'scheduler_engine = ?, params_profile_id = ?, fsrs_state = ?, '
        'stability = ?, difficulty = ?, reps = ?, lapses = ?, scheduled_days = ?, '
        'consecutive_lapses = ?, consecutive_good_after_leech = ?, '
        'is_leech = ?, buried_until_day = ? '
        'WHERE content_type = ? AND content_id = ?',
        [
          ls['stage'],
          ls['lastStudiedAt'],
          ls['studyCount'],
          ls['dueAt'],
          ls['fsrsStateJson'],
          ls['fsrsDueAt'],
          ls['fsrsVersion'],
          ls['schedulerEngine'],
          ls['paramsProfileId'],
          ls['fsrsState'],
          ls['stability'],
          ls['difficulty'],
          ls['reps'],
          ls['lapses'],
          ls['scheduledDays'],
          ls['consecutiveLapses'],
          ls['consecutiveGoodAfterLeech'],
          (ls['isLeech']! as bool) ? 1 : 0,
          ls['buriedUntilDay'],
          ls['contentType'],
          ls['contentId'],
        ],
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Strict Parsing, Schema Allowlist & Checksum Verification
  // ---------------------------------------------------------------------------

  _ParsedBackup _parseAndValidate(String rawJson) {
    final issues = <StudyBackupIssue>[];
    var unknownSchedulerCount = 0;

    void addIssue(String path, String code) {
      if (issues.length < maxReportedIssues) {
        issues.add(StudyBackupIssue(path, code));
      }
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      return const _ParsedBackup(
        issues: [StudyBackupIssue(r'$', 'backup.malformed_json')],
        counts: StudyBackupCounts.empty,
      );
    }
    if (decoded is! Map<String, Object?>) {
      return const _ParsedBackup(
        issues: [StudyBackupIssue(r'$', 'backup.invalid_type')],
        counts: StudyBackupCounts.empty,
      );
    }

    void allowOnly(Map<String, Object?> map, Set<String> allowed, String path) {
      for (final key in map.keys) {
        if (!allowed.contains(key)) {
          addIssue('$path.$key', 'backup.unknown_field');
        }
      }
    }

    allowOnly(decoded, const {
      'format',
      'formatVersion',
      'schemaVersion',
      'appVersion',
      'exportedAtUtc',
      'checksumAlgorithm',
      'payloadSha256',
      'contentPackageRefs',
      'payload',
    }, r'$');

    if (decoded['format'] != formatName) {
      addIssue(r'$.format', 'backup.unsupported_format');
    }
    if (decoded['formatVersion'] != supportedFormatVersion) {
      addIssue(r'$.formatVersion', 'backup.unsupported_format_version');
    }
    if (decoded['schemaVersion'] != supportedSchemaVersion) {
      addIssue(r'$.schemaVersion', 'backup.unsupported_schema_version');
    }
    final appVer = decoded['appVersion'];
    if (appVer is! String || appVer.trim().isEmpty) {
      addIssue(r'$.appVersion', 'backup.invalid_manifest');
    }

    DateTime? exportedAtUtc;
    final rawExportedAt = decoded['exportedAtUtc'];
    if (rawExportedAt is! String || !_tzPattern.hasMatch(rawExportedAt)) {
      addIssue(r'$.exportedAtUtc', 'backup.invalid_timestamp');
    } else {
      final parsedTime = DateTime.tryParse(rawExportedAt);
      if (parsedTime == null) {
        addIssue(r'$.exportedAtUtc', 'backup.invalid_timestamp');
      } else {
        exportedAtUtc = parsedTime.toUtc();
      }
    }

    if (decoded['checksumAlgorithm'] != checksumAlgorithm) {
      addIssue(r'$.checksumAlgorithm', 'backup.unsupported_checksum');
    }

    String? declaredSha256;
    final rawSha = decoded['payloadSha256'];
    if (rawSha is! String || !_sha256Pattern.hasMatch(rawSha)) {
      addIssue(r'$.payloadSha256', 'backup.invalid_checksum');
    } else {
      declaredSha256 = rawSha;
    }

    // Validate contentPackageRefs (optional empty list, strict keys).
    final rawRefs = decoded['contentPackageRefs'];
    if (rawRefs is! List<Object?>) {
      addIssue(r'$.contentPackageRefs', 'backup.invalid_type');
    } else {
      for (var i = 0; i < rawRefs.length; i++) {
        final item = rawRefs[i];
        final path = '\$.contentPackageRefs[$i]';
        if (item is! Map<String, Object?>) {
          addIssue(path, 'backup.invalid_type');
          continue;
        }
        allowOnly(item, const {'packageId', 'version'}, path);
        final pid = item['packageId'];
        final ver = item['version'];
        if (pid is! String || pid.trim().isEmpty || ver is! int || ver <= 0) {
          addIssue(path, 'backup.invalid_package_ref');
        }
      }
    }

    final rawPayload = decoded['payload'];
    if (rawPayload is! Map<String, Object?>) {
      addIssue(r'$.payload', 'backup.invalid_type');
      return _ParsedBackup(
        payloadSha256: declaredSha256,
        exportedAtUtc: exportedAtUtc,
        counts: StudyBackupCounts.empty,
        issues: issues,
      );
    }

    allowOnly(rawPayload, const {
      'learningStates',
      'studySessions',
      'studySessionItems',
      'studyLogs',
      'reviewLogs',
      'fsrsParameterProfiles',
      'studyPreferences',
    }, r'$.payload');

    if (declaredSha256 != null) {
      final actualSha256 = _computeSha256(_canonicalizeJson(rawPayload));
      if (actualSha256 != declaredSha256) {
        addIssue(r'$.payloadSha256', 'backup.checksum_mismatch');
      }
    }

    List<Object?>? readArray(String key) {
      final value = rawPayload[key];
      if (value is List<Object?>) return value;
      addIssue('\$.payload.$key', 'backup.invalid_type');
      return null;
    }

    final rawLs = readArray('learningStates');
    final rawSessions = readArray('studySessions');
    final rawItems = readArray('studySessionItems');
    final rawStudyLogs = readArray('studyLogs');
    final rawReviewLogs = readArray('reviewLogs');
    final rawProfiles = readArray('fsrsParameterProfiles');
    final rawPrefs = readArray('studyPreferences');

    final counts = StudyBackupCounts(
      learningStates: rawLs?.length ?? 0,
      studySessions: rawSessions?.length ?? 0,
      studySessionItems: rawItems?.length ?? 0,
      studyLogs: rawStudyLogs?.length ?? 0,
      reviewLogs: rawReviewLogs?.length ?? 0,
      fsrsParameterProfiles: rawProfiles?.length ?? 0,
      studyPreferences: rawPrefs?.length ?? 0,
    );

    // If envelope/checksum/top-level arrays already failed, abort before DB read.
    if (issues.isNotEmpty) {
      return _ParsedBackup(
        payloadSha256: declaredSha256,
        exportedAtUtc: exportedAtUtc,
        counts: counts,
        issues: issues,
      );
    }

    // Parse & strictly validate every table row.
    String? reqText(Map<String, Object?> m, String k, String path) {
      final v = m[k];
      if (v is! String || v.trim().isEmpty) {
        addIssue('$path.$k', 'backup.invalid_field');
        return null;
      }
      return v;
    }

    String? optText(Map<String, Object?> m, String k, String path) {
      final v = m[k];
      if (v == null) return null;
      if (v is! String) {
        addIssue('$path.$k', 'backup.invalid_type');
        return null;
      }
      return v;
    }

    int? reqInt(Map<String, Object?> m, String k, String path, {int? min}) {
      final v = m[k];
      if (v is! int || (min != null && v < min)) {
        addIssue('$path.$k', 'backup.invalid_field');
        return null;
      }
      return v;
    }

    int? optInt(Map<String, Object?> m, String k, String path, {int? min}) {
      final v = m[k];
      if (v == null) return null;
      if (v is! int || (min != null && v < min)) {
        addIssue('$path.$k', 'backup.invalid_field');
        return null;
      }
      return v;
    }

    double? optDouble(Map<String, Object?> m, String k, String path) {
      final v = m[k];
      if (v == null) return null;
      if (v is! num || !v.isFinite) {
        addIssue('$path.$k', 'backup.invalid_field');
        return null;
      }
      return v.toDouble();
    }

    bool? reqBool(Map<String, Object?> m, String k, String path) {
      final v = m[k];
      if (v is! bool) {
        addIssue('$path.$k', 'backup.invalid_type');
        return null;
      }
      return v;
    }

    // 1. learningStates
    final learningStates = <Map<String, Object?>>[];
    final lsKeys = <(String, String)>{};
    for (var i = 0; i < rawLs!.length; i++) {
      final path = '\$.payload.learningStates[$i]';
      final m = rawLs[i];
      if (m is! Map<String, Object?>) {
        addIssue(path, 'backup.invalid_type');
        continue;
      }
      allowOnly(m, const {
        'contentType',
        'contentId',
        'stage',
        'lastStudiedAt',
        'studyCount',
        'dueAt',
        'fsrsStateJson',
        'fsrsDueAt',
        'fsrsVersion',
        'schedulerEngine',
        'paramsProfileId',
        'fsrsState',
        'stability',
        'difficulty',
        'reps',
        'lapses',
        'scheduledDays',
        'consecutiveLapses',
        'consecutiveGoodAfterLeech',
        'isLeech',
        'buriedUntilDay',
      }, path);
      final type = reqText(m, 'contentType', path);
      final cid = reqText(m, 'contentId', path);
      final stage = reqText(m, 'stage', path);
      final lastStudiedAt = optInt(m, 'lastStudiedAt', path);
      final studyCount = reqInt(m, 'studyCount', path, min: 0);
      final dueAt = optInt(m, 'dueAt', path);
      final fsrsStateJson = optText(m, 'fsrsStateJson', path);
      final fsrsDueAt = optInt(m, 'fsrsDueAt', path);
      final fsrsVersion = optText(m, 'fsrsVersion', path);
      final schedulerEngine = optText(m, 'schedulerEngine', path);
      final paramsProfileId = optText(m, 'paramsProfileId', path);
      final fsrsState = optText(m, 'fsrsState', path);
      final stability = optDouble(m, 'stability', path);
      final difficulty = optDouble(m, 'difficulty', path);
      final reps = reqInt(m, 'reps', path, min: 0);
      final lapses = reqInt(m, 'lapses', path, min: 0);
      final scheduledDays = optInt(m, 'scheduledDays', path, min: 0);
      final consecutiveLapses = reqInt(m, 'consecutiveLapses', path, min: 0);
      final consecutiveGoodAfterLeech = reqInt(
        m,
        'consecutiveGoodAfterLeech',
        path,
        min: 0,
      );
      final isLeech = reqBool(m, 'isLeech', path);
      final buriedUntilDay = optText(m, 'buriedUntilDay', path);

      if (type != null && knownEnum(ContentType.values, type) == null) {
        addIssue('$path.contentType', 'backup.invalid_enum');
      }
      if (stage != null &&
          !LearningStage.values.any((s) => s.storageValue == stage)) {
        unknownSchedulerCount++;
        addIssue('$path.stage', 'backup.unsupported_scheduler');
      }
      final record = <String, Object?>{
        'contentType': type,
        'contentId': cid,
        'stage': stage,
        'lastStudiedAt': lastStudiedAt,
        'studyCount': studyCount,
        'dueAt': dueAt,
        'fsrsStateJson': fsrsStateJson,
        'fsrsDueAt': fsrsDueAt,
        'fsrsVersion': fsrsVersion,
        'schedulerEngine': schedulerEngine,
        'paramsProfileId': paramsProfileId,
        'fsrsState': fsrsState,
        'stability': stability,
        'difficulty': difficulty,
        'reps': reps,
        'lapses': lapses,
        'scheduledDays': scheduledDays,
        'consecutiveLapses': consecutiveLapses,
        'consecutiveGoodAfterLeech': consecutiveGoodAfterLeech,
        'isLeech': isLeech,
        'buriedUntilDay': buriedUntilDay,
      };
      if (!_hasSupportedLearningStateScheduler(record)) {
        unknownSchedulerCount++;
        addIssue(path, 'backup.unsupported_scheduler');
      }
      if (type != null && cid != null && !lsKeys.add((type, cid))) {
        addIssue(path, 'backup.duplicate_record');
      }
      learningStates.add(record);
    }

    // 2. studySessions
    final studySessions = <Map<String, Object?>>[];
    final sessionIds = <String>{};
    for (var i = 0; i < rawSessions!.length; i++) {
      final path = '\$.payload.studySessions[$i]';
      final m = rawSessions[i];
      if (m is! Map<String, Object?>) {
        addIssue(path, 'backup.invalid_type');
        continue;
      }
      allowOnly(m, const {
        'id',
        'mode',
        'status',
        'startedAt',
        'finishedAt',
        'itemCount',
        'completedCount',
        'skippedCount',
      }, path);
      final id = reqText(m, 'id', path);
      final mode = reqText(m, 'mode', path);
      final status = reqText(m, 'status', path);
      final startedAt = reqInt(m, 'startedAt', path);
      final finishedAt = optInt(m, 'finishedAt', path);
      final itemCount = reqInt(m, 'itemCount', path, min: 1);
      final completedCount = reqInt(m, 'completedCount', path, min: 0);
      final skippedCount = reqInt(m, 'skippedCount', path, min: 0);
      if (mode != null && knownEnum(StudyMode.values, mode) == null) {
        addIssue('$path.mode', 'backup.invalid_enum');
      }
      if (status != null &&
          knownEnum(StudySessionStatus.values, status) == null) {
        addIssue('$path.status', 'backup.invalid_enum');
      }
      if (startedAt != null && finishedAt != null && finishedAt < startedAt) {
        addIssue('$path.finishedAt', 'backup.invalid_field');
      }
      if (itemCount != null &&
          completedCount != null &&
          skippedCount != null &&
          completedCount + skippedCount > itemCount) {
        addIssue(path, 'backup.invalid_field');
      }
      if (id != null && !sessionIds.add(id)) {
        addIssue(path, 'backup.duplicate_record');
      }
      studySessions.add({
        'id': id,
        'mode': mode,
        'status': status,
        'startedAt': startedAt,
        'finishedAt': finishedAt,
        'itemCount': itemCount,
        'completedCount': completedCount,
        'skippedCount': skippedCount,
      });
    }

    // 3. studySessionItems
    final studySessionItems = <Map<String, Object?>>[];
    final itemKeys = <(String, String)>{};
    for (var i = 0; i < rawItems!.length; i++) {
      final path = '\$.payload.studySessionItems[$i]';
      final m = rawItems[i];
      if (m is! Map<String, Object?>) {
        addIssue(path, 'backup.invalid_type');
        continue;
      }
      allowOnly(m, const {
        'sessionId',
        'itemId',
        'contentType',
        'prompt',
        'answer',
        'hintsJson',
        'position',
      }, path);
      final sid = reqText(m, 'sessionId', path);
      final iid = reqText(m, 'itemId', path);
      final type = reqText(m, 'contentType', path);
      final prompt = m['prompt'];
      final answer = m['answer'];
      final hintsJson = reqText(m, 'hintsJson', path);
      final position = reqInt(m, 'position', path, min: 1);
      if (prompt is! String) addIssue('$path.prompt', 'backup.invalid_type');
      if (answer is! String) addIssue('$path.answer', 'backup.invalid_type');
      if (type != null && knownEnum(ContentType.values, type) == null) {
        addIssue('$path.contentType', 'backup.invalid_enum');
      }
      if (sid != null && iid != null && !itemKeys.add((sid, iid))) {
        addIssue(path, 'backup.duplicate_record');
      }
      studySessionItems.add({
        'sessionId': sid,
        'itemId': iid,
        'contentType': type,
        'prompt': prompt,
        'answer': answer,
        'hintsJson': hintsJson,
        'position': position,
      });
    }

    // 4. studyLogs
    final studyLogs = <Map<String, Object?>>[];
    final studyLogIds = <String>{};
    for (var i = 0; i < rawStudyLogs!.length; i++) {
      final path = '\$.payload.studyLogs[$i]';
      final m = rawStudyLogs[i];
      if (m is! Map<String, Object?>) {
        addIssue(path, 'backup.invalid_type');
        continue;
      }
      allowOnly(m, const {
        'id',
        'sessionId',
        'contentType',
        'contentId',
        'outcome',
        'answeredAt',
        'responseMs',
      }, path);
      final id = reqText(m, 'id', path);
      final sid = reqText(m, 'sessionId', path);
      final type = reqText(m, 'contentType', path);
      final cid = reqText(m, 'contentId', path);
      final outcome = reqText(m, 'outcome', path);
      final answeredAt = reqInt(m, 'answeredAt', path);
      final responseMs = optInt(m, 'responseMs', path, min: 0);
      if (type != null && knownEnum(ContentType.values, type) == null) {
        addIssue('$path.contentType', 'backup.invalid_enum');
      }
      if (outcome != null && knownEnum(AnswerOutcome.values, outcome) == null) {
        addIssue('$path.outcome', 'backup.invalid_enum');
      }
      if (id != null && !studyLogIds.add(id)) {
        addIssue(path, 'backup.duplicate_record');
      }
      studyLogs.add({
        'id': id,
        'sessionId': sid,
        'contentType': type,
        'contentId': cid,
        'outcome': outcome,
        'answeredAt': answeredAt,
        'responseMs': responseMs,
      });
    }

    // 5. reviewLogs
    final reviewLogs = <Map<String, Object?>>[];
    final reviewLogIds = <String>{};
    for (var i = 0; i < rawReviewLogs!.length; i++) {
      final path = '\$.payload.reviewLogs[$i]';
      final m = rawReviewLogs[i];
      if (m is! Map<String, Object?>) {
        addIssue(path, 'backup.invalid_type');
        continue;
      }
      allowOnly(m, const {
        'id',
        'sessionId',
        'contentType',
        'contentId',
        'rating',
        'usedHint',
        'responseMs',
        'reviewedAt',
        'learningDay',
        'elapsedDays',
        'scheduledDays',
        'schedulerEngine',
        'schedulerVersion',
        'paramsProfileId',
        'stateBeforeJson',
        'stateAfterJson',
      }, path);
      final id = reqText(m, 'id', path);
      final sid = optText(m, 'sessionId', path);
      final type = reqText(m, 'contentType', path);
      final cid = reqText(m, 'contentId', path);
      final rating = reqText(m, 'rating', path);
      final usedHint = reqBool(m, 'usedHint', path);
      final responseMs = optInt(m, 'responseMs', path, min: 0);
      final reviewedAt = reqInt(m, 'reviewedAt', path);
      final learningDay = reqText(m, 'learningDay', path);
      final elapsedDays = reqInt(m, 'elapsedDays', path, min: 0);
      final scheduledDays = reqInt(m, 'scheduledDays', path, min: 0);
      final engine = reqText(m, 'schedulerEngine', path);
      final version = reqText(m, 'schedulerVersion', path);
      final profileId = reqText(m, 'paramsProfileId', path);
      final beforeJson = reqText(m, 'stateBeforeJson', path);
      final afterJson = reqText(m, 'stateAfterJson', path);
      if (type != null && knownEnum(ContentType.values, type) == null) {
        addIssue('$path.contentType', 'backup.invalid_enum');
      }
      if (rating != null && knownEnum(FsrsRating.values, rating) == null) {
        addIssue('$path.rating', 'backup.invalid_enum');
      }
      if ((engine != null && !_supportedSchedulerEngines.contains(engine)) ||
          (version != null && !_supportedVersions.contains(version))) {
        unknownSchedulerCount++;
        addIssue(path, 'backup.unsupported_scheduler');
      }
      if (id != null && !reviewLogIds.add(id)) {
        addIssue(path, 'backup.duplicate_record');
      }
      reviewLogs.add({
        'id': id,
        'sessionId': sid,
        'contentType': type,
        'contentId': cid,
        'rating': rating,
        'usedHint': usedHint,
        'responseMs': responseMs,
        'reviewedAt': reviewedAt,
        'learningDay': learningDay,
        'elapsedDays': elapsedDays,
        'scheduledDays': scheduledDays,
        'schedulerEngine': engine,
        'schedulerVersion': version,
        'paramsProfileId': profileId,
        'stateBeforeJson': beforeJson,
        'stateAfterJson': afterJson,
      });
    }

    // 6. fsrsParameterProfiles
    final profiles = <Map<String, Object?>>[];
    final profileIds = <String>{};
    var activeIncomingProfileCount = 0;
    for (var i = 0; i < rawProfiles!.length; i++) {
      final path = '\$.payload.fsrsParameterProfiles[$i]';
      final m = rawProfiles[i];
      if (m is! Map<String, Object?>) {
        addIssue(path, 'backup.invalid_type');
        continue;
      }
      allowOnly(m, const {
        'id',
        'engineName',
        'engineVersion',
        'paramsVersion',
        'weightsJson',
        'desiredRetention',
        'sampleCount',
        'evalMetricJson',
        'isDefault',
        'isActive',
        'createdAt',
      }, path);
      final id = reqText(m, 'id', path);
      final engineName = reqText(m, 'engineName', path);
      final engineVersion = reqText(m, 'engineVersion', path);
      final paramsVersion = reqText(m, 'paramsVersion', path);
      final weightsJson = reqText(m, 'weightsJson', path);
      final desiredRetention = optDouble(m, 'desiredRetention', path);
      final sampleCount = reqInt(m, 'sampleCount', path, min: 0);
      final evalMetricJson = optText(m, 'evalMetricJson', path);
      final isDefault = reqBool(m, 'isDefault', path);
      final isActive = reqBool(m, 'isActive', path);
      final createdAt = reqInt(m, 'createdAt', path);
      if (desiredRetention == null ||
          desiredRetention <= 0 ||
          desiredRetention >= 1) {
        addIssue('$path.desiredRetention', 'backup.invalid_field');
      }
      if (engineName != null &&
          !_supportedProfileEngines.contains(engineName)) {
        unknownSchedulerCount++;
        addIssue('$path.engineName', 'backup.unsupported_scheduler');
      }
      if (weightsJson != null && !_isValidFsrsWeightsJson(weightsJson)) {
        addIssue('$path.weightsJson', 'backup.invalid_field');
      }
      if (evalMetricJson != null && !_isValidJsonText(evalMetricJson)) {
        addIssue('$path.evalMetricJson', 'backup.invalid_field');
      }
      if (isActive == true) {
        activeIncomingProfileCount++;
      }
      if (id != null && !profileIds.add(id)) {
        addIssue(path, 'backup.duplicate_record');
      }
      profiles.add({
        'id': id,
        'engineName': engineName,
        'engineVersion': engineVersion,
        'paramsVersion': paramsVersion,
        'weightsJson': weightsJson,
        'desiredRetention': desiredRetention,
        'sampleCount': sampleCount,
        'evalMetricJson': evalMetricJson,
        'isDefault': isDefault,
        'isActive': isActive,
        'createdAt': createdAt,
      });
    }
    if (activeIncomingProfileCount > 1) {
      addIssue(r'$.payload.fsrsParameterProfiles', 'backup.invalid_field');
    }

    // 7. studyPreferences (strict allowlist + value range check)
    final preferences = <Map<String, Object?>>[];
    final prefKeys = <String>{};
    for (var i = 0; i < rawPrefs!.length; i++) {
      final path = '\$.payload.studyPreferences[$i]';
      final m = rawPrefs[i];
      if (m is! Map<String, Object?>) {
        addIssue(path, 'backup.invalid_type');
        continue;
      }
      allowOnly(m, const {'key', 'value', 'valueType', 'updatedAt'}, path);
      final key = reqText(m, 'key', path);
      final value = reqText(m, 'value', path);
      final valueType = reqText(m, 'valueType', path);
      final updatedAt = reqInt(m, 'updatedAt', path);
      if (key != null && !_allowedPreferenceKeys.contains(key)) {
        addIssue('$path.key', 'backup.invalid_preference');
      } else if (key != null && value != null && !_validPrefValue(key, value)) {
        addIssue('$path.value', 'backup.invalid_preference');
      }
      if (key != null && !prefKeys.add(key)) {
        addIssue(path, 'backup.duplicate_record');
      }
      preferences.add({
        'key': key,
        'value': value,
        'valueType': valueType,
        'updatedAt': updatedAt,
      });
    }

    // Even if there are unsupported_scheduler issues, still run _buildMergePlan
    // only when structural fields are intact (no invalid_type/invalid_field).
    final hasStructuralError = issues.any(
      (i) => i.code != 'backup.unsupported_scheduler',
    );
    return _ParsedBackup(
      payloadSha256: declaredSha256,
      exportedAtUtc: exportedAtUtc,
      counts: counts,
      issues: issues,
      unknownSchedulerCount: unknownSchedulerCount,
      payload: hasStructuralError
          ? null
          : _BackupPayload(
              learningStates: learningStates,
              studySessions: studySessions,
              studySessionItems: studySessionItems,
              studyLogs: studyLogs,
              reviewLogs: reviewLogs,
              fsrsParameterProfiles: profiles,
              studyPreferences: preferences,
            ),
    );
  }

  // ---------------------------------------------------------------------------
  // Row Conversion & Merge Predicates
  // ---------------------------------------------------------------------------

  bool _hasSupportedLearningStateScheduler(Map<String, Object?> row) {
    final engine = row['schedulerEngine'] as String?;
    if (engine != null && !_supportedSchedulerEngines.contains(engine)) {
      return false;
    }
    final version = row['fsrsVersion'] as String?;
    if (version != null && !_supportedVersions.contains(version)) return false;
    final state = row['fsrsState'] as String?;
    if (state != null && FsrsMemoryState.fromStorage(state) == null) {
      return false;
    }
    final stage = row['stage'] as String?;
    if (stage != null &&
        !LearningStage.values.any((s) => s.storageValue == stage)) {
      return false;
    }
    return true;
  }

  int _stageRank(String stage) => switch (stage) {
    'new' => 0,
    'learning' => 1,
    'learned' => 2,
    _ => -1,
  };

  /// Returns true when [candidate] represents strictly newer, non-regressing
  /// progress relative to [other].
  bool _isStrictlyAhead(
    Map<String, Object?> candidate,
    Map<String, Object?> other,
  ) {
    final candStage = _stageRank(candidate['stage']! as String);
    final otherStage = _stageRank(other['stage']! as String);
    if (candStage < otherStage) return false;

    final candCount = candidate['studyCount']! as int;
    final otherCount = other['studyCount']! as int;
    if (candCount < otherCount) return false;

    final candReps = candidate['reps']! as int;
    final otherReps = other['reps']! as int;
    if (candReps < otherReps) return false;

    final candLapses = candidate['lapses']! as int;
    final otherLapses = other['lapses']! as int;
    if (candLapses < otherLapses) return false;

    final candTime = candidate['lastStudiedAt'] as int?;
    final otherTime = other['lastStudiedAt'] as int?;
    if (otherTime != null && (candTime == null || candTime < otherTime)) {
      return false;
    }

    // Cannot downgrade an FSRS-scheduled card back to a v1-only unscheduled row.
    if (other['fsrsState'] != null && candidate['fsrsState'] == null) {
      return false;
    }

    return candReps > otherReps ||
        candCount > otherCount ||
        (candTime ?? -1) > (otherTime ?? -1) ||
        candStage > otherStage ||
        (other['fsrsState'] == null && candidate['fsrsState'] != null);
  }

  bool _isValidFsrsWeightsJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List || decoded.length != _expectedFsrsWeightCount) {
        return false;
      }
      for (final item in decoded) {
        if (item is! num || !item.toDouble().isFinite) {
          return false;
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _isValidJsonText(String raw) {
    try {
      jsonDecode(raw);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Resolves the single active profile ID after merging local and incoming
  /// `fsrs_parameter_profiles`:
  /// - If backup has no active profile, keep local active profile.
  /// - If local has no active profile, activate incoming active profile.
  /// - If both point to the same ID, keep it (idempotent).
  /// - If local active is default and incoming active is custom, switch to the
  ///   incoming custom profile.
  /// - If both are custom, prefer the newer `createdAt` profile.
  /// - If local active is custom and incoming active is default, keep local
  ///   custom so importing an older default-only backup does not regress it.
  String? _resolveActiveProfileId({
    required Map<String, Object?>? localActive,
    required Map<String, Object?>? incomingActive,
  }) {
    if (incomingActive == null) {
      return localActive?['id'] as String?;
    }
    if (localActive == null) {
      return incomingActive['id'] as String;
    }
    final localId = localActive['id']! as String;
    final incomingId = incomingActive['id']! as String;
    if (localId == incomingId) {
      return localId;
    }
    final localIsDefault = localActive['isDefault'] == true;
    final incomingIsDefault = incomingActive['isDefault'] == true;
    if (localIsDefault && !incomingIsDefault) {
      return incomingId;
    }
    if (!localIsDefault && incomingIsDefault) {
      return localId;
    }
    final incomingCreatedAt = incomingActive['createdAt']! as int;
    final localCreatedAt = localActive['createdAt']! as int;
    return incomingCreatedAt > localCreatedAt ? incomingId : localId;
  }

  bool _profileMatches(
    Map<String, Object?> local,
    Map<String, Object?> incoming,
  ) {
    if (_mapsEqual(local, incoming)) return true;
    // `isActive` is a mutable activation pointer reconciled separately under
    // the single-active invariant; immutable profile parameters must still
    // match strictly.
    final localCopy = Map<String, Object?>.of(local)..remove('isActive');
    final incCopy = Map<String, Object?>.of(incoming)..remove('isActive');
    if (local['isDefault'] == true && incoming['isDefault'] == true) {
      // Two devices auto-bootstrapping the built-in default profile have
      // different `createdAt` timestamps but identical semantic parameters.
      localCopy.remove('createdAt');
      incCopy.remove('createdAt');
    }
    return _mapsEqual(localCopy, incCopy);
  }

  bool _mapsEqual(Map<String, Object?> a, Map<String, Object?> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      final bv = b[entry.key];
      if (entry.value != bv) return false;
    }
    return true;
  }

  bool _validPrefValue(String key, String raw) => switch (key) {
    DriftStudyPreferencesRepository.keyDailyNewLimit => (() {
      final v = int.tryParse(raw);
      return v != null &&
          v >= StudyPreferences.minDailyNewLimit &&
          v <= StudyPreferences.maxDailyNewLimit;
    })(),
    DriftStudyPreferencesRepository.keyDailyReviewSoftCap => (() {
      final v = int.tryParse(raw);
      return v != null &&
          v >= StudyPreferences.minDailyReviewSoftCap &&
          v <= StudyPreferences.maxDailyReviewSoftCap;
    })(),
    DriftStudyPreferencesRepository.keyDesiredRetention => (() {
      final v = double.tryParse(raw);
      return v != null &&
          v.isFinite &&
          v >= StudyPreferences.minDesiredRetention &&
          v <= StudyPreferences.maxDesiredRetention;
    })(),
    DriftStudyPreferencesRepository.keyRatingMode =>
      ReviewRatingMode.fromStorage(raw) != null,
    DriftStudyPreferencesRepository.keySiblingBuryingEnabled =>
      raw == 'true' || raw == 'false',
    DriftStudyPreferencesRepository.keyLearningDayStartHour => (() {
      final v = int.tryParse(raw);
      return v != null &&
          v >= StudyPreferences.minLearningDayStartHour &&
          v <= StudyPreferences.maxLearningDayStartHour;
    })(),
    DriftStudyPreferencesRepository.keyDailyReminderEnabled =>
      raw == 'true' || raw == 'false',
    DriftStudyPreferencesRepository.keyDailyReminderHour => (() {
      final v = int.tryParse(raw);
      return v != null &&
          v >= StudyPreferences.minDailyReminderHour &&
          v <= StudyPreferences.maxDailyReminderHour;
    })(),
    DriftStudyPreferencesRepository.keyDailyReminderMinute => (() {
      final v = int.tryParse(raw);
      return v != null &&
          v >= StudyPreferences.minDailyReminderMinute &&
          v <= StudyPreferences.maxDailyReminderMinute;
    })(),
    DriftStudyPreferencesRepository.keyPronunciationAccent =>
      PronunciationAccent.fromStorage(raw) != null,
    DriftStudyPreferencesRepository.keyAutoPlayPronunciation =>
      raw == 'true' || raw == 'false',
    _ => false,
  };

  Map<String, Object?> _learningStateRowToJson(QueryRow r) => {
    'contentType': r.read<String>('content_type'),
    'contentId': r.read<String>('content_id'),
    'stage': r.read<String>('stage'),
    'lastStudiedAt': r.readNullable<int>('last_studied_at'),
    'studyCount': r.read<int>('study_count'),
    'dueAt': r.readNullable<int>('due_at'),
    'fsrsStateJson': r.readNullable<String>('fsrs_state_json'),
    'fsrsDueAt': r.readNullable<int>('fsrs_due_at'),
    'fsrsVersion': r.readNullable<String>('fsrs_version'),
    'schedulerEngine': r.readNullable<String>('scheduler_engine'),
    'paramsProfileId': r.readNullable<String>('params_profile_id'),
    'fsrsState': r.readNullable<String>('fsrs_state'),
    'stability': r.readNullable<double>('stability'),
    'difficulty': r.readNullable<double>('difficulty'),
    'reps': r.read<int>('reps'),
    'lapses': r.read<int>('lapses'),
    'scheduledDays': r.readNullable<int>('scheduled_days'),
    'consecutiveLapses': r.read<int>('consecutive_lapses'),
    'consecutiveGoodAfterLeech': r.read<int>('consecutive_good_after_leech'),
    'isLeech': r.read<int>('is_leech') == 1,
    'buriedUntilDay': r.readNullable<String>('buried_until_day'),
  };

  Map<String, Object?> _studySessionRowToJson(QueryRow r) => {
    'id': r.read<String>('id'),
    'mode': r.read<String>('mode'),
    'status': r.read<String>('status'),
    'startedAt': r.read<int>('started_at'),
    'finishedAt': r.readNullable<int>('finished_at'),
    'itemCount': r.read<int>('item_count'),
    'completedCount': r.read<int>('completed_count'),
    'skippedCount': r.read<int>('skipped_count'),
  };

  Map<String, Object?> _studySessionItemRowToJson(QueryRow r) => {
    'sessionId': r.read<String>('session_id'),
    'itemId': r.read<String>('item_id'),
    'contentType': r.read<String>('content_type'),
    'prompt': r.read<String>('prompt'),
    'answer': r.read<String>('answer'),
    'hintsJson': r.read<String>('hints_json'),
    'position': r.read<int>('position'),
  };

  Map<String, Object?> _studyLogRowToJson(QueryRow r) => {
    'id': r.read<String>('id'),
    'sessionId': r.read<String>('session_id'),
    'contentType': r.read<String>('content_type'),
    'contentId': r.read<String>('content_id'),
    'outcome': r.read<String>('outcome'),
    'answeredAt': r.read<int>('answered_at'),
    'responseMs': r.readNullable<int>('response_ms'),
  };

  Map<String, Object?> _reviewLogRowToJson(QueryRow r) => {
    'id': r.read<String>('id'),
    'sessionId': r.readNullable<String>('session_id'),
    'contentType': r.read<String>('content_type'),
    'contentId': r.read<String>('content_id'),
    'rating': r.read<String>('rating'),
    'usedHint': r.read<int>('used_hint') == 1,
    'responseMs': r.readNullable<int>('response_ms'),
    'reviewedAt': r.read<int>('reviewed_at'),
    'learningDay': r.read<String>('learning_day'),
    'elapsedDays': r.read<int>('elapsed_days'),
    'scheduledDays': r.read<int>('scheduled_days'),
    'schedulerEngine': r.read<String>('scheduler_engine'),
    'schedulerVersion': r.read<String>('scheduler_version'),
    'paramsProfileId': r.read<String>('params_profile_id'),
    'stateBeforeJson': r.read<String>('state_before_json'),
    'stateAfterJson': r.read<String>('state_after_json'),
  };

  Map<String, Object?> _profileRowToJson(QueryRow r) => {
    'id': r.read<String>('id'),
    'engineName': r.read<String>('engine_name'),
    'engineVersion': r.read<String>('engine_version'),
    'paramsVersion': r.read<String>('params_version'),
    'weightsJson': r.read<String>('weights_json'),
    'desiredRetention': r.read<double>('desired_retention'),
    'sampleCount': r.read<int>('sample_count'),
    'evalMetricJson': r.readNullable<String>('eval_metric_json'),
    'isDefault': r.read<int>('is_default') == 1,
    'isActive': r.read<int>('is_active') == 1,
    'createdAt': r.read<int>('created_at'),
  };

  Map<String, Object?> _preferenceRowToJson(QueryRow r) => {
    'key': r.read<String>('key'),
    'value': r.read<String>('value'),
    'valueType': r.read<String>('value_type'),
    'updatedAt': r.read<int>('updated_at'),
  };

  static Object? _canonicalizeJson(Object? value) {
    if (value is Map) {
      final sortedKeys = value.keys.map((k) => k as String).toList()..sort();
      return <String, Object?>{
        for (final k in sortedKeys) k: _canonicalizeJson(value[k]),
      };
    }
    if (value is List) {
      return [for (final item in value) _canonicalizeJson(item)];
    }
    return value;
  }

  static String _computeSha256(Object? canonicalPayload) =>
      sha256.convert(utf8.encode(jsonEncode(canonicalPayload))).toString();
}

final class _ParsedBackup {
  const _ParsedBackup({
    this.payloadSha256,
    this.exportedAtUtc,
    required this.counts,
    required this.issues,
    this.unknownSchedulerCount = 0,
    this.payload,
  });

  final String? payloadSha256;
  final DateTime? exportedAtUtc;
  final StudyBackupCounts counts;
  final List<StudyBackupIssue> issues;
  final int unknownSchedulerCount;
  final _BackupPayload? payload;
}

final class _BackupPayload {
  const _BackupPayload({
    required this.learningStates,
    required this.studySessions,
    required this.studySessionItems,
    required this.studyLogs,
    required this.reviewLogs,
    required this.fsrsParameterProfiles,
    required this.studyPreferences,
  });

  final List<Map<String, Object?>> learningStates;
  final List<Map<String, Object?>> studySessions;
  final List<Map<String, Object?>> studySessionItems;
  final List<Map<String, Object?>> studyLogs;
  final List<Map<String, Object?>> reviewLogs;
  final List<Map<String, Object?>> fsrsParameterProfiles;
  final List<Map<String, Object?>> studyPreferences;
}

final class _MergePlan {
  const _MergePlan({
    required this.preview,
    required this.issues,
    required this.insertProfiles,
    required this.desiredActiveProfileId,
    required this.needsActiveProfileSync,
    required this.upsertPrefs,
    required this.insertSessions,
    required this.insertSessionItems,
    required this.insertStudyLogs,
    required this.insertReviewLogs,
    required this.insertLearningStates,
    required this.updateLearningStates,
  });

  final StudyBackupMergePreview preview;
  final List<StudyBackupIssue> issues;
  final List<Map<String, Object?>> insertProfiles;
  final String? desiredActiveProfileId;
  final bool needsActiveProfileSync;
  final List<Map<String, Object?>> upsertPrefs;
  final List<Map<String, Object?>> insertSessions;
  final List<Map<String, Object?>> insertSessionItems;
  final List<Map<String, Object?>> insertStudyLogs;
  final List<Map<String, Object?>> insertReviewLogs;
  final List<Map<String, Object?>> insertLearningStates;
  final List<Map<String, Object?>> updateLearningStates;
}

final class _BackupRejected implements Exception {
  const _BackupRejected(this.failure);
  final DomainFailure failure;
}

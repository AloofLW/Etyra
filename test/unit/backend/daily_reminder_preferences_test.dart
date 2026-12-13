import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/backup/application/study_backup_use_cases.dart';
import 'package:etyra/features/backup/data/drift_study_backup_repository.dart';
import 'package:etyra/features/review/application/review_use_cases.dart';
import 'package:etyra/features/review/data/drift_study_preferences_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_test_support.dart';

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

String _resign(Map<String, dynamic> envelope) {
  final canonicalPayload = _canonicalize(envelope['payload']);
  envelope['payloadSha256'] = sha256
      .convert(utf8.encode(jsonEncode(canonicalPayload)))
      .toString();
  return jsonEncode(envelope);
}

Future<int> _prefRowCount(AppDatabase db) async =>
    (await db
            .customSelect('SELECT COUNT(*) AS n FROM study_preferences')
            .getSingle())
        .read<int>('n');

void main() {
  final t0 = DateTime.utc(2026, 12, 13, 10, 0);

  group('StudyPreferences daily reminder persistence & validation', () {
    late AppDatabase db;
    late DriftStudyPreferencesRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DriftStudyPreferencesRepository(db, clock: () => t0);
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'returns defaults and persists valid boundaries (00:00 and 23:59)',
      () async {
        final initial = _value(await GetStudyPreferences(repo)());
        expect(initial.dailyReminderEnabled, isFalse);
        expect(initial.dailyReminderHour, 20);
        expect(initial.dailyReminderMinute, 0);
        expect(initial.isValid, isTrue);

        final midnight = initial.copyWith(
          dailyReminderEnabled: true,
          dailyReminderHour: 0,
          dailyReminderMinute: 0,
        );
        expect(midnight, isNot(equals(initial)));
        expect(_value(await UpdateStudyPreferences(repo)(midnight)), midnight);
        expect(_value(await GetStudyPreferences(repo)()), midnight);

        final lateNight = midnight.copyWith(
          dailyReminderHour: 23,
          dailyReminderMinute: 59,
        );
        expect(
          _value(await UpdateStudyPreferences(repo)(lateNight)),
          lateNight,
        );
        final readBack = _value(await GetStudyPreferences(repo)());
        expect(readBack.dailyReminderEnabled, isTrue);
        expect(readBack.dailyReminderHour, 23);
        expect(readBack.dailyReminderMinute, 59);
        expect(readBack.hashCode, lateNight.hashCode);
      },
    );

    test(
      'rejects out-of-range reminder times on write and corrupt rows on read',
      () async {
        final invalidCases = [
          StudyPreferences.defaults.copyWith(dailyReminderHour: -1),
          StudyPreferences.defaults.copyWith(dailyReminderHour: 24),
          StudyPreferences.defaults.copyWith(dailyReminderMinute: -1),
          StudyPreferences.defaults.copyWith(dailyReminderMinute: 60),
        ];

        for (final bad in invalidCases) {
          expect(bad.isValid, isFalse);
          expect(
            _failure(
              await UpdateStudyPreferences(repo)(bad),
              FailureKind.validation,
            ).messageKey,
            'review.invalid_preferences',
          );
        }
        expect(await _prefRowCount(db), 0);

        // Corrupt boolean row in DB -> Storage failure.
        await db.customStatement(
          "INSERT INTO study_preferences VALUES ('daily_reminder_enabled', 'maybe', 'bool', 1000)",
        );
        expect(
          _failure(
            await GetStudyPreferences(repo)(),
            FailureKind.storage,
          ).messageKey,
          'storage.invalid_preferences',
        );

        // Corrupt non-numeric hour row in DB -> Storage failure.
        await db.customStatement('DELETE FROM study_preferences');
        await db.customStatement(
          "INSERT INTO study_preferences VALUES ('daily_reminder_hour', 'twenty', 'int', 1000)",
        );
        expect(
          _failure(
            await GetStudyPreferences(repo)(),
            FailureKind.storage,
          ).messageKey,
          'storage.invalid_preferences',
        );

        // Out-of-range minute row in DB -> Storage failure.
        await db.customStatement('DELETE FROM study_preferences');
        await db.customStatement(
          "INSERT INTO study_preferences VALUES ('daily_reminder_minute', '60', 'int', 1000)",
        );
        expect(
          _failure(
            await GetStudyPreferences(repo)(),
            FailureKind.storage,
          ).messageKey,
          'storage.invalid_preferences',
        );
      },
    );

    test('legacy 6-key DB falls back cleanly to reminder defaults while ignoring future keys', () async {
      await db.customStatement(
        "INSERT INTO study_preferences VALUES "
        "('daily_new_limit', '20', 'int', 1000),"
        "('daily_review_soft_cap', '120', 'int', 1000),"
        "('desired_retention', '0.88', 'double', 1000),"
        "('rating_mode', 'two_key', 'string', 1000),"
        "('sibling_burying_enabled', 'false', 'bool', 1000),"
        "('learning_day_start_hour', '5', 'int', 1000),"
        "('future_v5_flag', 'enabled', 'string', 1000)",
      );

      final loaded = _value(await GetStudyPreferences(repo)());
      expect(loaded.dailyNewLimit, 20);
      expect(loaded.dailyReviewSoftCap, 120);
      expect(loaded.desiredRetention, closeTo(0.88, 1e-9));
      expect(loaded.ratingMode, ReviewRatingMode.twoKey);
      expect(loaded.siblingBuryingEnabled, isFalse);
      expect(loaded.learningDayStartHour, 5);
      // Missing reminder keys fall back to false / 20:00.
      expect(loaded.dailyReminderEnabled, isFalse);
      expect(loaded.dailyReminderHour, 20);
      expect(loaded.dailyReminderMinute, 0);
    });
  });

  group(
    'StudyBackup bidirectional compatibility with daily reminder preferences',
    () {
      test('exports, inspects, merges reminder preferences across DBs, rejects invalid backup values, and imports legacy 6-key backups', () async {
        allowIntentionalMultipleDatabases();
        final sourceDb = AppDatabase(NativeDatabase.memory());
        final targetDb = AppDatabase(NativeDatabase.memory());
        final legacyTargetDb = AppDatabase(NativeDatabase.memory());
        addTearDown(() async {
          await sourceDb.close();
          await targetDb.close();
          await legacyTargetDb.close();
        });

        final sourcePrefsRepo = DriftStudyPreferencesRepository(
          sourceDb,
          clock: () => t0,
        );
        _value(
          await UpdateStudyPreferences(sourcePrefsRepo)(
            StudyPreferences.defaults.copyWith(
              dailyNewLimit: 25,
              dailyReminderEnabled: true,
              dailyReminderHour: 7,
              dailyReminderMinute: 45,
            ),
          ),
        );

        final sourceBackup = DriftStudyBackupRepository(
          sourceDb,
          clock: () => t0,
        );
        final targetBackup = DriftStudyBackupRepository(
          targetDb,
          clock: () => t0,
        );

        // 1. Export & read-only inspect on targetDb.
        final exported = _value(await ExportStudyBackup(sourceBackup)());
        expect(exported.counts.studyPreferences, 11);

        final inspected = _value(
          await InspectStudyBackup(targetBackup)(exported.json),
        );
        expect(inspected.isValid, isTrue);
        expect(inspected.issues, isEmpty);
        expect(inspected.preview.updatedPreferences, 11);
        expect(await _prefRowCount(targetDb), 0);

        // 2. Import merges all 9 preference keys including reminder settings.
        final firstImport = _value(
          await ImportStudyBackup(targetBackup)(exported.json),
        );
        expect(firstImport.alreadyApplied, isFalse);
        final restoredPrefs = _value(
          await GetStudyPreferences(
            DriftStudyPreferencesRepository(targetDb),
          )(),
        );
        expect(restoredPrefs.dailyNewLimit, 25);
        expect(restoredPrefs.dailyReminderEnabled, isTrue);
        expect(restoredPrefs.dailyReminderHour, 7);
        expect(restoredPrefs.dailyReminderMinute, 45);

        // Repeat import is 100% idempotent.
        final repeat = _value(
          await ImportStudyBackup(targetBackup)(exported.json),
        );
        expect(repeat.alreadyApplied, isTrue);
        expect(repeat.applied.totalChanges, 0);

        // 3. Tampered backups with invalid reminder values fail closed with zero writes.
        for (final (key, badVal) in [
          ('daily_reminder_hour', '25'),
          ('daily_reminder_hour', '-1'),
          ('daily_reminder_minute', '-1'),
          ('daily_reminder_minute', '60'),
          ('daily_reminder_enabled', 'yes'),
        ]) {
          final mutated = jsonDecode(exported.json) as Map<String, dynamic>;
          for (final entry in mutated['payload']['studyPreferences'] as List) {
            if (entry['key'] == key) {
              entry['value'] = badVal;
            }
          }
          final badJson = _resign(mutated);
          final badInspect = _value(
            await InspectStudyBackup(
              DriftStudyBackupRepository(legacyTargetDb, clock: () => t0),
            )(badJson),
          );
          expect(badInspect.isValid, isFalse, reason: '$key=$badVal');
          expect(
            badInspect.issues.any((i) => i.code == 'backup.invalid_preference'),
            isTrue,
            reason: '$key=$badVal',
          );
          expect(
            _failure(
              await ImportStudyBackup(
                DriftStudyBackupRepository(legacyTargetDb, clock: () => t0),
              )(badJson),
              FailureKind.validation,
            ).messageKey,
            'backup.invalid_preference',
            reason: '$key=$badVal',
          );
        }
        expect(await _prefRowCount(legacyTargetDb), 0);

        // 4. Legacy v1 backup with ONLY the original 6 keys merges cleanly and
        // falls back to reminder defaults (false / 20:00).
        final legacyEnvelope =
            jsonDecode(exported.json) as Map<String, dynamic>;
        (legacyEnvelope['payload']['studyPreferences'] as List).removeWhere(
          (entry) =>
              entry['key'] == 'daily_reminder_enabled' ||
              entry['key'] == 'daily_reminder_hour' ||
              entry['key'] == 'daily_reminder_minute' ||
              entry['key'] == 'pronunciation_accent' ||
              entry['key'] == 'auto_play_pronunciation',
        );
        final legacyJson = _resign(legacyEnvelope);
        final legacyRepo = DriftStudyBackupRepository(
          legacyTargetDb,
          clock: () => t0,
        );
        final legacyInspect = _value(
          await InspectStudyBackup(legacyRepo)(legacyJson),
        );
        expect(legacyInspect.isValid, isTrue);
        expect(legacyInspect.preview.updatedPreferences, 6);

        final legacyImport = _value(
          await ImportStudyBackup(legacyRepo)(legacyJson),
        );
        expect(legacyImport.alreadyApplied, isFalse);
        final legacyPrefs = _value(
          await GetStudyPreferences(
            DriftStudyPreferencesRepository(legacyTargetDb),
          )(),
        );
        expect(legacyPrefs.dailyNewLimit, 25);
        expect(legacyPrefs.dailyReminderEnabled, isFalse);
        expect(legacyPrefs.dailyReminderHour, 20);
        expect(legacyPrefs.dailyReminderMinute, 0);
      });
    },
  );
}

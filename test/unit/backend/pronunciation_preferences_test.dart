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
  final t0 = DateTime.utc(2026, 12, 13, 12, 0);

  group('StudyPreferences pronunciation persistence & validation', () {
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
      'returns defaults and persists en-US / en-GB and autoPlay toggles',
      () async {
        expect(
          PronunciationAccent.fromStorage('en-US'),
          PronunciationAccent.enUs,
        );
        expect(
          PronunciationAccent.fromStorage('en-GB'),
          PronunciationAccent.enGb,
        );
        expect(PronunciationAccent.fromStorage('fr-FR'), isNull);
        expect(PronunciationAccent.fromStorage('en_US'), isNull);

        final initial = _value(await GetStudyPreferences(repo)());
        expect(initial.pronunciationAccent, PronunciationAccent.enUs);
        expect(initial.autoPlayPronunciation, isFalse);

        final britishAuto = initial.copyWith(
          pronunciationAccent: PronunciationAccent.enGb,
          autoPlayPronunciation: true,
        );
        expect(britishAuto, isNot(equals(initial)));
        expect(
          _value(await UpdateStudyPreferences(repo)(britishAuto)),
          britishAuto,
        );

        final readBack = _value(await GetStudyPreferences(repo)());
        expect(readBack.pronunciationAccent, PronunciationAccent.enGb);
        expect(readBack.autoPlayPronunciation, isTrue);
        expect(readBack.hashCode, britishAuto.hashCode);
        expect(await _prefRowCount(db), 11);

        final usManual = readBack.copyWith(
          pronunciationAccent: PronunciationAccent.enUs,
          autoPlayPronunciation: false,
        );
        expect(_value(await UpdateStudyPreferences(repo)(usManual)), usManual);
        expect(_value(await GetStudyPreferences(repo)()), usManual);
      },
    );

    test(
      'rejects unknown accent with Unsupported and invalid bool with Storage',
      () async {
        await db.customStatement(
          "INSERT INTO study_preferences VALUES ('pronunciation_accent', 'fr-FR', 'string', 1000)",
        );
        expect(
          _failure(
            await GetStudyPreferences(repo)(),
            FailureKind.unsupported,
          ).messageKey,
          'review.unknown_pronunciation_accent',
        );

        await db.customStatement('DELETE FROM study_preferences');
        await db.customStatement(
          "INSERT INTO study_preferences VALUES ('auto_play_pronunciation', 'maybe', 'bool', 1000)",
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

    test('legacy 9-key DB falls back cleanly to en-US / false while ignoring future keys', () async {
      await db.customStatement(
        "INSERT INTO study_preferences VALUES "
        "('daily_new_limit', '18', 'int', 1000),"
        "('daily_review_soft_cap', '80', 'int', 1000),"
        "('desired_retention', '0.89', 'double', 1000),"
        "('rating_mode', 'two_key', 'string', 1000),"
        "('sibling_burying_enabled', 'true', 'bool', 1000),"
        "('learning_day_start_hour', '3', 'int', 1000),"
        "('daily_reminder_enabled', 'true', 'bool', 1000),"
        "('daily_reminder_hour', '21', 'int', 1000),"
        "('daily_reminder_minute', '15', 'int', 1000),"
        "('future_v6_flag', 'on', 'string', 1000)",
      );

      final loaded = _value(await GetStudyPreferences(repo)());
      expect(loaded.dailyNewLimit, 18);
      expect(loaded.dailyReminderEnabled, isTrue);
      expect(loaded.dailyReminderHour, 21);
      expect(loaded.dailyReminderMinute, 15);
      expect(loaded.pronunciationAccent, PronunciationAccent.enUs);
      expect(loaded.autoPlayPronunciation, isFalse);
    });
  });

  group(
    'StudyBackup bidirectional compatibility with pronunciation preferences',
    () {
      test('exports, inspects, merges pronunciation preferences, rejects unknown accent/bool, and imports legacy 6/9-key backups', () async {
        allowIntentionalMultipleDatabases();
        final sourceDb = AppDatabase(NativeDatabase.memory());
        final targetDb = AppDatabase(NativeDatabase.memory());
        final legacy9Db = AppDatabase(NativeDatabase.memory());
        final legacy6Db = AppDatabase(NativeDatabase.memory());
        addTearDown(() async {
          await sourceDb.close();
          await targetDb.close();
          await legacy9Db.close();
          await legacy6Db.close();
        });

        _value(
          await UpdateStudyPreferences(
            DriftStudyPreferencesRepository(sourceDb, clock: () => t0),
          )(
            StudyPreferences.defaults.copyWith(
              dailyReminderEnabled: true,
              dailyReminderHour: 19,
              dailyReminderMinute: 30,
              pronunciationAccent: PronunciationAccent.enGb,
              autoPlayPronunciation: true,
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

        // 2. Import restores pronunciationAccent + autoPlayPronunciation.
        final firstImport = _value(
          await ImportStudyBackup(targetBackup)(exported.json),
        );
        expect(firstImport.alreadyApplied, isFalse);

        final restored = _value(
          await GetStudyPreferences(
            DriftStudyPreferencesRepository(targetDb),
          )(),
        );
        expect(restored.pronunciationAccent, PronunciationAccent.enGb);
        expect(restored.autoPlayPronunciation, isTrue);

        // Repeat import is 100% idempotent.
        final repeat = _value(
          await ImportStudyBackup(targetBackup)(exported.json),
        );
        expect(repeat.alreadyApplied, isTrue);
        expect(repeat.applied.totalChanges, 0);

        // 3. Unknown accent or invalid bool in backup fails closed with zero writes.
        for (final (key, badVal) in [
          ('pronunciation_accent', 'fr-FR'),
          ('pronunciation_accent', 'en-AU'),
          ('auto_play_pronunciation', 'yes'),
        ]) {
          final mutated = jsonDecode(exported.json) as Map<String, dynamic>;
          for (final entry in mutated['payload']['studyPreferences'] as List) {
            if (entry['key'] == key) {
              entry['value'] = badVal;
            }
          }
          final badJson = _resign(mutated);
          final repo = DriftStudyBackupRepository(legacy9Db, clock: () => t0);
          final badInspect = _value(await InspectStudyBackup(repo)(badJson));
          expect(badInspect.isValid, isFalse, reason: '$key=$badVal');
          expect(
            badInspect.issues.any((i) => i.code == 'backup.invalid_preference'),
            isTrue,
            reason: '$key=$badVal',
          );
          expect(
            _failure(
              await ImportStudyBackup(repo)(badJson),
              FailureKind.validation,
            ).messageKey,
            'backup.invalid_preference',
            reason: '$key=$badVal',
          );
        }
        expect(await _prefRowCount(legacy9Db), 0);

        // 4. Legacy 9-key backup (without pronunciation keys) merges cleanly.
        final legacy9Envelope =
            jsonDecode(exported.json) as Map<String, dynamic>;
        (legacy9Envelope['payload']['studyPreferences'] as List).removeWhere(
          (entry) =>
              entry['key'] == 'pronunciation_accent' ||
              entry['key'] == 'auto_play_pronunciation',
        );
        final legacy9Json = _resign(legacy9Envelope);
        final legacy9Repo = DriftStudyBackupRepository(
          legacy9Db,
          clock: () => t0,
        );
        expect(
          _value(await InspectStudyBackup(legacy9Repo)(legacy9Json)).isValid,
          isTrue,
        );
        _value(await ImportStudyBackup(legacy9Repo)(legacy9Json));
        final restored9 = _value(
          await GetStudyPreferences(
            DriftStudyPreferencesRepository(legacy9Db),
          )(),
        );
        expect(restored9.dailyReminderEnabled, isTrue);
        expect(restored9.dailyReminderHour, 19);
        expect(restored9.dailyReminderMinute, 30);
        expect(restored9.pronunciationAccent, PronunciationAccent.enUs);
        expect(restored9.autoPlayPronunciation, isFalse);

        // 5. Legacy 6-key backup (without reminder OR pronunciation keys) merges cleanly.
        final legacy6Envelope = jsonDecode(legacy9Json) as Map<String, dynamic>;
        (legacy6Envelope['payload']['studyPreferences'] as List).removeWhere(
          (entry) =>
              entry['key'] == 'daily_reminder_enabled' ||
              entry['key'] == 'daily_reminder_hour' ||
              entry['key'] == 'daily_reminder_minute',
        );
        final legacy6Json = _resign(legacy6Envelope);
        final legacy6Repo = DriftStudyBackupRepository(
          legacy6Db,
          clock: () => t0,
        );
        expect(
          _value(await InspectStudyBackup(legacy6Repo)(legacy6Json)).isValid,
          isTrue,
        );
        _value(await ImportStudyBackup(legacy6Repo)(legacy6Json));
        final restored6 = _value(
          await GetStudyPreferences(
            DriftStudyPreferencesRepository(legacy6Db),
          )(),
        );
        expect(restored6.dailyReminderEnabled, isFalse);
        expect(restored6.pronunciationAccent, PronunciationAccent.enUs);
        expect(restored6.autoPlayPronunciation, isFalse);
      });
    },
  );
}

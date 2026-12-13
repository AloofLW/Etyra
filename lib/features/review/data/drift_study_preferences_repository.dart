import 'package:drift/drift.dart';

import '../../shared/domain/result.dart';
import '../domain/review_models.dart';
import '../domain/review_repository.dart';

/// Allowlisted SQLite persistence for local v0.2 study preferences.
final class DriftStudyPreferencesRepository
    implements StudyPreferencesRepository {
  DriftStudyPreferencesRepository(this.database, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final GeneratedDatabase database;
  final DateTime Function() _clock;

  static const keyDailyNewLimit = 'daily_new_limit';
  static const keyDailyReviewSoftCap = 'daily_review_soft_cap';
  static const keyDesiredRetention = 'desired_retention';
  static const keyRatingMode = 'rating_mode';
  static const keySiblingBuryingEnabled = 'sibling_burying_enabled';
  static const keyLearningDayStartHour = 'learning_day_start_hour';
  static const keyDailyReminderEnabled = 'daily_reminder_enabled';
  static const keyDailyReminderHour = 'daily_reminder_hour';
  static const keyDailyReminderMinute = 'daily_reminder_minute';
  static const keyPronunciationAccent = 'pronunciation_accent';
  static const keyAutoPlayPronunciation = 'auto_play_pronunciation';

  @override
  Future<Result<StudyPreferences>> getPreferences() async {
    try {
      final rows = await database
          .customSelect('SELECT key, value, value_type FROM study_preferences')
          .get();
      return parseRows(rows);
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.read_failed'),
      );
    }
  }

  /// Shared parser used inside other read transactions to avoid nested locks.
  static Result<StudyPreferences> parseRows(List<QueryRow> rows) {
    var prefs = StudyPreferences.defaults;
    for (final row in rows) {
      final key = row.read<String>('key');
      final raw = row.read<String>('value');
      switch (key) {
        case keyDailyNewLimit:
          final parsed = int.tryParse(raw);
          if (parsed == null) {
            return const Failure(
              DomainFailure(FailureKind.storage, 'storage.invalid_preferences'),
            );
          }
          prefs = prefs.copyWith(dailyNewLimit: parsed);
        case keyDailyReviewSoftCap:
          final parsed = int.tryParse(raw);
          if (parsed == null) {
            return const Failure(
              DomainFailure(FailureKind.storage, 'storage.invalid_preferences'),
            );
          }
          prefs = prefs.copyWith(dailyReviewSoftCap: parsed);
        case keyDesiredRetention:
          final parsed = double.tryParse(raw);
          if (parsed == null || !parsed.isFinite) {
            return const Failure(
              DomainFailure(FailureKind.storage, 'storage.invalid_preferences'),
            );
          }
          prefs = prefs.copyWith(desiredRetention: parsed);
        case keyRatingMode:
          final parsed = ReviewRatingMode.fromStorage(raw);
          if (parsed == null) {
            return const Failure(
              DomainFailure(
                FailureKind.unsupported,
                'review.unknown_rating_mode',
              ),
            );
          }
          prefs = prefs.copyWith(ratingMode: parsed);
        case keySiblingBuryingEnabled:
          if (raw != 'true' && raw != 'false') {
            return const Failure(
              DomainFailure(FailureKind.storage, 'storage.invalid_preferences'),
            );
          }
          prefs = prefs.copyWith(siblingBuryingEnabled: raw == 'true');
        case keyLearningDayStartHour:
          final parsed = int.tryParse(raw);
          if (parsed == null) {
            return const Failure(
              DomainFailure(FailureKind.storage, 'storage.invalid_preferences'),
            );
          }
          prefs = prefs.copyWith(learningDayStartHour: parsed);
        case keyDailyReminderEnabled:
          if (raw != 'true' && raw != 'false') {
            return const Failure(
              DomainFailure(FailureKind.storage, 'storage.invalid_preferences'),
            );
          }
          prefs = prefs.copyWith(dailyReminderEnabled: raw == 'true');
        case keyDailyReminderHour:
          final parsed = int.tryParse(raw);
          if (parsed == null) {
            return const Failure(
              DomainFailure(FailureKind.storage, 'storage.invalid_preferences'),
            );
          }
          prefs = prefs.copyWith(dailyReminderHour: parsed);
        case keyDailyReminderMinute:
          final parsed = int.tryParse(raw);
          if (parsed == null) {
            return const Failure(
              DomainFailure(FailureKind.storage, 'storage.invalid_preferences'),
            );
          }
          prefs = prefs.copyWith(dailyReminderMinute: parsed);
        case keyPronunciationAccent:
          final parsed = PronunciationAccent.fromStorage(raw);
          if (parsed == null) {
            return const Failure(
              DomainFailure(
                FailureKind.unsupported,
                'review.unknown_pronunciation_accent',
              ),
            );
          }
          prefs = prefs.copyWith(pronunciationAccent: parsed);
        case keyAutoPlayPronunciation:
          if (raw != 'true' && raw != 'false') {
            return const Failure(
              DomainFailure(FailureKind.storage, 'storage.invalid_preferences'),
            );
          }
          prefs = prefs.copyWith(autoPlayPronunciation: raw == 'true');
        default:
          // Forward compatibility: preserve unknown keys from future versions.
          break;
      }
    }
    if (!prefs.isValid) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.invalid_preferences'),
      );
    }
    return Success(prefs);
  }

  @override
  Future<Result<StudyPreferences>> updatePreferences(
    StudyPreferences preferences,
  ) async {
    if (!preferences.isValid) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'review.invalid_preferences'),
      );
    }
    try {
      final now = _clock().toUtc().millisecondsSinceEpoch;
      final entries = <(String, String, String)>[
        (keyDailyNewLimit, '${preferences.dailyNewLimit}', 'int'),
        (keyDailyReviewSoftCap, '${preferences.dailyReviewSoftCap}', 'int'),
        (keyDesiredRetention, '${preferences.desiredRetention}', 'double'),
        (keyRatingMode, preferences.ratingMode.storageValue, 'string'),
        (
          keySiblingBuryingEnabled,
          preferences.siblingBuryingEnabled ? 'true' : 'false',
          'bool',
        ),
        (keyLearningDayStartHour, '${preferences.learningDayStartHour}', 'int'),
        (
          keyDailyReminderEnabled,
          preferences.dailyReminderEnabled ? 'true' : 'false',
          'bool',
        ),
        (keyDailyReminderHour, '${preferences.dailyReminderHour}', 'int'),
        (keyDailyReminderMinute, '${preferences.dailyReminderMinute}', 'int'),
        (
          keyPronunciationAccent,
          preferences.pronunciationAccent.bcp47Tag,
          'string',
        ),
        (
          keyAutoPlayPronunciation,
          preferences.autoPlayPronunciation ? 'true' : 'false',
          'bool',
        ),
      ];
      await database.transaction(() async {
        for (final (key, value, valueType) in entries) {
          await database.customStatement(
            'INSERT INTO study_preferences (key, value, value_type, updated_at) '
            'VALUES (?, ?, ?, ?) '
            'ON CONFLICT (key) DO UPDATE SET '
            'value = excluded.value, value_type = excluded.value_type, updated_at = excluded.updated_at',
            [key, value, valueType, now],
          );
        }
      });
      return Success(preferences);
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.write_failed'),
      );
    }
  }
}

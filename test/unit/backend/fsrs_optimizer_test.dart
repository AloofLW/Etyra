import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/review/application/fsrs_optimization_use_cases.dart';
import 'package:etyra/features/review/application/review_use_cases.dart';
import 'package:etyra/features/review/data/dart_fsrs_engine_adapter.dart';
import 'package:etyra/features/review/data/drift_fsrs_optimization_repository.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/review/data/drift_study_preferences_repository.dart';
import 'package:etyra/features/review/data/ffi_local_fsrs_optimizer_adapter.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter_test/flutter_test.dart';

T _value<T>(Result<T> result) => switch (result) {
  Success(:final value) => value,
  Failure(:final error) => fail(
    'Expected Success<$T>, got Failure(${error.kind}, ${error.messageKey})',
  ),
};

DomainFailure _failure<T>(Result<T> result) => switch (result) {
  Failure(:final error) => error,
  Success(:final value) => fail('Expected Failure<$T>, got Success($value)'),
};

String _resolveTestLibraryPath() {
  final envPath = Platform
      .environment[FfiLocalFsrsOptimizerAdapter.envLibraryPathKey]
      ?.trim();
  if (envPath != null && envPath.isNotEmpty) {
    return envPath;
  }
  return FfiLocalFsrsOptimizerAdapter.defaultHostDylibRelativePath;
}

List<FsrsTrainingItem> _syntheticTrainingItems(int count) {
  final items = <FsrsTrainingItem>[];
  for (var i = 0; i < count; i++) {
    final firstRating = switch (i % 4) {
      0 => FsrsRating.again,
      1 => FsrsRating.hard,
      _ => FsrsRating.good,
    };
    final secondDelta = (i % 7) + 1;
    final secondRating = i % 5 == 0 ? FsrsRating.again : FsrsRating.good;
    items.add(
      FsrsTrainingItem(
        reviews: [
          FsrsTrainingReview(rating: firstRating, deltaDays: 0),
          FsrsTrainingReview(rating: secondRating, deltaDays: secondDelta),
        ],
      ),
    );
    if (items.length < count && i % 3 == 0) {
      final thirdDelta = (i % 14) + 3;
      final thirdRating = i % 6 == 0 ? FsrsRating.hard : FsrsRating.good;
      items.add(
        FsrsTrainingItem(
          reviews: [
            FsrsTrainingReview(rating: firstRating, deltaDays: 0),
            FsrsTrainingReview(rating: secondRating, deltaDays: secondDelta),
            FsrsTrainingReview(rating: thirdRating, deltaDays: thirdDelta),
          ],
        ),
      );
    }
    if (items.length >= count) {
      break;
    }
  }
  return items.take(count).toList();
}

Future<void> _seedBasicWord(AppDatabase db, String wordId) async {
  await db.customStatement(
    'INSERT OR IGNORE INTO words '
    '(id, word, normalized_word, definition, translation, source_refs) '
    "VALUES (?, ?, ?, 'def', '释义', '[]')",
    [wordId, wordId, wordId.toLowerCase()],
  );
}

/// Inserts [totalLogs] chronological valid `review_logs` rows distributed across
/// multiple word cards with realistic initial (`elapsed_days = 0`) + cross-day
/// (`elapsed_days >= 1`) reviews.
Future<void> _insertValidReviewLogs(
  AppDatabase db, {
  required int totalLogs,
  int cardCount = 60,
}) async {
  final baseUtc = DateTime.utc(2026, 1, 1, 10, 0);
  var inserted = 0;
  var round = 0;

  while (inserted < totalLogs) {
    for (
      var cardIdx = 0;
      cardIdx < cardCount && inserted < totalLogs;
      cardIdx++
    ) {
      final wordId = 'w-opt-${cardIdx.toString().padLeft(3, '0')}';
      final deltaDays = round == 0
          ? 0
          : (round == 1 && cardIdx % 4 == 0)
          ? 0 // Occasional same-day learning step inside history prefix.
          : ((cardIdx + round) % 10) + 1;
      final reviewedAt = baseUtc.add(
        Duration(days: round * 12 + (cardIdx % 5), minutes: round * 10),
      );
      final rating = switch ((cardIdx + round) % 9) {
        0 => 'again',
        1 => 'hard',
        2 => 'easy',
        _ => 'good',
      };
      final learningDay =
          '${reviewedAt.year.toString().padLeft(4, '0')}-'
          '${reviewedAt.month.toString().padLeft(2, '0')}-'
          '${reviewedAt.day.toString().padLeft(2, '0')}';
      await db.customStatement(
        'INSERT INTO review_logs ('
        'id, session_id, content_type, content_id, rating, used_hint, response_ms, '
        'reviewed_at, learning_day, elapsed_days, scheduled_days, '
        'scheduler_engine, scheduler_version, params_profile_id, '
        'state_before_json, state_after_json'
        ") VALUES (?, NULL, 'word', ?, ?, 0, 1200, ?, ?, ?, 3, 'dart-fsrs', 'fsrs-6', 'fsrs-6-default', '{}', '{}')",
        [
          'log-${inserted.toString().padLeft(5, '0')}',
          wordId,
          rating,
          reviewedAt.millisecondsSinceEpoch,
          learningDay,
          deltaDays,
        ],
      );
      inserted++;
    }
    round++;
  }
}

void main() {
  final testLibPath = _resolveTestLibraryPath();

  group('FfiLocalFsrsOptimizerAdapter native FFI smoke & safety', () {
    test('loads real macOS dylib and reports fsrs-rs 6.6.2 metadata', () async {
      final adapter = FfiLocalFsrsOptimizerAdapter(libraryPath: testLibPath);

      expect(
        adapter.isAvailable,
        isTrue,
        reason: 'Expected native dylib at $testLibPath to load cleanly',
      );
      expect(
        adapter.info,
        const FsrsEngineInfo(
          engineName: 'fsrs-rs',
          engineVersion: '6.6.2',
          algorithmVersion: 'fsrs-6',
        ),
      );
      expect(adapter.minimumReviewCount, 400);
      expect(adapter.nativeDefaultWeights, isNotNull);
      expect(adapter.nativeDefaultWeights!.length, 21);
      expect(adapter.nativeDefaultWeights!.every((w) => w.isFinite), isTrue);

      final items = _syntheticTrainingItems(420);
      final baseline = const DartFsrsEngineAdapter().defaultParameters();
      final evalMetrics = _value(
        await adapter.evaluate(items: items, parameters: baseline),
      );
      expect(evalMetrics.sampleCount, 420);
      expect(evalMetrics.logLoss.isFinite, isTrue);
      expect(evalMetrics.logLoss, greaterThan(0));
      expect(evalMetrics.rmseBins.isFinite, isTrue);
      expect(evalMetrics.rmseBins, greaterThanOrEqualTo(0));

      final progressEvents = <double>[];
      final optResult = _value(
        await adapter.optimize(
          items: items,
          baselineParameters: baseline,
          onProgress: progressEvents.add,
        ),
      );
      expect(progressEvents, [0.0, 1.0]);
      expect(optResult.optimizedWeights.length, 21);
      expect(optResult.optimizedWeights.every((w) => w.isFinite), isTrue);
      expect(optResult.baselineMetrics.sampleCount, 420);
      expect(optResult.optimizedMetrics.sampleCount, 420);
      expect(optResult.elapsedMilliseconds, greaterThanOrEqualTo(0));
    });

    test('degrades cleanly when library path is missing or invalid', () async {
      final adapter = FfiLocalFsrsOptimizerAdapter(
        libraryPath: '/nonexistent/path/libetyra_fsrs_ffi.dylib',
      );

      expect(adapter.isAvailable, isFalse);
      expect(adapter.info, isNull);
      expect(adapter.nativeDefaultWeights, isNull);

      final baseline = const DartFsrsEngineAdapter().defaultParameters();
      final items = _syntheticTrainingItems(10);

      final optFailure = _failure(
        await adapter.optimize(items: items, baselineParameters: baseline),
      );
      expect(optFailure.kind, FailureKind.unsupported);
      expect(optFailure.messageKey, 'fsrs.optimizer_unavailable');

      final evalFailure = _failure(
        await adapter.evaluate(items: items, parameters: baseline),
      );
      expect(evalFailure.kind, FailureKind.unsupported);
      expect(evalFailure.messageKey, 'fsrs.optimizer_unavailable');

      final nextFailure = _failure(
        await adapter.queryNextStates(
          weights: baseline.weights,
          desiredRetention: 0.90,
          elapsedDays: 0,
        ),
      );
      expect(nextFailure.kind, FailureKind.unsupported);
      expect(nextFailure.messageKey, 'fsrs.optimizer_unavailable');
    });

    test(
      'rejects invalid weights and empty/invalid items without crashing',
      () async {
        final adapter = FfiLocalFsrsOptimizerAdapter(libraryPath: testLibPath);
        expect(adapter.isAvailable, isTrue);

        final shortWeights = FsrsParameters(
          profileId: 'bad',
          paramsVersion: 'bad',
          weights: const [1.0, 2.0],
          desiredRetention: 0.90,
          isDefault: false,
        );
        final nanWeights = FsrsParameters(
          profileId: 'nan',
          paramsVersion: 'nan',
          weights: List<double>.filled(21, double.nan),
          desiredRetention: 0.90,
          isDefault: false,
        );
        final validParams = const DartFsrsEngineAdapter().defaultParameters();
        final validItems = _syntheticTrainingItems(10);

        expect(
          _failure(
            await adapter.evaluate(items: validItems, parameters: shortWeights),
          ),
          const DomainFailure(
            FailureKind.validation,
            'fsrs.invalid_parameters',
          ),
        );
        expect(
          _failure(
            await adapter.optimize(
              items: validItems,
              baselineParameters: nanWeights,
            ),
          ),
          const DomainFailure(
            FailureKind.validation,
            'fsrs.invalid_parameters',
          ),
        );
        expect(
          _failure(
            await adapter.optimize(
              items: const [],
              baselineParameters: validParams,
            ),
          ),
          const DomainFailure(FailureKind.validation, 'fsrs.not_enough_data'),
        );
        expect(
          _failure(
            await adapter.evaluate(
              items: [
                FsrsTrainingItem(
                  reviews: const [
                    FsrsTrainingReview(rating: FsrsRating.good, deltaDays: -1),
                  ],
                ),
              ],
              parameters: validParams,
            ),
          ),
          const DomainFailure(FailureKind.validation, 'fsrs.invalid_input'),
        );
        expect(
          _failure(
            await adapter.queryNextStates(
              weights: validParams.weights,
              desiredRetention: 1.2,
              elapsedDays: 0,
            ),
          ),
          const DomainFailure(FailureKind.validation, 'fsrs.invalid_input'),
        );
      },
    );
  });

  group(
    'DriftFsrsOptimizationRepository threshold, preview, activate & rollback',
    () {
      late AppDatabase db;
      late FfiLocalFsrsOptimizerAdapter optimizer;
      late DriftFsrsOptimizationRepository optRepo;
      late DriftReviewRepository reviewRepo;
      late DriftStudyPreferencesRepository prefsRepo;
      late DateTime now;

      setUp(() async {
        now = DateTime.utc(2026, 6, 15, 12, 30, 0);
        db = AppDatabase(NativeDatabase.memory());
        optimizer = FfiLocalFsrsOptimizerAdapter(libraryPath: testLibPath);
        optRepo = DriftFsrsOptimizationRepository(
          db,
          optimizer: optimizer,
          clock: () => now,
        );
        reviewRepo = DriftReviewRepository(db, clock: () => now);
        prefsRepo = DriftStudyPreferencesRepository(db, clock: () => now);
      });

      tearDown(() async {
        await db.close();
      });

      test(
        'enforces 400-review threshold and performs zero DB writes on preview',
        () async {
          await _insertValidReviewLogs(db, totalLogs: 399, cardCount: 60);

          final underFailure = _failure(
            await PreviewFsrsOptimization(optRepo)(),
          );
          expect(underFailure.kind, FailureKind.validation);
          expect(underFailure.messageKey, 'fsrs.not_enough_data');

          final profileCountAfterReject =
              (await db
                      .customSelect(
                        'SELECT COUNT(*) AS n FROM fsrs_parameter_profiles',
                      )
                      .getSingle())
                  .read<int>('n');
          expect(profileCountAfterReject, 0);

          // Add 21 more logs -> 420 valid logs total.
          final extraBase = DateTime.utc(2026, 5, 1, 10, 0);
          for (var i = 0; i < 21; i++) {
            final wordId = 'w-opt-${(i % 60).toString().padLeft(3, '0')}';
            await db.customStatement(
              'INSERT INTO review_logs ('
              'id, session_id, content_type, content_id, rating, used_hint, response_ms, '
              'reviewed_at, learning_day, elapsed_days, scheduled_days, '
              'scheduler_engine, scheduler_version, params_profile_id, '
              'state_before_json, state_after_json'
              ") VALUES (?, NULL, 'word', ?, 'good', 0, 1000, ?, '2026-05-01', 5, 12, 'dart-fsrs', 'fsrs-6', 'fsrs-6-default', '{}', '{}')",
              [
                'log-extra-${i.toString().padLeft(3, '0')}',
                wordId,
                extraBase.add(Duration(minutes: i)).millisecondsSinceEpoch,
              ],
            );
          }

          final items = _value(await optRepo.loadTrainingItems());
          expect(items, isNotEmpty);
          for (final item in items) {
            expect(item.reviews.first.deltaDays, 0);
            expect(item.reviews.last.deltaDays, greaterThan(0));
          }

          final preview = _value(await PreviewFsrsOptimization(optRepo)());
          expect(preview.engineInfo.engineName, 'fsrs-rs');
          expect(preview.engineInfo.engineVersion, '6.6.2');
          expect(preview.engineInfo.algorithmVersion, 'fsrs-6');
          expect(preview.optimizedWeights.length, 21);
          expect(preview.optimizedWeights.every((w) => w.isFinite), isTrue);
          expect(preview.baselineMetrics.logLoss.isFinite, isTrue);
          expect(preview.optimizedMetrics.logLoss.isFinite, isTrue);
          expect(preview.optimizedMetrics.sampleCount, items.length);
          expect(preview.elapsedMilliseconds, greaterThanOrEqualTo(0));

          // Preview MUST NOT write to fsrs_parameter_profiles.
          final profileCountAfterPreview =
              (await db
                      .customSelect(
                        'SELECT COUNT(*) AS n FROM fsrs_parameter_profiles',
                      )
                      .getSingle())
                  .read<int>('n');
          expect(profileCountAfterPreview, 0);
        },
      );

      test('activates optimized profile atomically, schedules reviews, and rolls back idempotently', () async {
        await _seedBasicWord(db, 'w-active-check');
        await _insertValidReviewLogs(db, totalLogs: 420, cardCount: 60);

        // Update desired retention preference to verify profile overlay.
        _value(
          await UpdateStudyPreferences(prefsRepo)(
            StudyPreferences.defaults.copyWith(desiredRetention: 0.88),
          ),
        );

        // Bootstrap default profile via ReviewRepository.
        final initialProfile = _value(await GetActiveFsrsProfile(reviewRepo)());
        expect(
          initialProfile.profileId,
          DartFsrsEngineAdapter.defaultProfileId,
        );
        expect(initialProfile.isDefault, isTrue);
        expect(initialProfile.desiredRetention, closeTo(0.88, 1e-9));

        final logsBeforeActivate =
            (await db
                    .customSelect('SELECT * FROM review_logs ORDER BY id ASC')
                    .get())
                .map((r) => r.data)
                .toList();

        final preview = _value(await PreviewFsrsOptimization(optRepo)());
        final activated = _value(
          await ActivateFsrsOptimization(optRepo)(preview),
        );

        expect(activated.isDefault, isFalse);
        expect(activated.profileId, startsWith('fsrs-6-opt-'));
        expect(activated.paramsVersion, 'fsrs-6-local-20260615-123000');
        expect(activated.weights, orderedEquals(preview.optimizedWeights));
        expect(activated.desiredRetention, closeTo(0.88, 1e-9));

        // Active profile invariant: exactly 1 active row.
        final activeCountAfterActivate =
            (await db
                    .customSelect(
                      'SELECT COUNT(*) AS n FROM fsrs_parameter_profiles WHERE is_active = 1',
                    )
                    .getSingle())
                .read<int>('n');
        expect(activeCountAfterActivate, 1);

        // Persisted metadata check.
        final persistedRow = await db
            .customSelect(
              'SELECT * FROM fsrs_parameter_profiles WHERE id = ?',
              variables: [Variable<String>(activated.profileId)],
            )
            .getSingle();
        expect(persistedRow.read<String>('engine_name'), 'fsrs-rs');
        expect(persistedRow.read<String>('engine_version'), '6.6.2');
        expect(
          persistedRow.read<int>('sample_count'),
          preview.optimizedMetrics.sampleCount,
        );
        final evalMeta = jsonDecode(
          persistedRow.read<String>('eval_metric_json'),
        ) as Map<String, dynamic>;
        expect(evalMeta['logLoss'], preview.optimizedMetrics.logLoss);
        expect(evalMeta['baselineLogLoss'], preview.baselineMetrics.logLoss);
        expect(evalMeta['improvedOverBaseline'], preview.improvedOverBaseline);

        // DriftReviewRepository seamlessly reads the fsrs-rs optimized profile.
        final activeFromReviewRepo = _value(
          await GetActiveFsrsProfile(reviewRepo)(),
        );
        expect(activeFromReviewRepo.profileId, activated.profileId);
        expect(activeFromReviewRepo.isDefault, isFalse);
        expect(
          activeFromReviewRepo.weights,
          orderedEquals(preview.optimizedWeights),
        );

        // Historical review_logs were NOT modified by activation.
        final logsAfterActivate =
            (await db
                    .customSelect('SELECT * FROM review_logs ORDER BY id ASC')
                    .get())
                .map((r) => r.data)
                .toList();
        expect(logsAfterActivate, equals(logsBeforeActivate));

        // Subsequent review submission uses the newly activated profile ID.
        final submission = _value(
          await SubmitReviewRating(reviewRepo)(
            ReviewSubmissionInput(
              contentType: ContentType.word,
              contentId: 'w-active-check',
              rating: FsrsRating.good,
              localUtcOffset: const Duration(hours: 8),
            ),
          ),
        );
        final newLogRow = await db
            .customSelect(
              'SELECT params_profile_id, scheduler_engine FROM review_logs WHERE id = ?',
              variables: [Variable<String>(submission.reviewLogId)],
            )
            .getSingle();
        expect(
          newLogRow.read<String>('params_profile_id'),
          activated.profileId,
        );
        expect(
          newLogRow.read<String>('scheduler_engine'),
          DartFsrsEngineAdapter.engineNameValue,
        );

        final logsBeforeRollback =
            (await db
                    .customSelect('SELECT * FROM review_logs ORDER BY id ASC')
                    .get())
                .map((r) => r.data)
                .toList();

        // One-click rollback restores default profile and keeps custom history.
        final rolledBack = _value(await RollbackFsrsParameters(optRepo)());
        expect(rolledBack.profileId, DartFsrsEngineAdapter.defaultProfileId);
        expect(rolledBack.isDefault, isTrue);
        expect(rolledBack.desiredRetention, closeTo(0.88, 1e-9));

        final activeAfterRollback = _value(
          await GetActiveFsrsProfile(reviewRepo)(),
        );
        expect(
          activeAfterRollback.profileId,
          DartFsrsEngineAdapter.defaultProfileId,
        );
        expect(activeAfterRollback.isDefault, isTrue);

        final totalProfiles =
            (await db
                    .customSelect(
                      'SELECT COUNT(*) AS n FROM fsrs_parameter_profiles',
                    )
                    .getSingle())
                .read<int>('n');
        final activeCountAfterRollback =
            (await db
                    .customSelect(
                      'SELECT COUNT(*) AS n FROM fsrs_parameter_profiles WHERE is_active = 1',
                    )
                    .getSingle())
                .read<int>('n');
        expect(totalProfiles, 2);
        expect(activeCountAfterRollback, 1);

        // Historical custom profile is still preserved with is_active = 0.
        final customRowAfterRollback = await db
            .customSelect(
              'SELECT is_active FROM fsrs_parameter_profiles WHERE id = ?',
              variables: [Variable<String>(activated.profileId)],
            )
            .getSingle();
        expect(customRowAfterRollback.read<int>('is_active'), 0);

        // Idempotent second rollback keeps state intact.
        final rolledBackAgain = _value(await RollbackFsrsParameters(optRepo)());
        expect(
          rolledBackAgain.profileId,
          DartFsrsEngineAdapter.defaultProfileId,
        );
        expect(rolledBackAgain.isDefault, isTrue);
        expect(
          (await db
                  .customSelect(
                    'SELECT COUNT(*) AS n FROM fsrs_parameter_profiles WHERE is_active = 1',
                  )
                  .getSingle())
              .read<int>('n'),
          1,
        );

        // review_logs unchanged across rollbacks.
        final logsAfterRollback =
            (await db
                    .customSelect('SELECT * FROM review_logs ORDER BY id ASC')
                    .get())
                .map((r) => r.data)
                .toList();
        expect(logsAfterRollback, equals(logsBeforeRollback));
      });

      test('rolls back transaction cleanly if profile insertion fails and rejects unknown engine', () async {
        // Bootstrap default profile.
        final initial = _value(await GetActiveFsrsProfile(reviewRepo)());
        expect(initial.isDefault, isTrue);

        final fakeOpt = FsrsOptimizationResult(
          engineInfo: const FsrsEngineInfo(
            engineName: 'fsrs-rs',
            engineVersion: '6.6.2',
            algorithmVersion: 'fsrs-6',
          ),
          optimizedWeights: initial.weights,
          baselineMetrics: const FsrsEvaluationMetrics(
            logLoss: 0.45,
            rmseBins: 0.05,
            sampleCount: 420,
          ),
          optimizedMetrics: const FsrsEvaluationMetrics(
            logLoss: 0.40,
            rmseBins: 0.04,
            sampleCount: 420,
          ),
          improvedOverBaseline: true,
          elapsedMilliseconds: 120,
        );

        // Force insert failure to verify single-transaction rollback.
        await db.customStatement(
          "CREATE TRIGGER fail_profile_insert BEFORE INSERT ON fsrs_parameter_profiles "
          "BEGIN SELECT RAISE(ABORT, 'simulated failure'); END",
        );
        final failed = _failure(
          await ActivateFsrsOptimization(optRepo)(fakeOpt),
        );
        expect(failed.kind, FailureKind.storage);
        expect(failed.messageKey, 'storage.write_failed');

        // Previous default profile MUST still be active (UPDATE rolled back).
        final stillActive = _value(await GetActiveFsrsProfile(reviewRepo)());
        expect(stillActive.profileId, DartFsrsEngineAdapter.defaultProfileId);
        expect(stillActive.isDefault, isTrue);

        await db.customStatement('DROP TRIGGER fail_profile_insert');

        // Unknown engine row still fails closed with Unsupported.
        await db.customStatement(
          "UPDATE fsrs_parameter_profiles SET engine_name = 'sm2-legacy' WHERE id = ?",
          [DartFsrsEngineAdapter.defaultProfileId],
        );
        final unknownErr = _failure(await GetActiveFsrsProfile(reviewRepo)());
        expect(unknownErr.kind, FailureKind.unsupported);
        expect(unknownErr.messageKey, 'review.unsupported_scheduler_engine');
      });

      test('handles unavailable optimizer, invalid optimization payloads, and rollback without prior default row', () async {
        await _insertValidReviewLogs(db, totalLogs: 420, cardCount: 60);

        // 1. Unavailable optimizer -> Unsupported, zero DB writes.
        final unavailableRepo = DriftFsrsOptimizationRepository(
          db,
          optimizer: FfiLocalFsrsOptimizerAdapter(
            libraryPath: '/nonexistent/libetyra_fsrs_ffi.dylib',
          ),
          clock: () => now,
        );
        final unavailErr = _failure(
          await PreviewFsrsOptimization(unavailableRepo)(),
        );
        expect(unavailErr.kind, FailureKind.unsupported);
        expect(unavailErr.messageKey, 'fsrs.optimizer_unavailable');

        // 2. Invalid optimization payloads -> Validation, zero DB writes.
        final badPayload = FsrsOptimizationResult(
          engineInfo: const FsrsEngineInfo(
            engineName: 'fsrs-rs',
            engineVersion: '6.6.2',
            algorithmVersion: 'fsrs-6',
          ),
          optimizedWeights: const [0.1, 0.2],
          baselineMetrics: const FsrsEvaluationMetrics(
            logLoss: 0.4,
            rmseBins: 0.05,
            sampleCount: 420,
          ),
          optimizedMetrics: const FsrsEvaluationMetrics(
            logLoss: 0.35,
            rmseBins: 0.04,
            sampleCount: 420,
          ),
          improvedOverBaseline: true,
          elapsedMilliseconds: 50,
        );
        expect(
          _failure(await ActivateFsrsOptimization(optRepo)(badPayload)),
          const DomainFailure(
            FailureKind.validation,
            'fsrs.invalid_parameters',
          ),
        );
        expect(
          (await db
                  .customSelect(
                    'SELECT COUNT(*) AS n FROM fsrs_parameter_profiles',
                  )
                  .getSingle())
              .read<int>('n'),
          0,
        );

        // 3. Activate directly on empty profiles table, then rollback when no
        // default row existed yet -> bootstraps fsrs-6-default & deactivates custom.
        final preview = _value(await PreviewFsrsOptimization(optRepo)());
        final custom = _value(await ActivateFsrsOptimization(optRepo)(preview));
        expect(custom.isDefault, isFalse);

        final rolledBack = _value(await RollbackFsrsParameters(optRepo)());
        expect(rolledBack.profileId, DartFsrsEngineAdapter.defaultProfileId);
        expect(rolledBack.isDefault, isTrue);

        final activeCount =
            (await db
                    .customSelect(
                      'SELECT COUNT(*) AS n FROM fsrs_parameter_profiles WHERE is_active = 1',
                    )
                    .getSingle())
                .read<int>('n');
        final totalCount =
            (await db
                    .customSelect(
                      'SELECT COUNT(*) AS n FROM fsrs_parameter_profiles',
                    )
                    .getSingle())
                .read<int>('n');
        expect(activeCount, 1);
        expect(totalCount, 2);
      });
    },
  );

  group('Cross-engine FSRS-6 equivalence (dart-fsrs 2.0.1 vs fsrs-rs 6.6.2)', () {
    test('verifies FSRS-6 state transitions across dart-fsrs 2.0.1 and fsrs-rs 6.6.2', () async {
      final dartEngine = const DartFsrsEngineAdapter();
      final nativeAdapter = FfiLocalFsrsOptimizerAdapter(
        libraryPath: testLibPath,
      );
      expect(nativeAdapter.isAvailable, isTrue);

      final dartDefaults = dartEngine.defaultParameters().weights;
      final rustDefaults = nativeAdapter.nativeDefaultWeights!;
      expect(dartDefaults.length, 21);
      expect(rustDefaults.length, 21);

      var maxDefaultWeightDiff = 0.0;
      for (var i = 0; i < 21; i++) {
        final diff = (dartDefaults[i] - rustDefaults[i]).abs();
        if (diff > maxDefaultWeightDiff) maxDefaultWeightDiff = diff;
      }
      expect(maxDefaultWeightDiff.isFinite, isTrue);

      // Also include an optimized 21-weight vector produced live by fsrs-rs.
      final optPreview = _value(
        await nativeAdapter.optimize(
          items: _syntheticTrainingItems(420),
          baselineParameters: dartEngine.defaultParameters(),
        ),
      );

      final weightSets = <String, List<double>>{
        'dart_defaults': dartDefaults,
        'rust_defaults': rustDefaults,
        'fsrs_rs_optimized': optPreview.optimizedWeights,
      };

      final reviewScenarios = [
        (stability: 2.3065, difficulty: 5.0, elapsedDays: 1),
        (stability: 5.5, difficulty: 6.2, elapsedDays: 5),
        (stability: 14.0, difficulty: 4.1, elapsedDays: 14),
        (stability: 28.0, difficulty: 7.8, elapsedDays: 30),
      ];

      final summaryParts = <String>[];

      for (final entry in weightSets.entries) {
        final weights = entry.value;
        final params = FsrsParameters(
          profileId: entry.key,
          paramsVersion: entry.key,
          weights: weights,
          desiredRetention: 0.90,
          isDefault: entry.key != 'fsrs_rs_optimized',
        );

        // dart-fsrs 2.0.1 clamps init_d(4) to [1, 10] inside mean_reversion,
        // whereas fsrs-rs 6.6.2 uses unclamped D0(4) inside mean_reversion
        // before clamping final next_difficulty. Compute the exact analytical
        // clamp offset w[7] * (clamp(D0(4), 1, 10) - D0(4)).
        final unclampedInitD4 = weights[4] - math.exp(weights[5] * 3.0) + 1.0;
        final clampedInitD4 = unclampedInitD4.clamp(1.0, 10.0);
        final expectedMeanReversionOffset =
            (weights[7] * (clampedInitD4 - unclampedInitD4)).abs();

        var maxSDiff = 0.0;
        var maxDDiff = 0.0;
        var maxInitDDiff = 0.0;

        // 1. Initial card (new -> first review) across all 4 ratings.
        final t0 = DateTime.utc(2026, 3, 1, 9, 0);
        final rustInitial = _value(
          await nativeAdapter.queryNextStates(
            weights: params.weights,
            desiredRetention: params.desiredRetention,
            elapsedDays: 0,
          ),
        );

        for (final rating in FsrsRating.values) {
          final dartOut = _value(
            dartEngine.schedule(
              current: dartEngine.initialState(),
              rating: rating,
              reviewedAtUtc: t0,
              parameters: params,
            ),
          );
          final rustOut = rustInitial.forRating(rating);

          final sDiff = (dartOut.nextState.stability! - rustOut.stability)
              .abs();
          final dDiff = (dartOut.nextState.difficulty! - rustOut.difficulty)
              .abs();
          if (sDiff > maxSDiff) maxSDiff = sDiff;
          if (dDiff > maxInitDDiff) maxInitDDiff = dDiff;
          if (dDiff > maxDDiff) maxDDiff = dDiff;

          expect(
            sDiff,
            lessThan(1e-4),
            reason:
                '${entry.key} initial $rating stability mismatch: '
                'dart=${dartOut.nextState.stability} rust=${rustOut.stability}',
          );
          expect(
            dDiff,
            lessThan(1e-4),
            reason:
                '${entry.key} initial $rating difficulty mismatch: '
                'dart=${dartOut.nextState.difficulty} rust=${rustOut.difficulty}',
          );
        }

        // 2. Cross-day review states across multiple elapsedDays & (S, D) pairs.
        for (final sc in reviewScenarios) {
          final lastReview = DateTime.utc(2026, 3, 1, 9, 0);
          final reviewedAt = lastReview.add(Duration(days: sc.elapsedDays));
          final currentState = FsrsCardState(
            state: FsrsMemoryState.review,
            stability: sc.stability,
            difficulty: sc.difficulty,
            reps: 2,
            lapses: 0,
            scheduledDays: sc.elapsedDays,
            dueAtUtc: reviewedAt,
            lastReviewAtUtc: lastReview,
            consecutiveLapses: 0,
            consecutiveGoodAfterLeech: 0,
            isLeech: false,
            step: null,
          );

          final rustNext = _value(
            await nativeAdapter.queryNextStates(
              weights: params.weights,
              desiredRetention: params.desiredRetention,
              elapsedDays: sc.elapsedDays,
              stability: sc.stability,
              difficulty: sc.difficulty,
            ),
          );

          for (final rating in FsrsRating.values) {
            final dartOut = _value(
              dartEngine.schedule(
                current: currentState,
                rating: rating,
                reviewedAtUtc: reviewedAt,
                parameters: params,
              ),
            );
            final rustOut = rustNext.forRating(rating);

            final sDiff = (dartOut.nextState.stability! - rustOut.stability)
                .abs();
            final dDiff = (dartOut.nextState.difficulty! - rustOut.difficulty)
                .abs();
            if (sDiff > maxSDiff) maxSDiff = sDiff;
            if (dDiff > maxDDiff) maxDDiff = dDiff;

            expect(
              sDiff,
              lessThan(1e-4),
              reason:
                  '${entry.key} review(S=${sc.stability}, D=${sc.difficulty}, '
                  'dt=${sc.elapsedDays}) $rating stability mismatch: '
                  'dart=${dartOut.nextState.stability} rust=${rustOut.stability}',
            );

            // When D0(4) is inside [1, 10] (e.g. dart_defaults), expected
            // offset is 0 so both engines agree to < 1e-4. When D0(4) < 1.0,
            // the residual after accounting for dart-fsrs's clamped D0(4) in
            // mean_reversion is still < 1e-4 (and raw dDiff <= offset + 1e-4).
            expect(
              dDiff,
              lessThan(expectedMeanReversionOffset + 1e-4),
              reason:
                  '${entry.key} review(S=${sc.stability}, D=${sc.difficulty}, '
                  'dt=${sc.elapsedDays}) $rating difficulty mismatch: '
                  'dart=${dartOut.nextState.difficulty} rust=${rustOut.difficulty} '
                  'expectedOffset=$expectedMeanReversionOffset',
            );
          }
        }

        summaryParts.add(
          '${entry.key}(maxS=${maxSDiff.toStringAsExponential(3)}, '
          'maxInitD=${maxInitDDiff.toStringAsExponential(3)}, '
          'maxD=${maxDDiff.toStringAsExponential(3)})',
        );
      }

      // Cross-engine summary expectations already enforced per scenario above;
      // verify all three weight sets were evaluated.
      expect(summaryParts.length, 3);
    });
  });
}

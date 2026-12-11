import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;

import '../../shared/domain/result.dart';
import '../domain/fsrs_adapter.dart';
import '../domain/fsrs_optimization_repository.dart';
import '../domain/review_models.dart';
import 'dart_fsrs_engine_adapter.dart';
import 'drift_study_preferences_repository.dart';

/// SQLite-backed implementation of [FsrsOptimizationRepository] (ET-09D-2).
///
/// Guarantees:
/// - `loadTrainingItems()` and `previewOptimization()` are strictly read-only
///   and never hold an open SQLite transaction during background Isolate work.
/// - Enforces `optimizer.minimumReviewCount` (default 400 valid `review_logs`)
///   before running local optimization.
/// - `activateOptimizedParameters()` and `rollbackToDefaultParameters()` run in
///   a single SQLite transaction, maintain at most one active profile row,
///   preserve historical custom profiles, and never modify `review_logs` or
///   `learning_states`.
final class DriftFsrsOptimizationRepository
    implements FsrsOptimizationRepository {
  DriftFsrsOptimizationRepository(
    this.database, {
    required this.optimizer,
    FsrsEngineAdapter? engine,
    DateTime Function()? clock,
  }) : _engine = engine ?? const DartFsrsEngineAdapter(),
       _clock = clock ?? DateTime.now;

  static const _expectedWeightCount = 21;
  static const _compatibleProfileEngines = {
    DartFsrsEngineAdapter.engineNameValue,
    'fsrs-rs',
  };

  final GeneratedDatabase database;
  final LocalFsrsOptimizerAdapter optimizer;
  final FsrsEngineAdapter _engine;
  final DateTime Function() _clock;
  final Random _random = Random.secure();

  Future<Result<T>> _transaction<T>(Future<T> Function() operation) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return Success(await database.transaction(operation));
      } on _OptimizationFailure catch (failure) {
        return Failure(failure.error);
      } on SqliteException catch (error) {
        if ((error.resultCode == 5 || error.resultCode == 6) && attempt < 5) {
          await Future<void>.delayed(Duration(milliseconds: 10 << attempt));
          continue;
        }
        return const Failure(
          DomainFailure(FailureKind.storage, 'storage.write_failed'),
        );
      } catch (_) {
        return const Failure(
          DomainFailure(FailureKind.storage, 'storage.write_failed'),
        );
      }
    }
  }

  Never _fail(FailureKind kind, String key) =>
      throw _OptimizationFailure(DomainFailure(kind, key));

  Future<List<QueryRow>> _select(
    String sql, [
    List<Variable> variables = const [],
  ]) => database.customSelect(sql, variables: variables).get();

  @override
  Future<Result<List<FsrsTrainingItem>>> loadTrainingItems() async {
    try {
      final rows = await _select(
        'SELECT content_type, content_id, rating, elapsed_days, reviewed_at, id '
        'FROM review_logs '
        "WHERE rating IN ('again', 'hard', 'good', 'easy') "
        'AND elapsed_days >= 0 '
        'ORDER BY content_type ASC, content_id ASC, reviewed_at ASC, id ASC',
      );
      return Success(_buildTrainingItems(rows));
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.read_failed'),
      );
    }
  }

  @override
  Future<Result<FsrsOptimizationResult>> previewOptimization() async {
    if (!optimizer.isAvailable) {
      return const Failure(
        DomainFailure(FailureKind.unsupported, 'fsrs.optimizer_unavailable'),
      );
    }

    final int validLogCount;
    final List<FsrsTrainingItem> trainingItems;
    final FsrsParameters baselineParameters;
    try {
      final countRow = await database
          .customSelect(
            'SELECT COUNT(*) AS n FROM review_logs '
            "WHERE rating IN ('again', 'hard', 'good', 'easy') "
            'AND elapsed_days >= 0',
          )
          .getSingle();
      validLogCount = countRow.read<int>('n');
      if (validLogCount < optimizer.minimumReviewCount) {
        return const Failure(
          DomainFailure(FailureKind.validation, 'fsrs.not_enough_data'),
        );
      }

      final itemResult = await loadTrainingItems();
      switch (itemResult) {
        case Success(:final value):
          trainingItems = value;
        case Failure(:final error):
          return Failure(error);
      }
      if (trainingItems.isEmpty) {
        return const Failure(
          DomainFailure(FailureKind.validation, 'fsrs.not_enough_data'),
        );
      }

      final prefs = await _readPreferences();
      baselineParameters = await _readActiveProfileReadOnly(
        prefs.desiredRetention,
      );
    } on _OptimizationFailure catch (failure) {
      return Failure(failure.error);
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.read_failed'),
      );
    }

    // Run native optimization in background Isolate with no DB transaction held.
    return optimizer.optimize(
      items: trainingItems,
      baselineParameters: baselineParameters,
    );
  }

  @override
  Future<Result<FsrsParameters>> activateOptimizedParameters(
    FsrsOptimizationResult optimization,
  ) {
    final validationError = _validateOptimizationResult(optimization);
    if (validationError != null) {
      return Future.value(Failure(validationError));
    }

    return _transaction(() async {
      final prefs = await _readPreferences();
      final nowUtc = _clock().toUtc();
      final nowMs = nowUtc.millisecondsSinceEpoch;
      final paramsVersion = _formatLocalParamsVersion(nowUtc);

      final candidate = FsrsParameters(
        profileId: 'fsrs-6-opt-$nowMs',
        paramsVersion: paramsVersion,
        weights: optimization.optimizedWeights,
        desiredRetention: prefs.desiredRetention,
        isDefault: false,
      );

      // Verify the runtime FSRS scheduler accepts these 21 weights before
      // committing them as the active profile.
      final probe = _engine.schedule(
        current: _engine.initialState(),
        rating: FsrsRating.good,
        reviewedAtUtc: nowUtc,
        parameters: candidate,
      );
      if (probe case Failure(:final error)) {
        throw _OptimizationFailure(error);
      }

      var profileId = candidate.profileId;
      final collision = await _select(
        'SELECT id FROM fsrs_parameter_profiles WHERE id = ?',
        [Variable<String>(profileId)],
      );
      if (collision.isNotEmpty) {
        profileId = '$profileId-${_randomHex(4)}';
      }

      final evalMetricJson = jsonEncode({
        'logLoss': optimization.optimizedMetrics.logLoss,
        'rmseBins': optimization.optimizedMetrics.rmseBins,
        'sampleCount': optimization.optimizedMetrics.sampleCount,
        'baselineLogLoss': optimization.baselineMetrics.logLoss,
        'baselineRmseBins': optimization.baselineMetrics.rmseBins,
        'improvedOverBaseline': optimization.improvedOverBaseline,
        'elapsedMilliseconds': optimization.elapsedMilliseconds,
      });

      await database.customStatement(
        'UPDATE fsrs_parameter_profiles SET is_active = 0 WHERE is_active = 1',
      );
      await database.customStatement(
        'INSERT INTO fsrs_parameter_profiles ('
        'id, engine_name, engine_version, params_version, weights_json, '
        'desired_retention, sample_count, eval_metric_json, is_default, '
        'is_active, created_at'
        ') VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, 1, ?)',
        [
          profileId,
          optimization.engineInfo.engineName,
          optimization.engineInfo.engineVersion,
          paramsVersion,
          jsonEncode(optimization.optimizedWeights),
          prefs.desiredRetention,
          optimization.optimizedMetrics.sampleCount,
          evalMetricJson,
          nowMs,
        ],
      );

      return FsrsParameters(
        profileId: profileId,
        paramsVersion: paramsVersion,
        weights: optimization.optimizedWeights,
        desiredRetention: prefs.desiredRetention,
        isDefault: false,
      );
    });
  }

  @override
  Future<Result<FsrsParameters>>
  rollbackToDefaultParameters() => _transaction(() async {
    final prefs = await _readPreferences();
    final defaultRows = await _select(
      'SELECT * FROM fsrs_parameter_profiles '
      'WHERE is_default = 1 '
      'ORDER BY created_at ASC, id ASC LIMIT 1',
    );

    if (defaultRows.isEmpty) {
      final defaults = _engine.defaultParameters(
        desiredRetention: prefs.desiredRetention,
      );
      final nowMs = _clock().toUtc().millisecondsSinceEpoch;
      await database.customStatement(
        'UPDATE fsrs_parameter_profiles SET is_active = 0 WHERE is_active = 1',
      );
      await database.customStatement(
        'INSERT INTO fsrs_parameter_profiles ('
        'id, engine_name, engine_version, params_version, weights_json, '
        'desired_retention, sample_count, eval_metric_json, is_default, '
        'is_active, created_at'
        ') VALUES (?, ?, ?, ?, ?, ?, 0, NULL, 1, 1, ?)',
        [
          defaults.profileId,
          _engine.info.engineName,
          _engine.info.engineVersion,
          defaults.paramsVersion,
          jsonEncode(defaults.weights),
          StudyPreferences.defaultDesiredRetention,
          nowMs,
        ],
      );
      return defaults;
    }

    final defaultRow = defaultRows.single;
    final decodedDefault = _decodeProfile(
      defaultRow,
      desiredRetention: prefs.desiredRetention,
    );
    final defaultId = decodedDefault.profileId;

    final activeRows = await _select(
      'SELECT id FROM fsrs_parameter_profiles WHERE is_active = 1',
    );
    final alreadySoleActiveDefault =
        activeRows.length == 1 &&
        activeRows.single.read<String>('id') == defaultId;
    if (!alreadySoleActiveDefault) {
      await database.customStatement(
        'UPDATE fsrs_parameter_profiles SET is_active = 0 WHERE id != ?',
        [defaultId],
      );
      await database.customStatement(
        'UPDATE fsrs_parameter_profiles SET is_active = 1 WHERE id = ?',
        [defaultId],
      );
    }
    return decodedDefault;
  });

  DomainFailure? _validateOptimizationResult(
    FsrsOptimizationResult optimization,
  ) {
    if (optimization.optimizedWeights.length != _expectedWeightCount ||
        optimization.optimizedWeights.any((w) => !w.isFinite)) {
      return const DomainFailure(
        FailureKind.validation,
        'fsrs.invalid_parameters',
      );
    }
    if (optimization.engineInfo.engineName.trim().isEmpty ||
        optimization.engineInfo.engineVersion.trim().isEmpty ||
        optimization.engineInfo.algorithmVersion !=
            _engine.info.algorithmVersion) {
      return const DomainFailure(
        FailureKind.validation,
        'fsrs.invalid_parameters',
      );
    }
    if (!optimization.baselineMetrics.logLoss.isFinite ||
        !optimization.baselineMetrics.rmseBins.isFinite ||
        optimization.baselineMetrics.sampleCount < 0 ||
        !optimization.optimizedMetrics.logLoss.isFinite ||
        !optimization.optimizedMetrics.rmseBins.isFinite ||
        optimization.optimizedMetrics.sampleCount < 0 ||
        optimization.elapsedMilliseconds < 0) {
      return const DomainFailure(
        FailureKind.validation,
        'fsrs.invalid_parameters',
      );
    }
    return null;
  }

  List<FsrsTrainingItem> _buildTrainingItems(List<QueryRow> rows) {
    final items = <FsrsTrainingItem>[];
    String? currentKey;
    final history = <FsrsTrainingReview>[];

    for (final row in rows) {
      final rating = _parseRating(row.read<String>('rating'));
      if (rating == null) continue;
      final contentType = row.read<String>('content_type');
      final contentId = row.read<String>('content_id');
      final key = '$contentType\u0000$contentId';

      if (key != currentKey) {
        currentKey = key;
        history.clear();
        history.add(FsrsTrainingReview(rating: rating, deltaDays: 0));
        continue;
      }

      final deltaDays = row.read<int>('elapsed_days');
      history.add(FsrsTrainingReview(rating: rating, deltaDays: deltaDays));
      if (deltaDays > 0) {
        items.add(
          FsrsTrainingItem(reviews: List<FsrsTrainingReview>.of(history)),
        );
      }
    }
    return List.unmodifiable(items);
  }

  FsrsRating? _parseRating(String raw) => switch (raw) {
    'again' => FsrsRating.again,
    'hard' => FsrsRating.hard,
    'good' => FsrsRating.good,
    'easy' => FsrsRating.easy,
    _ => null,
  };

  Future<StudyPreferences> _readPreferences() async {
    final rows = await _select(
      'SELECT key, value, value_type FROM study_preferences',
    );
    return switch (DriftStudyPreferencesRepository.parseRows(rows)) {
      Success(:final value) => value,
      Failure(:final error) => throw _OptimizationFailure(error),
    };
  }

  Future<FsrsParameters> _readActiveProfileReadOnly(
    double desiredRetention,
  ) async {
    final rows = await _select(
      'SELECT * FROM fsrs_parameter_profiles WHERE is_active = 1 LIMIT 1',
    );
    if (rows.isEmpty) {
      return _engine.defaultParameters(desiredRetention: desiredRetention);
    }
    return _decodeProfile(rows.single, desiredRetention: desiredRetention);
  }

  FsrsParameters _decodeProfile(
    QueryRow row, {
    required double desiredRetention,
  }) {
    final engineName = row.read<String>('engine_name');
    if (engineName != _engine.info.engineName &&
        !_compatibleProfileEngines.contains(engineName)) {
      _fail(FailureKind.unsupported, 'review.unsupported_scheduler_engine');
    }
    final rawWeights = row.read<String>('weights_json');
    final decoded = jsonDecode(rawWeights);
    if (decoded is! List || decoded.length != _expectedWeightCount) {
      _fail(FailureKind.storage, 'storage.invalid_fsrs_profile');
    }
    final weights = <double>[];
    for (final entry in decoded) {
      if (entry is! num || !entry.toDouble().isFinite) {
        _fail(FailureKind.storage, 'storage.invalid_fsrs_profile');
      }
      weights.add(entry.toDouble());
    }
    return FsrsParameters(
      profileId: row.read<String>('id'),
      paramsVersion: row.read<String>('params_version'),
      weights: weights,
      desiredRetention: desiredRetention,
      isDefault: row.read<int>('is_default') == 1,
    );
  }

  String _formatLocalParamsVersion(DateTime utc) {
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    final hh = utc.hour.toString().padLeft(2, '0');
    final mm = utc.minute.toString().padLeft(2, '0');
    final ss = utc.second.toString().padLeft(2, '0');
    return 'fsrs-6-local-$y$m$d-$hh$mm$ss';
  }

  String _randomHex(int bytes) => List.generate(
    bytes,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

final class _OptimizationFailure implements Exception {
  const _OptimizationFailure(this.error);
  final DomainFailure error;
}

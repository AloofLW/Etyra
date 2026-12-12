import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart' show SqliteException;

import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import '../../study/domain/study_models.dart';
import '../domain/daily_queue_planner.dart';
import '../domain/fsrs_adapter.dart';
import '../domain/review_models.dart';
import '../domain/review_repository.dart';
import 'dart_fsrs_engine_adapter.dart';
import 'drift_study_preferences_repository.dart';

/// SQLite-backed v0.2 FSRS-6 review repository.
///
/// Guarantees:
/// - Single transaction per review submission (`review_logs` + `learning_states`
///   + sibling burying marks + active default profile bootstrap).
/// - Lossless compatibility with v1 `learning_states` rows (never fabricates
///   historical stability or resets `study_count`).
/// - Fail-closed `Unsupported` when encountering unknown persisted
///   `scheduler_engine`, `fsrs_version`, `fsrs_state`, or `stage`.
final class DriftReviewRepository implements ReviewRepository {
  DriftReviewRepository(
    this.database, {
    FsrsEngineAdapter? engine,
    DailyQueuePlanner? planner,
    DateTime Function()? clock,
  }) : _engine = engine ?? const DartFsrsEngineAdapter(),
       _planner = planner ?? const DefaultDailyQueuePlanner(),
       _clock = clock ?? DateTime.now;

  static const _urgentRetrievabilityThreshold = 0.50;
  static const _expectedWeightCount = 21;
  static const _compatibleProfileEngines = {
    DartFsrsEngineAdapter.engineNameValue,
    'fsrs-rs',
  };

  final GeneratedDatabase database;
  final FsrsEngineAdapter _engine;
  final DailyQueuePlanner _planner;
  final DateTime Function() _clock;
  final Random _random = Random.secure();

  String _id() => List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  Future<Result<T>> _transaction<T>(Future<T> Function() operation) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return Success(await database.transaction(operation));
      } on _ReviewFailure catch (failure) {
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
      throw _ReviewFailure(DomainFailure(kind, key));

  Future<List<QueryRow>> _select(
    String sql, [
    List<Variable> variables = const [],
  ]) => database.customSelect(sql, variables: variables).get();

  @override
  Future<Result<FsrsParameters>> getActiveProfile() => _transaction(() async {
    final prefs = await _readPreferences();
    return _ensureActiveProfile(prefs.desiredRetention);
  });

  @override
  Future<Result<FsrsCardState>> getCardState(
    ContentType contentType,
    String contentId,
  ) {
    if (contentId.trim().isEmpty) {
      return Future.value(
        const Failure(
          DomainFailure(FailureKind.validation, 'content.invalid_id'),
        ),
      );
    }
    return _transaction(() async {
      await _assertContentExists(contentType, contentId);
      final rows = await _select(
        'SELECT * FROM learning_states WHERE content_type = ? AND content_id = ?',
        [Variable<String>(contentType.name), Variable<String>(contentId)],
      );
      if (rows.isEmpty) return _engine.initialState();
      return _decodeCardState(rows.single);
    });
  }

  @override
  Future<Result<int>> getValidReviewLogCount() async {
    try {
      final row = await database
          .customSelect('SELECT COUNT(*) AS n FROM review_logs')
          .getSingle();
      return Success(row.read<int>('n'));
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.read_failed'),
      );
    }
  }

  @override
  Future<Result<ReviewSubmissionResult>> submitReview(
    ReviewSubmissionInput input,
  ) {
    if (input.contentId.trim().isEmpty ||
        (input.responseMilliseconds != null &&
            input.responseMilliseconds! < 0)) {
      return Future.value(
        const Failure(
          DomainFailure(FailureKind.validation, 'review.invalid_input'),
        ),
      );
    }
    return _transaction(() async {
      await _assertContentExists(input.contentType, input.contentId);
      if (input.sessionId != null) {
        final sessionRows = await _select(
          'SELECT id FROM study_sessions WHERE id = ?',
          [Variable<String>(input.sessionId!)],
        );
        if (sessionRows.isEmpty) {
          _fail(FailureKind.notFound, 'study.session_not_found');
        }
      }

      final prefs = await _readPreferences();
      final profile = await _ensureActiveProfile(prefs.desiredRetention);
      final reviewedAtUtc = (input.reviewedAtUtc ?? _clock()).toUtc();
      final reviewedAtMs = reviewedAtUtc.millisecondsSinceEpoch;
      final localOffset =
          input.localUtcOffset ?? reviewedAtUtc.toLocal().timeZoneOffset;
      final learningDay = computeLearningDay(
        reviewedAtUtc,
        localUtcOffset: localOffset,
        learningDayStartHour: prefs.learningDayStartHour,
      );

      final existingRows = await _select(
        'SELECT * FROM learning_states WHERE content_type = ? AND content_id = ?',
        [
          Variable<String>(input.contentType.name),
          Variable<String>(input.contentId),
        ],
      );
      final currentState = existingRows.isEmpty
          ? _engine.initialState()
          : _decodeCardState(existingRows.single);

      final scheduleResult = _engine.schedule(
        current: currentState,
        rating: input.rating,
        reviewedAtUtc: reviewedAtUtc,
        parameters: profile,
      );
      final outcome = switch (scheduleResult) {
        Success(:final value) => value,
        Failure(:final error) => throw _ReviewFailure(error),
      };

      final logId = _id();
      await database.customStatement(
        'INSERT INTO review_logs ('
        'id, session_id, content_type, content_id, rating, used_hint, response_ms, '
        'reviewed_at, learning_day, elapsed_days, scheduled_days, '
        'scheduler_engine, scheduler_version, params_profile_id, '
        'state_before_json, state_after_json'
        ') VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          logId,
          input.sessionId,
          input.contentType.name,
          input.contentId,
          input.rating.name,
          input.usedHint ? 1 : 0,
          input.responseMilliseconds,
          reviewedAtMs,
          learningDay,
          outcome.elapsedDays,
          outcome.scheduledDays,
          _engine.info.engineName,
          _engine.info.algorithmVersion,
          profile.profileId,
          outcome.stateBeforeJson,
          outcome.stateAfterJson,
        ],
      );

      final next = outcome.nextState;
      final nextDueMs = next.dueAtUtc?.millisecondsSinceEpoch;
      final v1Stage =
          input.rating == FsrsRating.good || input.rating == FsrsRating.easy
          ? LearningStage.learned.storageValue
          : LearningStage.learning.storageValue;

      await database.customStatement(
        'INSERT INTO learning_states ('
        'content_type, content_id, stage, last_studied_at, study_count, '
        'due_at, fsrs_state_json, fsrs_due_at, fsrs_version, '
        'scheduler_engine, params_profile_id, fsrs_state, stability, difficulty, '
        'reps, lapses, scheduled_days, consecutive_lapses, '
        'consecutive_good_after_leech, is_leech, buried_until_day'
        ') VALUES (?, ?, ?, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL) '
        'ON CONFLICT (content_type, content_id) DO UPDATE SET '
        "stage = CASE WHEN learning_states.stage = 'learned' THEN 'learned' ELSE excluded.stage END, "
        'last_studied_at = excluded.last_studied_at, '
        'study_count = learning_states.study_count + 1, '
        'due_at = excluded.due_at, '
        'fsrs_state_json = excluded.fsrs_state_json, '
        'fsrs_due_at = excluded.fsrs_due_at, '
        'fsrs_version = excluded.fsrs_version, '
        'scheduler_engine = excluded.scheduler_engine, '
        'params_profile_id = excluded.params_profile_id, '
        'fsrs_state = excluded.fsrs_state, '
        'stability = excluded.stability, '
        'difficulty = excluded.difficulty, '
        'reps = excluded.reps, '
        'lapses = excluded.lapses, '
        'scheduled_days = excluded.scheduled_days, '
        'consecutive_lapses = excluded.consecutive_lapses, '
        'consecutive_good_after_leech = excluded.consecutive_good_after_leech, '
        'is_leech = excluded.is_leech, '
        'buried_until_day = NULL',
        [
          input.contentType.name,
          input.contentId,
          v1Stage,
          reviewedAtMs,
          nextDueMs,
          outcome.stateAfterJson,
          nextDueMs,
          _engine.info.algorithmVersion,
          _engine.info.engineName,
          profile.profileId,
          next.state.storageValue,
          next.stability,
          next.difficulty,
          next.reps,
          next.lapses,
          next.scheduledDays,
          next.consecutiveLapses,
          next.consecutiveGoodAfterLeech,
          next.isLeech ? 1 : 0,
        ],
      );

      final buriedSiblingIds = <String>[];
      String? triggeredAnchorRootId;
      if (input.contentType == ContentType.word) {
        final rootRows = await _select(
          "SELECT component_id FROM word_components "
          "WHERE word_id = ? AND component_type = 'root' "
          'ORDER BY component_id ASC',
          [Variable<String>(input.contentId)],
        );
        final rootIds = rootRows
            .map((r) => r.read<String>('component_id'))
            .toList();

        if (next.isLeech && rootIds.isNotEmpty) {
          triggeredAnchorRootId = rootIds.first;
        }

        // ADR-030 / CONTRACTS_V0_2 §4.3: Sibling burying applies only when a
        // cross-day review-stage word is reviewed (never during initial
        // family-grouped learning).
        if (prefs.siblingBuryingEnabled &&
            currentState.state == FsrsMemoryState.review &&
            rootIds.isNotEmpty) {
          final tomorrow = nextLearningDay(learningDay);
          final placeholders = List.filled(rootIds.length, '?').join(', ');
          final siblingRows = await _select(
            'SELECT ls.* FROM learning_states ls '
            'WHERE ls.content_type = ? '
            'AND ls.content_id != ? '
            "AND ls.fsrs_state = 'review' "
            'AND ls.is_leech = 0 '
            'AND ls.due_at IS NOT NULL '
            'AND ls.due_at <= ? '
            'AND ls.content_id IN ('
            "  SELECT DISTINCT wc.word_id FROM word_components wc "
            "  WHERE wc.component_type = 'root' AND wc.component_id IN ($placeholders)"
            ') '
            'ORDER BY ls.content_id ASC',
            [
              Variable<String>(ContentType.word.name),
              Variable<String>(input.contentId),
              Variable<int>(reviewedAtMs),
              for (final rootId in rootIds) Variable<String>(rootId),
            ],
          );
          for (final siblingRow in siblingRows) {
            final siblingState = _decodeCardState(siblingRow);
            final r = _engine.retrievability(
              state: siblingState,
              asOfUtc: reviewedAtUtc,
              parameters: profile,
            );
            if (r != null && r < _urgentRetrievabilityThreshold) {
              continue; // Urgent overdue sibling is not buried.
            }
            final siblingId = siblingRow.read<String>('content_id');
            await database.customStatement(
              'UPDATE learning_states SET buried_until_day = ? '
              'WHERE content_type = ? AND content_id = ?',
              [tomorrow, ContentType.word.name, siblingId],
            );
            buriedSiblingIds.add(siblingId);
          }
        }
      }

      return ReviewSubmissionResult(
        reviewLogId: logId,
        contentType: input.contentType,
        contentId: input.contentId,
        updatedState: next,
        elapsedDays: outcome.elapsedDays,
        scheduledDays: outcome.scheduledDays,
        learningDay: learningDay,
        buriedSiblingWordIds: buriedSiblingIds,
        triggeredAnchorRootId: triggeredAnchorRootId,
      );
    });
  }

  @override
  Future<Result<DailyStudyPlan>> buildDailyStudyPlan({
    DateTime? asOfUtc,
    Duration? localUtcOffset,
    bool pauseNewWordsForCatchUp = false,
  }) => _transaction(() async {
    final prefs = await _readPreferences();
    final profile = await _readActiveProfileReadOnly(prefs.desiredRetention);
    final nowUtc = (asOfUtc ?? _clock()).toUtc();
    final offset = localUtcOffset ?? nowUtc.toLocal().timeZoneOffset;
    final learningDay = computeLearningDay(
      nowUtc,
      localUtcOffset: offset,
      learningDayStartHour: prefs.learningDayStartHour,
    );

    final rootRows = await _select('SELECT id FROM roots ORDER BY id ASC');
    final wordRows = await _select(
      'SELECT id, normalized_word FROM words ORDER BY normalized_word ASC, id ASC',
    );
    final componentRows = await _select(
      "SELECT word_id, component_id FROM word_components "
      "WHERE component_type = 'root' "
      'ORDER BY word_id ASC, component_id ASC',
    );
    final stateRows = await _select('SELECT * FROM learning_states');
    final goodRootLogRows = await _select(
      "SELECT DISTINCT content_id FROM review_logs "
      "WHERE content_type = 'root' AND rating IN ('good', 'easy')",
    );
    final todayLogRows = await _select(
      'SELECT content_type, content_id, state_before_json '
      'FROM review_logs WHERE learning_day = ?',
      [Variable<String>(learningDay)],
    );

    final verifiedRootsByWord = <String, List<String>>{};
    for (final row in componentRows) {
      verifiedRootsByWord
          .putIfAbsent(row.read<String>('word_id'), () => [])
          .add(row.read<String>('component_id'));
    }

    final statesByKey = <(String, String), (FsrsCardState, String)>{};
    for (final row in stateRows) {
      final type = row.read<String>('content_type');
      final id = row.read<String>('content_id');
      final decoded = _decodeCardState(row);
      statesByKey[(type, id)] = (decoded, row.read<String>('stage'));
    }

    final rootsWithGoodReview = goodRootLogRows
        .map((r) => r.read<String>('content_id'))
        .toSet();

    final reviewedRootIdsToday = <String>{};
    final reviewedWordRootIdsToday = <String>{};
    final newWordIdsToday = <String>{};
    var reviewsCompletedToday = 0;

    for (final log in todayLogRows) {
      final type = log.read<String>('content_type');
      final id = log.read<String>('content_id');
      final beforeState = _extractStateFromSnapshot(
        log.read<String>('state_before_json'),
      );
      if (type == ContentType.root.name) {
        reviewedRootIdsToday.add(id);
      }
      if (beforeState == FsrsMemoryState.newCard) {
        if (type == ContentType.word.name) {
          newWordIdsToday.add(id);
        }
      } else {
        reviewsCompletedToday++;
        if (type == ContentType.word.name &&
            beforeState == FsrsMemoryState.review) {
          final linkedRoots = verifiedRootsByWord[id];
          if (linkedRoots != null) {
            reviewedWordRootIdsToday.addAll(linkedRoots);
          }
        }
      }
    }

    final initialCardState = _engine.initialState();
    final candidateRoots = <DailyPlanCandidateRoot>[];
    for (final row in rootRows) {
      final rootId = row.read<String>('id');
      final entry = statesByKey[(ContentType.root.name, rootId)];
      final state = entry?.$1 ?? initialCardState;
      final v1Stage = entry?.$2;
      final isAnchored =
          v1Stage == LearningStage.learned.storageValue ||
          state.state == FsrsMemoryState.review ||
          rootsWithGoodReview.contains(rootId);
      final r = entry == null
          ? null
          : _engine.retrievability(
              state: state,
              asOfUtc: nowUtc,
              parameters: profile,
            );
      candidateRoots.add(
        DailyPlanCandidateRoot(
          rootId: rootId,
          state: state,
          isAnchored: isAnchored,
          retrievability: r,
        ),
      );
    }

    final candidateWords = <DailyPlanCandidateWord>[];
    for (final row in wordRows) {
      final wordId = row.read<String>('id');
      final normalized = row.read<String>('normalized_word');
      final entry = statesByKey[(ContentType.word.name, wordId)];
      final state = entry?.$1 ?? initialCardState;
      final r = entry == null
          ? null
          : _engine.retrievability(
              state: state,
              asOfUtc: nowUtc,
              parameters: profile,
            );
      candidateWords.add(
        DailyPlanCandidateWord(
          wordId: wordId,
          normalizedWord: normalized,
          state: state,
          verifiedRootIds: verifiedRootsByWord[wordId] ?? const [],
          retrievability: r,
        ),
      );
    }

    return _planner.buildPlan(
      DailyPlanInput(
        asOfUtc: nowUtc,
        learningDay: learningDay,
        preferences: prefs,
        roots: candidateRoots,
        words: candidateWords,
        reviewedRootIdsToday: reviewedRootIdsToday,
        reviewedWordRootIdsToday: reviewedWordRootIdsToday,
        newWordsStudiedToday: newWordIdsToday.length,
        reviewsCompletedToday: reviewsCompletedToday,
        pauseNewWordsForCatchUp: pauseNewWordsForCatchUp,
      ),
    );
  });

  Future<void> _assertContentExists(
    ContentType contentType,
    String contentId,
  ) async {
    final table = contentType == ContentType.root ? 'roots' : 'words';
    final rows = await _select('SELECT id FROM $table WHERE id = ?', [
      Variable<String>(contentId),
    ]);
    if (rows.isEmpty) {
      _fail(FailureKind.notFound, 'content.not_found');
    }
  }

  Future<StudyPreferences> _readPreferences() async {
    final rows = await _select(
      'SELECT key, value, value_type FROM study_preferences',
    );
    return switch (DriftStudyPreferencesRepository.parseRows(rows)) {
      Success(:final value) => value,
      Failure(:final error) => throw _ReviewFailure(error),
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

  Future<FsrsParameters> _ensureActiveProfile(double desiredRetention) async {
    final rows = await _select(
      'SELECT * FROM fsrs_parameter_profiles WHERE is_active = 1 LIMIT 1',
    );
    if (rows.isNotEmpty) {
      return _decodeProfile(rows.single, desiredRetention: desiredRetention);
    }
    final defaults = _engine.defaultParameters(
      desiredRetention: desiredRetention,
    );
    final nowMs = _clock().toUtc().millisecondsSinceEpoch;
    await database.customStatement(
      'INSERT OR IGNORE INTO fsrs_parameter_profiles ('
      'id, engine_name, engine_version, params_version, weights_json, '
      'desired_retention, sample_count, eval_metric_json, is_default, is_active, created_at'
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

  FsrsCardState _decodeCardState(QueryRow row) {
    final rawStage = row.read<String>('stage');
    if (!LearningStage.values.any((s) => s.storageValue == rawStage)) {
      _fail(FailureKind.unsupported, 'study.unknown_learning_stage');
    }

    final engineName = row.readNullable<String>('scheduler_engine');
    if (engineName != null && engineName != _engine.info.engineName) {
      _fail(FailureKind.unsupported, 'review.unsupported_scheduler_engine');
    }

    final version = row.readNullable<String>('fsrs_version');
    if (version != null && version != _engine.info.algorithmVersion) {
      _fail(FailureKind.unsupported, 'review.unsupported_scheduler_version');
    }

    final rawFsrsState = row.readNullable<String>('fsrs_state');
    if (rawFsrsState == null) {
      // Lossless v1 row with no v0.2 FSRS scheduling data yet.
      return _engine.initialState();
    }

    final parsedState = FsrsMemoryState.fromStorage(rawFsrsState);
    if (parsedState == null) {
      _fail(FailureKind.unsupported, 'review.unknown_fsrs_state');
    }

    int? step;
    final rawJson = row.readNullable<String>('fsrs_state_json');
    if (rawJson != null) {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) {
        _fail(FailureKind.storage, 'storage.invalid_fsrs_state');
      }
      final rawStep = decoded['step'];
      if (rawStep != null && rawStep is! int) {
        _fail(FailureKind.storage, 'storage.invalid_fsrs_state');
      }
      step = rawStep as int?;
    }

    final dueMs =
        row.readNullable<int>('fsrs_due_at') ?? row.readNullable<int>('due_at');
    final lastReviewMs = row.readNullable<int>('last_studied_at');

    return FsrsCardState(
      state: parsedState,
      stability: row.readNullable<double>('stability'),
      difficulty: row.readNullable<double>('difficulty'),
      reps: row.read<int>('reps'),
      lapses: row.read<int>('lapses'),
      scheduledDays: row.readNullable<int>('scheduled_days'),
      dueAtUtc: dueMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(dueMs, isUtc: true),
      lastReviewAtUtc: lastReviewMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastReviewMs, isUtc: true),
      consecutiveLapses: row.read<int>('consecutive_lapses'),
      consecutiveGoodAfterLeech: row.read<int>('consecutive_good_after_leech'),
      isLeech: row.read<int>('is_leech') == 1,
      buriedUntilDay: row.readNullable<String>('buried_until_day'),
      step: step,
    );
  }

  FsrsMemoryState? _extractStateFromSnapshot(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map<String, dynamic>) {
        final raw = decoded['state'];
        if (raw is String) return FsrsMemoryState.fromStorage(raw);
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}

final class _ReviewFailure implements Exception {
  const _ReviewFailure(this.error);
  final DomainFailure error;
}

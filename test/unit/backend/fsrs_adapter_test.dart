import 'package:etyra/features/review/data/dart_fsrs_engine_adapter.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter_test/flutter_test.dart';

T _value<T>(Result<T> result) {
  expect(result, isA<Success<T>>());
  return (result as Success<T>).value;
}

void main() {
  const adapter = DartFsrsEngineAdapter();

  group('DartFsrsEngineAdapter (FSRS-6 reference vectors)', () {
    test('exposes locked engine metadata and 21 default FSRS-6 weights', () {
      expect(adapter.info.engineName, 'dart-fsrs');
      expect(adapter.info.engineVersion, '2.0.1');
      expect(adapter.info.algorithmVersion, 'fsrs-6');

      final defaults = adapter.defaultParameters();
      expect(defaults.profileId, 'fsrs-6-default');
      expect(defaults.paramsVersion, 'fsrs-6-default');
      expect(defaults.desiredRetention, 0.90);
      expect(defaults.isDefault, isTrue);
      expect(defaults.weights, hasLength(21));
      expect(defaults.weights.first, 0.2172);
      expect(defaults.weights.last, 0.2);
    });

    test(
      'reproduces official fsrs 2.0.1 test_review_card interval vector exactly',
      () {
        final params = adapter.defaultParameters(desiredRetention: 0.90);
        const ratings = [
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.again,
          FsrsRating.again,
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.good,
        ];

        var state = adapter.initialState();
        var now = DateTime.utc(2022, 11, 29, 12, 30, 0);
        final ivlHistory = <int>[];

        for (final rating in ratings) {
          final outcome = _value(
            adapter.schedule(
              current: state,
              rating: rating,
              reviewedAtUtc: now,
              parameters: params,
            ),
          );
          ivlHistory.add(outcome.scheduledDays);
          state = outcome.nextState;
          now = state.dueAtUtc!;
        }

        expect(ivlHistory, [0, 4, 14, 45, 135, 372, 0, 0, 2, 5, 10, 20, 40]);
        expect(state.reps, 13);
        expect(
          state.lapses,
          1,
        ); // Only the first `again` occurred in review stage.
        expect(state.dueAtUtc!.isUtc, isTrue);
      },
    );

    test(
      'reproduces official fsrs 2.0.1 test_memo_state stability & difficulty',
      () {
        final params = adapter.defaultParameters(desiredRetention: 0.90);
        const ratings = [
          FsrsRating.again,
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.good,
          FsrsRating.good,
        ];
        const ivlHistory = [0, 0, 1, 3, 8, 21];

        var state = adapter.initialState();
        var now = DateTime.utc(2022, 11, 29, 12, 30, 0);
        for (var i = 0; i < ratings.length; i++) {
          now = now.add(Duration(days: ivlHistory[i]));
          state = _value(
            adapter.schedule(
              current: state,
              rating: ratings[i],
              reviewedAtUtc: now,
              parameters: params,
            ),
          ).nextState;
        }
        state = _value(
          adapter.schedule(
            current: state,
            rating: FsrsRating.good,
            reviewedAtUtc: now,
            parameters: params,
          ),
        ).nextState;

        expect(state.stability, closeTo(49.4472, 0.0001));
        expect(state.difficulty, closeTo(6.8271, 0.0001));
      },
    );

    test('handles all 4 ratings on initial card, preview, retrievability, and non-UTC timestamps', () {
      final params = adapter.defaultParameters();
      final initial = adapter.initialState();
      expect(
        adapter.retrievability(
          state: initial,
          asOfUtc: DateTime.utc(2026, 12, 5),
          parameters: params,
        ),
        isNull,
      );

      // Non-UTC timestamp is normalized cleanly to UTC without throwing.
      final localTime = DateTime(2026, 12, 5, 12, 0);
      final preview = _value(
        adapter.preview(
          current: initial,
          reviewedAtUtc: localTime,
          parameters: params,
        ),
      );
      expect(preview.keys, containsAll(FsrsRating.values));
      expect(
        preview[FsrsRating.again]!.nextState.state,
        FsrsMemoryState.learning,
      );
      expect(
        preview[FsrsRating.hard]!.nextState.state,
        FsrsMemoryState.learning,
      );
      expect(
        preview[FsrsRating.good]!.nextState.state,
        FsrsMemoryState.learning,
      );
      expect(preview[FsrsRating.easy]!.nextState.state, FsrsMemoryState.review);
      expect(preview[FsrsRating.easy]!.nextState.dueAtUtc!.isUtc, isTrue);
      expect(
        preview[FsrsRating.easy]!.nextState.lastReviewAtUtc!.isUtc,
        isTrue,
      );

      final reviewed = preview[FsrsRating.easy]!.nextState;
      final rDay0 = adapter.retrievability(
        state: reviewed,
        asOfUtc: reviewed.lastReviewAtUtc!,
        parameters: params,
      )!;
      final rDay10 = adapter.retrievability(
        state: reviewed,
        asOfUtc: reviewed.lastReviewAtUtc!.add(const Duration(days: 10)),
        parameters: params,
      )!;
      expect(rDay0, closeTo(1.0, 1e-9));
      expect(rDay10, lessThan(rDay0));
      expect(rDay10, greaterThan(0.0));
    });

    test('Leech flag sets after 2 consecutive cross-day lapses and clears after 2 consecutive cross-day goods', () {
      final params = adapter.defaultParameters();
      var state = adapter.initialState();
      var t = DateTime.utc(2026, 12, 1, 10);

      // Graduate to review via two good steps.
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.good,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;
      t = state.dueAtUtc!;
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.good,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;
      expect(state.state, FsrsMemoryState.review);
      expect(state.isLeech, isFalse);

      // 1st cross-day lapse -> relearning; consecutiveLapses = 1, not yet leech.
      t = state.dueAtUtc!;
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.again,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;
      expect(state.state, FsrsMemoryState.relearning);
      expect(state.lapses, 1);
      expect(state.consecutiveLapses, 1);
      expect(state.isLeech, isFalse);

      // Re-graduate in-session -> review; consecutiveLapses must be preserved as 1!
      t = state.dueAtUtc!;
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.good,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;
      expect(state.state, FsrsMemoryState.review);
      expect(state.consecutiveLapses, 1);
      expect(state.isLeech, isFalse);

      // 2nd consecutive cross-day lapse -> triggers isLeech = true!
      t = state.dueAtUtc!;
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.again,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;
      expect(state.lapses, 2);
      expect(state.consecutiveLapses, 2);
      expect(state.isLeech, isTrue);

      // Re-graduate in-session -> still leech.
      t = state.dueAtUtc!;
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.good,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;
      expect(state.state, FsrsMemoryState.review);
      expect(state.isLeech, isTrue);
      expect(state.consecutiveGoodAfterLeech, 0);

      // 1st cross-day good -> consecutiveGoodAfterLeech = 1, still leech.
      t = state.dueAtUtc!;
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.good,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;
      expect(state.isLeech, isTrue);
      expect(state.consecutiveGoodAfterLeech, 1);

      // Hard resets consecutiveGoodAfterLeech without clearing leech.
      t = state.dueAtUtc!;
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.hard,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;
      expect(state.isLeech, isTrue);
      expect(state.consecutiveGoodAfterLeech, 0);

      // 2 consecutive cross-day goods clear isLeech -> false.
      t = state.dueAtUtc!;
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.good,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;
      expect(state.isLeech, isTrue);
      t = state.dueAtUtc!;
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.good,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;
      expect(state.isLeech, isFalse);
      expect(state.consecutiveGoodAfterLeech, 0);
    });

    test('Leech flag also triggers at cumulative lapses >= 4 even when non-consecutive', () {
      final params = adapter.defaultParameters();
      var state = adapter.initialState();
      var t = DateTime.utc(2026, 12, 1, 10);

      // Graduate via easy.
      state = _value(
        adapter.schedule(
          current: state,
          rating: FsrsRating.easy,
          reviewedAtUtc: t,
          parameters: params,
        ),
      ).nextState;

      for (var i = 1; i <= 4; i++) {
        // Lapse in review.
        t = state.dueAtUtc!;
        state = _value(
          adapter.schedule(
            current: state,
            rating: FsrsRating.again,
            reviewedAtUtc: t,
            parameters: params,
          ),
        ).nextState;
        expect(state.lapses, i);
        if (i < 4) {
          expect(state.isLeech, isFalse);
          // Re-graduate and then pass one cross-day review to reset consecutiveLapses.
          t = state.dueAtUtc!;
          state = _value(
            adapter.schedule(
              current: state,
              rating: FsrsRating.good,
              reviewedAtUtc: t,
              parameters: params,
            ),
          ).nextState;
          t = state.dueAtUtc!;
          state = _value(
            adapter.schedule(
              current: state,
              rating: FsrsRating.good,
              reviewedAtUtc: t,
              parameters: params,
            ),
          ).nextState;
          expect(state.consecutiveLapses, 0);
        } else {
          expect(state.isLeech, isTrue);
        }
      }
    });

    test(
      'rejects invalid weights or desiredRetention with validation failure',
      () {
        final badWeights = FsrsParameters(
          profileId: 'bad',
          paramsVersion: 'bad',
          weights: const [1.0, 2.0],
          desiredRetention: 0.90,
          isDefault: false,
        );
        final r1 = adapter.schedule(
          current: adapter.initialState(),
          rating: FsrsRating.good,
          reviewedAtUtc: DateTime.utc(2026, 12, 5),
          parameters: badWeights,
        );
        expect(r1, isA<Failure<FsrsScheduleOutcome>>());
        expect(
          (r1 as Failure<FsrsScheduleOutcome>).error.kind,
          FailureKind.validation,
        );

        final badRetention = adapter.defaultParameters(desiredRetention: 1.5);
        final r2 = adapter.schedule(
          current: adapter.initialState(),
          rating: FsrsRating.good,
          reviewedAtUtc: DateTime.utc(2026, 12, 5),
          parameters: badRetention,
        );
        expect(r2, isA<Failure<FsrsScheduleOutcome>>());
        expect(
          (r2 as Failure<FsrsScheduleOutcome>).error.kind,
          FailureKind.validation,
        );
      },
    );
  });

  group('computeLearningDay & UnavailableFsrsOptimizerAdapter', () {
    test('applies local timezone offset and 04:00 day boundary accurately', () {
      const utcPlus8 = Duration(hours: 8);
      // 2026-12-06 03:59 +08:00 (2026-12-05 19:59 UTC) -> still 2026-12-05!
      expect(
        computeLearningDay(
          DateTime.utc(2026, 12, 5, 19, 59),
          localUtcOffset: utcPlus8,
          learningDayStartHour: 4,
        ),
        '2026-12-05',
      );
      // 2026-12-06 04:00 +08:00 (2026-12-05 20:00 UTC) -> rolls over to 2026-12-06!
      expect(
        computeLearningDay(
          DateTime.utc(2026, 12, 5, 20, 0),
          localUtcOffset: utcPlus8,
          learningDayStartHour: 4,
        ),
        '2026-12-06',
      );
      expect(nextLearningDay('2026-12-31'), '2027-01-01');
    });

    test('UnavailableFsrsOptimizerAdapter honestly reports unavailable and 400 threshold', () async {
      const optimizer = UnavailableFsrsOptimizerAdapter();
      expect(optimizer.isAvailable, isFalse);
      expect(optimizer.minimumReviewCount, 400);
      expect(optimizer.info, isNull);

      final optRes = await optimizer.optimize(
        items: const [],
        baselineParameters: adapter.defaultParameters(),
      );
      expect(optRes, isA<Failure<FsrsOptimizationResult>>());
      expect(
        (optRes as Failure<FsrsOptimizationResult>).error.kind,
        FailureKind.unsupported,
      );
      expect(optRes.error.messageKey, 'fsrs.optimizer_unavailable');

      final evalRes = await optimizer.evaluate(
        items: const [],
        parameters: adapter.defaultParameters(),
      );
      expect(evalRes, isA<Failure<FsrsEvaluationMetrics>>());
      expect(
        (evalRes as Failure<FsrsEvaluationMetrics>).error.kind,
        FailureKind.unsupported,
      );
    });
  });
}

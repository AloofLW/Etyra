import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/shared/data/in_memory_content_repository.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/study/application/study_commands.dart';
import 'package:etyra/features/study/data/drift_study_repository.dart';
import 'package:etyra/features/study/data/in_memory_study_repository.dart';
import 'package:etyra/features/study/domain/study_models.dart';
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

Root _memoryRoot(String id) => Root(
  id: id,
  lemma: 'TEST_ONLY',
  displayForm: 'prompt-$id',
  language: 'TEST_ONLY',
  meaning: 'answer-$id',
  verificationStatus: VerificationStatus.unverified,
  sources: const [],
);

void main() {
  group('DriftStudyRepository session recovery, stale cleanup & clock guard', () {
    late Directory directory;
    late File file;
    late AppDatabase database;
    final t0 = DateTime.utc(2026, 11, 1, 8);

    Future<void> addRoot(String id) => database.customStatement(
      'INSERT INTO roots (id, lemma, display_form, language, meaning, verification_status, source_refs, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, 0, 0)',
      [
        id,
        'TEST_ONLY',
        'prompt-$id',
        'TEST_ONLY',
        'answer-$id',
        'unverified',
        '[]',
      ],
    );

    setUp(() async {
      allowIntentionalMultipleDatabases(); // reopening file simulates restart
      directory = await Directory.systemTemp.createTemp('etyra_recovery_');
      file = File('${directory.path}/recovery.sqlite');
      database = AppDatabase(NativeDatabase(file));
    });

    tearDown(() async {
      await database.close();
      await directory.delete(recursive: true);
    });

    Future<void> restart() async {
      await database.close();
      database = AppDatabase(NativeDatabase(file));
    }

    Future<int> count(String sql) async =>
        (await database.customSelect(sql).getSingle()).read<int>('n');

    test(
      'findResumableSession returns null when no active session exists',
      () async {
        await addRoot('a');
        final repo = DriftStudyRepository(database, clock: () => t0);
        final find = FindResumableSession(repo);
        expect(_value(await find()), isNull);

        final start = _value(await repo.startStudySession(StudyMode.roots));
        _value(await repo.abandonSession(start.session!.id));
        expect(_value(await find()), isNull);

        final start2 = _value(await repo.startStudySession(StudyMode.roots));
        _value(
          await repo.submitAnswer(
            AnswerInput(
              sessionId: start2.session!.id,
              itemId: 'a',
              rating: AnswerRating.recalled,
            ),
          ),
        );
        expect(_value(await find()), isNull);
      },
    );

    test(
      'discovers and resumes unfinished session snapshot across restart',
      () async {
        await addRoot('a');
        await addRoot('b');
        await addRoot('c');
        var repo = DriftStudyRepository(database, clock: () => t0);
        final start = _value(
          await repo.startStudySession(
            StudyMode.roots,
            contentIds: ['c', 'b', 'a'],
          ),
        );
        final id = start.session!.id;
        _value(
          await repo.submitAnswer(
            AnswerInput(
              sessionId: id,
              itemId: 'c',
              rating: AnswerRating.recalled,
            ),
          ),
        );
        _value(await repo.skipItem(id, 'b'));

        // Mutate content after snapshot; resumed card must keep snapshot text.
        await database.customStatement(
          "UPDATE roots SET meaning = 'changed-after-start' WHERE id = 'a'",
        );

        await restart();
        repo = DriftStudyRepository(
          database,
          clock: () => t0.add(const Duration(minutes: 5)),
        );
        final resumable = _value(await FindResumableSession(repo)());
        expect(resumable, isNotNull);
        expect(resumable!.session.id, id);
        expect(resumable.session.mode, StudyMode.roots);
        expect(resumable.session.status, StudySessionStatus.active);
        expect(resumable.session.startedAt, t0);
        expect(resumable.session.finishedAt, isNull);
        expect(resumable.currentCard.itemId, 'a');
        expect(resumable.currentCard.answer, 'answer-a');
        expect(resumable.currentCard.position, 3);
        expect(resumable.currentCard.total, 3);
        expect(resumable.completedCount, 1);
        expect(resumable.skippedCount, 1);
        expect(resumable.totalCount, 3);

        final done = _value(
          await repo.submitAnswer(
            AnswerInput(
              sessionId: resumable.session.id,
              itemId: resumable.currentCard.itemId,
              rating: AnswerRating.needsPractice,
            ),
          ),
        );
        expect(done.sessionFinished, isTrue);
        expect(_value(await FindResumableSession(repo)()), isNull);
      },
    );

    test(
      'picks the most recently active among multiple orphan sessions',
      () async {
        await addRoot('a');
        await addRoot('b');
        var now = t0;
        var repo = DriftStudyRepository(database, clock: () => now);

        final s1 = _value(await repo.startStudySession(StudyMode.roots))
            .session!
            .id;
        now = t0.add(const Duration(minutes: 10));
        final s2 = _value(await repo.startStudySession(StudyMode.roots))
            .session!
            .id;

        // Newer s2 wins before any answers.
        expect(_value(await FindResumableSession(repo)())!.session.id, s2);

        // Answering in s1 later makes s1 the most recently active.
        now = t0.add(const Duration(minutes: 20));
        _value(
          await repo.submitAnswer(
            AnswerInput(
              sessionId: s1,
              itemId: 'a',
              rating: AnswerRating.recalled,
            ),
          ),
        );

        await restart();
        repo = DriftStudyRepository(database, clock: () => now);
        final resumable = _value(await FindResumableSession(repo)())!;
        expect(resumable.session.id, s1);
        expect(resumable.currentCard.itemId, 'b');
        expect(resumable.completedCount, 1);
      },
    );

    test('abandonStaleSessions cleans >24h orphans idempotently and preserves logs/states', () async {
      await addRoot('a');
      await addRoot('b');
      var now = t0;
      var repo = DriftStudyRepository(database, clock: () => now);

      // s1: started at t0, answered 'a' at t0+1h -> last activity t0+1h (stale at t0+26h)
      final s1 = _value(await repo.startStudySession(StudyMode.roots))
          .session!
          .id;
      now = t0.add(const Duration(hours: 1));
      _value(
        await repo.submitAnswer(
          AnswerInput(
            sessionId: s1,
            itemId: 'a',
            rating: AnswerRating.recalled,
          ),
        ),
      );

      // s2: started at t0+1h, answered 'a' at t0+10h -> last activity t0+10h (fresh at t0+26h)
      final s2 = _value(await repo.startStudySession(StudyMode.roots))
          .session!
          .id;
      now = t0.add(const Duration(hours: 10));
      _value(
        await repo.submitAnswer(
          AnswerInput(
            sessionId: s2,
            itemId: 'a',
            rating: AnswerRating.needsPractice,
          ),
        ),
      );

      // s3: started at t0+1h30m, no answers -> last activity t0+1h30m (stale at t0+26h)
      now = t0.add(const Duration(hours: 1, minutes: 30));
      final s3 = _value(await repo.startStudySession(StudyMode.roots))
          .session!
          .id;

      await restart();
      final cleanupTime = t0.add(const Duration(hours: 26));
      repo = DriftStudyRepository(database, clock: () => cleanupTime);
      final abandonStale = AbandonStaleSessions(repo);

      // Negative olderThan is rejected without touching data.
      _failure(
        await abandonStale(olderThan: const Duration(seconds: -1)),
        FailureKind.validation,
      );

      final firstCount = _value(await abandonStale());
      expect(firstCount, 2); // s1 and s3 abandoned, s2 stays active

      // Idempotent second call at a later timestamp does not change finished_at.
      final s1FinishedBefore =
          (await database
                  .customSelect(
                    'SELECT finished_at FROM study_sessions WHERE id = ?',
                    variables: [Variable<String>(s1)],
                  )
                  .getSingle())
              .read<int>('finished_at');
      expect(s1FinishedBefore, cleanupTime.millisecondsSinceEpoch);

      repo = DriftStudyRepository(
        database,
        clock: () => cleanupTime.add(const Duration(hours: 1)),
      );
      expect(_value(await AbandonStaleSessions(repo)()), 0);

      final s1FinishedAfter =
          (await database
                  .customSelect(
                    'SELECT finished_at FROM study_sessions WHERE id = ?',
                    variables: [Variable<String>(s1)],
                  )
                  .getSingle())
              .read<int>('finished_at');
      expect(s1FinishedAfter, s1FinishedBefore);

      // Only s2 remains resumable; s3 is abandoned; events and states are intact.
      final resumable = _value(await FindResumableSession(repo)())!;
      expect(resumable.session.id, s2);
      expect(
        await count(
          "SELECT COUNT(*) AS n FROM study_sessions WHERE status = 'abandoned'",
        ),
        2,
      );
      expect(
        _value(await repo.abandonSession(s3)).status,
        StudySessionStatus.abandoned,
      );
      expect(await count('SELECT COUNT(*) AS n FROM study_logs'), 2);
      expect(await count('SELECT COUNT(*) AS n FROM learning_states'), 1);
    });

    test(
      'abandonStaleSessions rolls back completely on unknown persisted mode',
      () async {
        await addRoot('a');
        var repo = DriftStudyRepository(database, clock: () => t0);
        final s1 = _value(await repo.startStudySession(StudyMode.roots))
            .session!
            .id;
        final s2 = _value(await repo.startStudySession(StudyMode.roots))
            .session!
            .id;
        await database.customStatement(
          'UPDATE study_sessions SET mode = ? WHERE id = ?',
          ['future', s2],
        );

        repo = DriftStudyRepository(
          database,
          clock: () => t0.add(const Duration(hours: 30)),
        );
        _failure(await AbandonStaleSessions(repo)(), FailureKind.unsupported);
        expect(
          await count(
            "SELECT COUNT(*) AS n FROM study_sessions WHERE status = 'active'",
          ),
          2,
        );
        // s1 was not partially updated.
        final row = await database
            .customSelect(
              'SELECT status FROM study_sessions WHERE id = ?',
              variables: [Variable<String>(s1)],
            )
            .getSingle();
        expect(row.read<String>('status'), 'active');
      },
    );

    test('clock rollback clamps finished_at to started_at on answer, skip, and abandon', () async {
      await addRoot('a');
      await addRoot('b');
      final rolledBack = t0.subtract(const Duration(hours: 2));

      // 1) submitAnswer on last card
      var repo = DriftStudyRepository(database, clock: () => t0);
      final sAnswer = _value(
        await repo.startStudySession(StudyMode.roots, contentIds: ['a']),
      ).session!.id;
      await restart();
      repo = DriftStudyRepository(database, clock: () => rolledBack);
      final ans = _value(
        await repo.submitAnswer(
          AnswerInput(
            sessionId: sAnswer,
            itemId: 'a',
            rating: AnswerRating.recalled,
          ),
        ),
      );
      expect(ans.sessionFinished, isTrue);
      final ansSummary = _value(await repo.finishSession(sAnswer));
      expect(ansSummary.status, StudySessionStatus.completed);
      expect(ansSummary.finishedAt, t0);

      // 2) skipItem on last card
      repo = DriftStudyRepository(database, clock: () => t0);
      final sSkip = _value(
        await repo.startStudySession(StudyMode.roots, contentIds: ['b']),
      ).session!.id;
      repo = DriftStudyRepository(database, clock: () => rolledBack);
      final skipped = _value(await repo.skipItem(sSkip, 'b'));
      expect(skipped.sessionFinished, isTrue);
      expect(_value(await repo.finishSession(sSkip)).finishedAt, t0);

      // 3) abandonSession
      repo = DriftStudyRepository(database, clock: () => t0);
      final sAbandon = _value(
        await repo.startStudySession(StudyMode.roots, contentIds: ['a', 'b']),
      ).session!.id;
      repo = DriftStudyRepository(database, clock: () => rolledBack);
      final abandoned = _value(await repo.abandonSession(sAbandon));
      expect(abandoned.status, StudySessionStatus.abandoned);
      expect(abandoned.finishedAt, t0);
      expect(_value(await FindResumableSession(repo)()), isNull);
    });
  });

  group('InMemoryStudyRepository session recovery, stale cleanup & clock guard', () {
    final t0 = DateTime.utc(2026, 11, 1, 8);

    test('mirrors findResumableSession, abandonStaleSessions, and clock clamping', () async {
      var now = t0;
      final repo = InMemoryStudyRepository(
        InMemoryContentRepository(roots: [_memoryRoot('a'), _memoryRoot('b')]),
        clock: () => now,
      );
      final find = FindResumableSession(repo);
      final abandonStale = AbandonStaleSessions(repo);

      expect(_value(await find()), isNull);

      final s1 = _value(await repo.startStudySession(StudyMode.roots))
          .session!
          .id;
      now = t0.add(const Duration(hours: 2));
      final s2 = _value(await repo.startStudySession(StudyMode.roots))
          .session!
          .id;

      // s2 is latest until s1 receives an answer at t0+3h.
      expect(_value(await find())!.session.id, s2);
      now = t0.add(const Duration(hours: 3));
      _value(
        await repo.submitAnswer(
          AnswerInput(
            sessionId: s1,
            itemId: 'a',
            rating: AnswerRating.recalled,
          ),
        ),
      );
      final latest = _value(await find())!;
      expect(latest.session.id, s1);
      expect(latest.currentCard.itemId, 'b');
      expect(latest.completedCount, 1);

      // At t0+26h30m, s2 (last activity t0+2h) is stale (>24h), s1 (t0+3h) is not.
      now = t0.add(const Duration(hours: 26, minutes: 30));
      expect(_value(await abandonStale()), 1);
      expect(_value(await abandonStale()), 0);
      expect(_value(await find())!.session.id, s1);

      // Clock rollback when completing s1 clamps finishedAt to startedAt (t0).
      now = t0.subtract(const Duration(hours: 1));
      final done = _value(
        await repo.submitAnswer(
          AnswerInput(
            sessionId: s1,
            itemId: 'b',
            rating: AnswerRating.needsPractice,
          ),
        ),
      );
      expect(done.sessionFinished, isTrue);
      expect(_value(await repo.finishSession(s1)).finishedAt, t0);
      expect(_value(await find()), isNull);

      // Clock rollback on abandonSession also clamps finishedAt to startedAt.
      now = t0.add(const Duration(hours: 5));
      final s3 = _value(await repo.startStudySession(StudyMode.roots))
          .session!
          .id;
      now = t0;
      final summary = _value(await repo.abandonSession(s3));
      expect(summary.finishedAt, t0.add(const Duration(hours: 5)));
    });
  });
}

import 'dart:io';

import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/study/data/drift_study_repository.dart';
import 'package:etyra/features/study/domain/study_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_test_support.dart';

/// BE-02 characterization: documents what the CURRENT contract does with a
/// session that was left `active` when the app was killed. These tests pin the
/// facts the recovery proposal in `backend/SESSION_RECOVERY_PROPOSAL.md` builds
/// on; they deliberately do not add or assume any new public API.
void main() {
  late Directory directory;
  late File file;
  late AppDatabase database;
  final started = DateTime.utc(2026, 11, 1, 8);

  Future<void> addRoot(String id) => database.customStatement(
    'INSERT INTO roots (id, lemma, display_form, language, meaning, verification_status, source_refs, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, 0, 0)',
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
    allowIntentionalMultipleDatabases(); // reopening the file simulates restart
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

  Future<String> startSession(DriftStudyRepository repo) async {
    final result = await repo.startStudySession(StudyMode.roots);
    return (result as Success<StudySessionStart>).value.session!.id;
  }

  Future<int> count(String sql) async =>
      (await database.customSelect(sql).getSingle()).read<int>('n');

  test(
    'an unfinished session survives restart and can be continued by ID',
    () async {
      await addRoot('a');
      await addRoot('b');
      var repo = DriftStudyRepository(database, clock: () => started);
      final id = await startSession(repo);
      await repo.submitAnswer(
        AnswerInput(sessionId: id, itemId: 'a', rating: AnswerRating.recalled),
      );

      await restart();
      repo = DriftStudyRepository(database, clock: () => started);
      final resumed = await repo.submitAnswer(
        AnswerInput(
          sessionId: id,
          itemId: 'b',
          rating: AnswerRating.needsPractice,
        ),
      );
      expect(resumed, isA<Success<AnswerResult>>());
      expect((resumed as Success<AnswerResult>).value.sessionFinished, isTrue);
    },
  );

  test(
    'starting never closes earlier sessions, so orphans accumulate',
    () async {
      await addRoot('a');
      final repo = DriftStudyRepository(database, clock: () => started);
      for (var i = 0; i < 3; i++) {
        await startSession(repo);
      }
      await restart();
      expect(
        await count(
          "SELECT COUNT(*) AS n FROM study_sessions WHERE status = 'active'",
        ),
        3,
      );
    },
  );

  test(
    'abandoning an orphan after restart keeps its events and state',
    () async {
      await addRoot('a');
      await addRoot('b');
      var repo = DriftStudyRepository(database, clock: () => started);
      final id = await startSession(repo);
      await repo.submitAnswer(
        AnswerInput(sessionId: id, itemId: 'a', rating: AnswerRating.recalled),
      );
      await restart();
      repo = DriftStudyRepository(
        database,
        clock: () => started.add(const Duration(days: 3)),
      );
      final summary =
          (await repo.abandonSession(id) as Success<SessionSummary>).value;
      expect(summary.status, StudySessionStatus.abandoned);
      expect(summary.completedCount, 1);
      expect(await count('SELECT COUNT(*) AS n FROM study_logs'), 1);
      expect(await count('SELECT COUNT(*) AS n FROM learning_states'), 1);
    },
  );

  test('a clock before the session start fails closed with Storage', () async {
    await addRoot('a');
    var repo = DriftStudyRepository(database, clock: () => started);
    final id = await startSession(repo);
    await restart();
    repo = DriftStudyRepository(
      database,
      clock: () => started.subtract(const Duration(hours: 1)),
    );
    final result = await repo.submitAnswer(
      AnswerInput(sessionId: id, itemId: 'a', rating: AnswerRating.recalled),
    );
    expect((result as Failure<AnswerResult>).error.kind, FailureKind.storage);
    expect(await count('SELECT COUNT(*) AS n FROM study_logs'), 0);
  });
}

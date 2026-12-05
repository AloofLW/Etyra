import 'dart:io';

import 'package:drift/drift.dart'
    show GeneratedDatabase, MigrationStrategy, TableInfo, Variable;
import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/database/migrations/schema_migrations.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_test_support.dart';

/// Minimal Drift harness representing a real v1 database file on disk without
/// importing transitive packages.
final class _V1SeedDatabase extends GeneratedDatabase {
  _V1SeedDatabase(super.executor, {this.seedOnCreate = true});

  final bool seedOnCreate;

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      if (!seedOnCreate) return;
      for (final statement in _v1DdlStatements) {
        await customStatement(statement);
      }
      for (final insert in _v1SeedStatements) {
        await customStatement(insert);
      }
    },
    onUpgrade: (m, from, to) async {},
  );
}

const _v1DdlStatements = [
  'CREATE TABLE roots ('
      'id TEXT NOT NULL PRIMARY KEY, lemma TEXT NOT NULL, display_form TEXT NOT NULL, '
      'language TEXT NOT NULL, meaning TEXT NOT NULL, origin_note TEXT NULL, '
      'verification_status TEXT NOT NULL, source_refs TEXT NOT NULL, '
      'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)',
  'CREATE TABLE affixes ('
      'id TEXT NOT NULL PRIMARY KEY, form TEXT NOT NULL, kind TEXT NOT NULL, '
      'meaning TEXT NOT NULL, verification_status TEXT NOT NULL, source_refs TEXT NOT NULL)',
  'CREATE TABLE words ('
      'id TEXT NOT NULL PRIMARY KEY, word TEXT NOT NULL, normalized_word TEXT NOT NULL, '
      'part_of_speech TEXT NULL, definition TEXT NOT NULL, translation TEXT NULL, '
      'pronunciation_ref TEXT NULL, source_refs TEXT NOT NULL)',
  'CREATE TABLE word_components ('
      'word_id TEXT NOT NULL REFERENCES words (id), component_type TEXT NOT NULL, '
      'component_id TEXT NOT NULL, role TEXT NOT NULL, confidence REAL NULL, '
      'source_refs TEXT NOT NULL, '
      'PRIMARY KEY (word_id, component_type, component_id, role), '
      'CHECK (confidence IS NULL OR (confidence >= 0 AND confidence <= 1)))',
  'CREATE TABLE examples ('
      'id TEXT NOT NULL PRIMARY KEY, word_id TEXT NOT NULL REFERENCES words (id), '
      'sentence TEXT NOT NULL, translation TEXT NULL, source_refs TEXT NOT NULL)',
  'CREATE TABLE seed_imports ('
      'package_id TEXT NOT NULL, version INTEGER NOT NULL, payload_json TEXT NOT NULL, '
      'reviewed_by TEXT NOT NULL, review_reference TEXT NOT NULL, '
      'reviewed_at INTEGER NOT NULL, imported_at INTEGER NOT NULL, item_count INTEGER NOT NULL, '
      'PRIMARY KEY (package_id, version))',
  'CREATE TABLE learning_states ('
      'content_type TEXT NOT NULL, content_id TEXT NOT NULL, stage TEXT NOT NULL, '
      'last_studied_at INTEGER NULL, study_count INTEGER NOT NULL DEFAULT 0, '
      'due_at INTEGER NULL, fsrs_state_json TEXT NULL, fsrs_due_at INTEGER NULL, '
      'fsrs_version TEXT NULL, PRIMARY KEY (content_type, content_id), '
      'CHECK (study_count >= 0))',
  'CREATE TABLE study_sessions ('
      'id TEXT NOT NULL PRIMARY KEY, mode TEXT NOT NULL, status TEXT NOT NULL, '
      'started_at INTEGER NOT NULL, finished_at INTEGER NULL, item_count INTEGER NOT NULL, '
      'completed_count INTEGER NOT NULL DEFAULT 0, skipped_count INTEGER NOT NULL DEFAULT 0, '
      'CHECK (item_count > 0), CHECK (completed_count >= 0 AND skipped_count >= 0), '
      'CHECK (completed_count + skipped_count <= item_count), '
      'CHECK (finished_at IS NULL OR finished_at >= started_at))',
  'CREATE TABLE study_session_items ('
      'session_id TEXT NOT NULL REFERENCES study_sessions (id), item_id TEXT NOT NULL, '
      'content_type TEXT NOT NULL, prompt TEXT NOT NULL, answer TEXT NOT NULL, '
      'hints_json TEXT NOT NULL, position INTEGER NOT NULL, '
      'PRIMARY KEY (session_id, item_id), UNIQUE (session_id, position), CHECK (position > 0))',
  'CREATE TABLE study_logs ('
      'id TEXT NOT NULL PRIMARY KEY, session_id TEXT NOT NULL REFERENCES study_sessions (id), '
      'content_type TEXT NOT NULL, content_id TEXT NOT NULL, outcome TEXT NOT NULL, '
      'answered_at INTEGER NOT NULL, response_ms INTEGER NULL, '
      'UNIQUE (session_id, content_id), '
      'CHECK (response_ms IS NULL OR response_ms >= 0), '
      'FOREIGN KEY (session_id, content_id) REFERENCES study_session_items (session_id, item_id))',
];

const _v1SeedStatements = [
  "INSERT INTO roots VALUES ('root-act', 'act', 'act', 'la', 'to do', 'Latin agere', 'verified', '[]', 1000, 1000)",
  "INSERT INTO words VALUES ('word-action', 'action', 'action', 'n.', 'the process of doing', '行动', NULL, '[]')",
  "INSERT INTO word_components VALUES ('word-action', 'root', 'root-act', 'root', 0.95, '[]')",
  "INSERT INTO examples VALUES ('ex-1', 'word-action', 'Take action now.', '立即行动。', '[]')",
  "INSERT INTO seed_imports VALUES ('pilot-v1', 1, '{}', 'LovMus', 'REF-1', 1000, 1000, 4)",
  "INSERT INTO learning_states (content_type, content_id, stage, last_studied_at, study_count) "
      "VALUES ('root', 'root-act', 'learned', 1700000000000, 3), "
      "('word', 'word-action', 'learning', 1700000005000, 1)",
  "INSERT INTO study_sessions VALUES ('sess-1', 'roots', 'completed', 1700000000000, 1700000010000, 1, 1, 0)",
  "INSERT INTO study_session_items VALUES ('sess-1', 'root-act', 'root', 'act', 'to do', '[]', 1)",
  "INSERT INTO study_logs VALUES ('log-1', 'sess-1', 'root', 'root-act', 'recalled', 1700000000000, 850)",
];

Future<void> _createAuthenticV1Database(File file) async {
  final v1 = _V1SeedDatabase(NativeDatabase(file));
  try {
    final ver = await v1.customSelect('PRAGMA user_version').getSingle();
    expect(ver.read<int>('user_version'), 1);
  } finally {
    await v1.close();
  }
}

void main() {
  test(
    'empty database creates all 13 v2 tables, indexes, and foreign keys',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final tables = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((r) => r.read<String>('name'))
          .get();
      expect(
        tables,
        containsAll([
          'roots',
          'affixes',
          'words',
          'word_components',
          'examples',
          'seed_imports',
          'learning_states',
          'study_sessions',
          'study_session_items',
          'study_logs',
          'review_logs',
          'fsrs_parameter_profiles',
          'study_preferences',
        ]),
      );

      final indexes = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .map((r) => r.read<String>('name'))
          .get();
      expect(
        indexes,
        containsAll([
          'idx_words_normalized_id',
          'idx_word_components_target',
          'idx_learning_states_due',
          'idx_review_logs_content_time',
          'idx_review_logs_learning_day',
          'idx_review_logs_session',
        ]),
      );

      final fk = await db.customSelect('PRAGMA foreign_keys').getSingle();
      expect(fk.read<int>('foreign_keys'), 1);

      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), currentSchemaVersion);
      expect(currentSchemaVersion, 2);
    },
  );

  test(
    'real v1 file database upgrades losslessly to v2 and reopens idempotently',
    () async {
      allowIntentionalMultipleDatabases();
      final dir = await Directory.systemTemp.createTemp('etyra_mig_v2_');
      final file = File('${dir.path}/etyra.sqlite');
      await _createAuthenticV1Database(file);

      AppDatabase? db;
      try {
        db = AppDatabase(NativeDatabase(file));

        final version = await db
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(version.read<int>('user_version'), 2);

        final tables = await db
            .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
            .map((r) => r.read<String>('name'))
            .get();
        expect(
          tables,
          containsAll([
            'roots',
            'words',
            'word_components',
            'examples',
            'seed_imports',
            'learning_states',
            'study_logs',
            'review_logs',
            'fsrs_parameter_profiles',
            'study_preferences',
          ]),
        );

        // v1 content & study_logs preserved untouched.
        final rootRow = await db
            .customSelect("SELECT * FROM roots WHERE id = 'root-act'")
            .getSingle();
        expect(rootRow.read<String>('meaning'), 'to do');
        final logRow = await db
            .customSelect("SELECT * FROM study_logs WHERE id = 'log-1'")
            .getSingle();
        expect(logRow.read<String>('outcome'), 'recalled');
        expect(logRow.read<int>('response_ms'), 850);

        // v1 learning_states preserved with NO fabricated FSRS values.
        final lsRoot = await db
            .customSelect(
              "SELECT * FROM learning_states WHERE content_type = 'root' AND content_id = 'root-act'",
            )
            .getSingle();
        expect(lsRoot.read<String>('stage'), 'learned');
        expect(lsRoot.read<int>('study_count'), 3);
        expect(lsRoot.read<int>('last_studied_at'), 1700000000000);
        expect(lsRoot.readNullable<String>('scheduler_engine'), isNull);
        expect(lsRoot.readNullable<String>('fsrs_version'), isNull);
        expect(lsRoot.readNullable<String>('fsrs_state'), isNull);
        expect(lsRoot.readNullable<double>('stability'), isNull);
        expect(lsRoot.readNullable<double>('difficulty'), isNull);
        expect(lsRoot.readNullable<int>('due_at'), isNull);
        expect(lsRoot.read<int>('reps'), 0);
        expect(lsRoot.read<int>('lapses'), 0);
        expect(lsRoot.read<int>('is_leech'), 0);

        // Close and reopen: idempotent with user_version == 2.
        await db.close();
        db = AppDatabase(NativeDatabase(file));
        final versionAfterReopen = await db
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(versionAfterReopen.read<int>('user_version'), 2);
        final countAfterReopen = await db
            .customSelect('SELECT COUNT(*) AS n FROM learning_states')
            .getSingle();
        expect(countAfterReopen.read<int>('n'), 2);
      } finally {
        await db?.close();
        await dir.delete(recursive: true);
      }
    },
  );

  test('migration failure rolls back cleanly without changing user_version or v1 columns', () async {
    allowIntentionalMultipleDatabases();
    final dir = await Directory.systemTemp.createTemp('etyra_mig_fail_');
    final file = File('${dir.path}/etyra.sqlite');
    await _createAuthenticV1Database(file);

    // Pre-create `review_logs` on the v1 file so migrator.createTable fails
    // midway AFTER learning_states ALTER TABLE statements ran.
    final sabotage = _V1SeedDatabase(NativeDatabase(file), seedOnCreate: false);
    try {
      await sabotage.customStatement(
        'CREATE TABLE review_logs (id TEXT PRIMARY KEY)',
      );
    } finally {
      await sabotage.close();
    }

    final db = AppDatabase(NativeDatabase(file));
    try {
      await expectLater(
        () => db.customSelect('SELECT COUNT(*) FROM roots').getSingle(),
        throwsA(anything),
      );
    } finally {
      await db.close();
    }

    // Inspect raw file at v1: transaction must have rolled back completely.
    final inspect = _V1SeedDatabase(NativeDatabase(file), seedOnCreate: false);
    try {
      final version = await inspect
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 1);

      final cols = await inspect
          .customSelect('PRAGMA table_info(learning_states)')
          .map((r) => r.read<String>('name'))
          .get();
      expect(cols, isNot(contains('scheduler_engine')));
      expect(cols, isNot(contains('is_leech')));

      final v1Rows = await inspect
          .customSelect('SELECT COUNT(*) AS n FROM learning_states')
          .getSingle();
      expect(v1Rows.read<int>('n'), 2);
    } finally {
      await inspect.close();
      await dir.delete(recursive: true);
    }
  });

  test('unknown persisted scheduler_version/engine/fsrs_state fails closed without overwriting', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.customStatement(
      "INSERT INTO roots VALUES ('r1', 'act', 'act', 'la', 'do', NULL, 'verified', '[]', 0, 0)",
    );
    await db.customStatement(
      "INSERT INTO learning_states ("
      "content_type, content_id, stage, study_count, scheduler_engine, fsrs_version, fsrs_state, stability, difficulty"
      ") VALUES ('root', 'r1', 'learned', 5, 'future-engine', 'fsrs-99', 'review', 12.5, 4.2)",
    );

    final repo = DriftReviewRepository(db);

    final stateResult = await repo.getCardState(ContentType.root, 'r1');
    expect(stateResult, isA<Failure<FsrsCardState>>());
    expect(
      (stateResult as Failure<FsrsCardState>).error.kind,
      FailureKind.unsupported,
    );

    final submitResult = await repo.submitReview(
      ReviewSubmissionInput(
        contentType: ContentType.root,
        contentId: 'r1',
        rating: FsrsRating.good,
      ),
    );
    expect(submitResult, isA<Failure<ReviewSubmissionResult>>());
    expect(
      (submitResult as Failure<ReviewSubmissionResult>).error.kind,
      FailureKind.unsupported,
    );

    final planResult = await repo.buildDailyStudyPlan();
    expect(planResult, isA<Failure<DailyStudyPlan>>());
    expect(
      (planResult as Failure<DailyStudyPlan>).error.kind,
      FailureKind.unsupported,
    );

    // Persisted disk row must be untouched and review_logs must remain empty.
    final row = await db
        .customSelect(
          'SELECT scheduler_engine, fsrs_version, stability, study_count '
          'FROM learning_states WHERE content_id = ?',
          variables: [Variable<String>('r1')],
        )
        .getSingle();
    expect(row.read<String>('scheduler_engine'), 'future-engine');
    expect(row.read<String>('fsrs_version'), 'fsrs-99');
    expect(row.read<double>('stability'), 12.5);
    expect(row.read<int>('study_count'), 5);

    final logCount = await db
        .customSelect('SELECT COUNT(*) AS n FROM review_logs')
        .getSingle();
    expect(logCount.read<int>('n'), 0);
  });
}

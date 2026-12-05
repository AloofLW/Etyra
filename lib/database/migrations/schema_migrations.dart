import 'package:drift/drift.dart';

import '../app_database.dart';

const currentSchemaVersion = 2;

/// Explicit, verified incremental migrations. Unknown upgrade or downgrade
/// paths fail closed without modifying user data.
MigrationStrategy schemaMigrations(AppDatabase database) => MigrationStrategy(
  onCreate: (migrator) async {
    await migrator.createAll();
    await _createV2Indexes(database);
  },
  onUpgrade: (migrator, from, to) async {
    if (from == 1 && to == 2) {
      await _migrateV1ToV2(database, migrator);
      return;
    }
    throw UnsupportedError('No verified migration from $from to $to');
  },
  beforeOpen: (details) async {
    await database.customStatement('PRAGMA foreign_keys = ON');
  },
);

Future<void> _migrateV1ToV2(
  AppDatabase database,
  Migrator migrator,
) => database.transaction(() async {
  // Content tables (6) and v1 study_logs are untouched.
  // Incrementally extend learning_states without rewriting existing v1 rows.
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.schedulerEngine,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.paramsProfileId,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.fsrsState,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.stability,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.difficulty,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.reps,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.lapses,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.scheduledDays,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.consecutiveLapses,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.consecutiveGoodAfterLeech,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.isLeech,
  );
  await migrator.addColumn(
    database.learningStates,
    database.learningStates.buriedUntilDay,
  );

  // Create v2 user memory & preferences tables.
  await migrator.createTable(database.reviewLogs);
  await migrator.createTable(database.fsrsParameterProfiles);
  await migrator.createTable(database.studyPreferencesTable);

  await _createV2Indexes(database);
});

Future<void> _createV2Indexes(GeneratedDatabase database) async {
  await database.customStatement(
    'CREATE INDEX IF NOT EXISTS idx_words_normalized_id '
    'ON words (normalized_word, id)',
  );
  await database.customStatement(
    'CREATE INDEX IF NOT EXISTS idx_word_components_target '
    'ON word_components (component_type, component_id, word_id)',
  );
  await database.customStatement(
    'CREATE INDEX IF NOT EXISTS idx_learning_states_due '
    'ON learning_states (due_at, content_type)',
  );
  await database.customStatement(
    'CREATE INDEX IF NOT EXISTS idx_review_logs_content_time '
    'ON review_logs (content_type, content_id, reviewed_at)',
  );
  await database.customStatement(
    'CREATE INDEX IF NOT EXISTS idx_review_logs_learning_day '
    'ON review_logs (learning_day)',
  );
  await database.customStatement(
    'CREATE INDEX IF NOT EXISTS idx_review_logs_session '
    'ON review_logs (session_id)',
  );
}

import 'package:drift/drift.dart';

import 'study_tables.dart';

/// Append-only, immutable v0.2 FSRS review event log.
/// Distinct from v0.1 `study_logs` (retained for historical audit).
@DataClassName('ReviewLogRow')
class ReviewLogs extends Table {
  TextColumn get id => text()();
  TextColumn get sessionId =>
      text().nullable().references(StudySessions, #id)();
  TextColumn get contentType => text()();
  TextColumn get contentId => text()();
  TextColumn get rating => text()();
  BoolColumn get usedHint => boolean().withDefault(const Constant(false))();
  IntColumn get responseMs => integer().nullable()();
  IntColumn get reviewedAt => integer()();
  TextColumn get learningDay => text()();
  IntColumn get elapsedDays => integer()();
  IntColumn get scheduledDays => integer()();
  TextColumn get schedulerEngine => text()();
  TextColumn get schedulerVersion => text()();
  TextColumn get paramsProfileId => text()();
  TextColumn get stateBeforeJson => text()();
  TextColumn get stateAfterJson => text()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'CHECK (response_ms IS NULL OR response_ms >= 0)',
    'CHECK (elapsed_days >= 0)',
    'CHECK (scheduled_days >= 0)',
  ];
}

/// Versioned FSRS parameter profiles (official defaults and future local
/// offline optimizer outputs).
@DataClassName('FsrsParameterProfileRow')
class FsrsParameterProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get engineName => text()();
  TextColumn get engineVersion => text()();
  TextColumn get paramsVersion => text()();
  TextColumn get weightsJson => text()();
  RealColumn get desiredRetention => real()();
  IntColumn get sampleCount => integer().withDefault(const Constant(0))();
  TextColumn get evalMetricJson => text().nullable()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'CHECK (desired_retention > 0 AND desired_retention < 1)',
    'CHECK (sample_count >= 0)',
  ];
}

/// Allowlisted local study preferences (daily budgets, desired retention,
/// rating mode, sibling burying, learning day boundary).
@DataClassName('StudyPreferenceRow')
class StudyPreferencesTable extends Table {
  @override
  String get tableName => 'study_preferences';

  TextColumn get key => text()();
  TextColumn get value => text()();
  TextColumn get valueType => text()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {key};
}

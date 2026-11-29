import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/study/domain/study_models.dart';
import 'package:etyra/features/study/domain/study_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens an isolated in-memory [AppDatabase] for a single widget test case.
///
/// Drift emits a process-wide debug warning whenever multiple `AppDatabase`
/// instances are constructed in the same isolate. Each widget test intentionally
/// opens its own fresh `NativeDatabase.memory()` to isolate state; this helper
/// temporarily suppresses the diagnostic and restores the previous flag plus
/// closes the database in `addTearDown`.
AppDatabase openWidgetTestMemoryDatabase() {
  final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final database = AppDatabase(NativeDatabase.memory());
  addTearDown(() async {
    await database.close();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous;
  });
  return database;
}

/// Lightweight in-memory stub so catalog widget tests that only stub root/word
/// repositories never accidentally open the real `AppDatabase` via
/// `getLearningStateProvider`.
final class FakeLearningStateRepository implements LearningStateRepository {
  const FakeLearningStateRepository();

  @override
  Future<Result<LearningState>> getState(
    ContentType contentType,
    String contentId,
  ) async => Success(
    LearningState(
      contentId: contentId,
      contentType: contentType,
      stage: LearningStage.newItem,
      studyCount: 0,
    ),
  );
}

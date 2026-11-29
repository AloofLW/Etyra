import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

/// Drift warns whenever a second `AppDatabase` is constructed in one isolate,
/// because two instances on one executor can race. The tests that call this
/// helper do so on purpose: they close and reopen the same SQLite *file* (to
/// prove data survives a restart) or open a second connection (to prove the
/// write lock yields a Conflict). Every other test must use exactly one
/// in-memory or temporary-file database per test and close it in tearDown.
///
/// The option is process-wide, so it is restored after the calling test. It is
/// a debug-only diagnostic switch; production code never touches it, and the
/// app opens a single database through `appDatabaseProvider`.
void allowIntentionalMultipleDatabases() {
  final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  addTearDown(
    () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous,
  );
}

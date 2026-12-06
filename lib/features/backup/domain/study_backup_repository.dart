import '../../shared/domain/result.dart';
import 'study_backup_models.dart';

/// Pure domain repository for offline study progress export, read-only
/// inspection, and atomic merge-only restore (`etyra-study-backup` v1).
abstract interface class StudyBackupRepository {
  Future<Result<StudyBackupExportResult>> exportBackup();

  Future<Result<StudyBackupInspection>> inspectBackup(String json);

  Future<Result<StudyBackupImportReceipt>> importBackup(String json);
}

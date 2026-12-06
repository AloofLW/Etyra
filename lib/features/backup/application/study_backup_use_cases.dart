import '../../shared/domain/result.dart';
import '../domain/study_backup_models.dart';
import '../domain/study_backup_repository.dart';

final class ExportStudyBackup {
  const ExportStudyBackup(this.repository);
  final StudyBackupRepository repository;

  Future<Result<StudyBackupExportResult>> call() => repository.exportBackup();
}

final class InspectStudyBackup {
  const InspectStudyBackup(this.repository);
  final StudyBackupRepository repository;

  Future<Result<StudyBackupInspection>> call(String json) =>
      repository.inspectBackup(json);
}

final class ImportStudyBackup {
  const ImportStudyBackup(this.repository);
  final StudyBackupRepository repository;

  Future<Result<StudyBackupImportReceipt>> call(String json) =>
      repository.importBackup(json);
}

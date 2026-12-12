import '../../shared/domain/result.dart';
import '../domain/content_package_models.dart';
import '../domain/content_package_repository.dart';

final class ListInstalledContentPackages {
  const ListInstalledContentPackages(this.repository);

  final ContentPackageRepository repository;

  Future<Result<List<InstalledContentPackage>>> call() =>
      repository.listInstalledPackages();
}

final class InspectContentPackage {
  const InspectContentPackage(this.repository);

  final ContentPackageRepository repository;

  Future<Result<ContentPackageInspection>> call(String rawJson) =>
      repository.inspectPackageJson(rawJson);
}

final class ImportContentPackage {
  const ImportContentPackage(this.repository);

  final ContentPackageRepository repository;

  Future<Result<ContentPackageImportReceipt>> call(String rawJson) =>
      repository.importPackageJson(rawJson);
}

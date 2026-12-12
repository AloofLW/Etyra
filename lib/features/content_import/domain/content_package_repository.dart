import '../../shared/domain/result.dart';
import 'content_package_models.dart';

/// Pure-Dart domain boundary for installed content package listing, read-only
/// diff/conflict inspection, and single-transaction additive import (ET-10C).
abstract interface class ContentPackageRepository {
  /// Lists all installed content packages ordered by
  /// `imported_at DESC, package_id ASC, version DESC`.
  Future<Result<List<InstalledContentPackage>>> listInstalledPackages();

  /// Strictly read-only inspection: parses, enforces all review/license/schema
  /// gates, computes canonical SHA-256, and diffs every table against the local
  /// database. Never writes to any table.
  Future<Result<ContentPackageInspection>> inspectPackageJson(String rawJson);

  /// Single-transaction atomic import: re-verifies all gates and conflicts,
  /// inserts only new content rows + `seed_imports` receipt, rolls back on any
  /// failure, and never touches any user learning table.
  Future<Result<ContentPackageImportReceipt>> importPackageJson(String rawJson);
}

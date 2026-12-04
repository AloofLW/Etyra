import 'package:flutter/services.dart';

import '../../database/app_database.dart';
import '../../features/content_import/data/seed_importer.dart';
import '../../features/content_import/data/seed_package.dart';
import '../../features/content_import/data/seed_package_loader.dart';
import '../../features/shared/domain/result.dart';

/// Bundled v0.1 Pilot Batch 1 seed asset (human-approved by LovMus).
const bundledPilotSeedAssetPath = 'assets/seed/etyra_v0_1_pilot_batch1.json';

/// Loads and idempotently imports the bundled approved seed package into
/// [database]. Never overwrites existing content or user learning progress.
Future<Result<SeedImportReceipt>> ensureBundledPilotSeedImported(
  AppDatabase database, {
  AssetBundle? bundle,
  String assetPath = bundledPilotSeedAssetPath,
}) async {
  final String rawJson;
  try {
    rawJson = await (bundle ?? rootBundle).loadString(assetPath);
  } catch (_) {
    return const Failure(
      DomainFailure(FailureKind.storage, 'seed.bundled_asset_read_failed'),
    );
  }
  const loader = SeedPackageLoader();
  final loaded = loader.load(rawJson);
  switch (loaded) {
    case Failure(:final error):
      return Failure(error);
    case Success(:final value):
      return SeedImporter(database).importPackage(value);
  }
}

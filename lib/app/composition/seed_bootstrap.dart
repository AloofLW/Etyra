import 'package:flutter/services.dart';

import '../../database/app_database.dart';
import '../../features/content_import/data/seed_importer.dart';
import '../../features/content_import/data/seed_package.dart';
import '../../features/content_import/data/seed_package_loader.dart';
import '../../features/shared/domain/result.dart';

/// Bundled v0.1 Pilot Batch 1 seed asset (5 roots + 73 words, approved by LovMus).
const bundledPilotSeedAssetPath = 'assets/seed/etyra_v0_1_pilot_batch1.json';

/// Bundled v0.1 Core Batch 2 seed asset (45 roots + 373 words, approved by LovMus).
const bundledCoreBatch2SeedAssetPath =
    'assets/seed/etyra_v0_1_core_batch2.json';

/// Ordered list of bundled approved v0.1 seed packages (total: 50 roots, 446 words).
const bundledV01SeedAssetPaths = <String>[
  bundledPilotSeedAssetPath,
  bundledCoreBatch2SeedAssetPath,
];

/// Loads and idempotently imports a single bundled approved seed package into
/// [database]. Never overwrites existing content or user learning progress.
Future<Result<SeedImportReceipt>> ensureBundledSeedAssetImported(
  AppDatabase database, {
  required String assetPath,
  AssetBundle? bundle,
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

/// Loads and idempotently imports all bundled approved v0.1 seed packages
/// (Pilot Batch 1 + Core Batch 2 = 50 Latin roots + 446 words) into [database].
/// Never overwrites existing content or user learning progress.
Future<Result<List<SeedImportReceipt>>> ensureBundledV01SeedsImported(
  AppDatabase database, {
  AssetBundle? bundle,
  List<String> assetPaths = bundledV01SeedAssetPaths,
}) async {
  final receipts = <SeedImportReceipt>[];
  for (final path in assetPaths) {
    final result = await ensureBundledSeedAssetImported(
      database,
      assetPath: path,
      bundle: bundle,
    );
    switch (result) {
      case Failure(:final error):
        return Failure(error);
      case Success(:final value):
        receipts.add(value);
    }
  }
  return Success(receipts);
}

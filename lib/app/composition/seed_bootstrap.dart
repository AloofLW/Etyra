import 'package:drift/drift.dart' show Variable;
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

/// Bundled ET-10D Batch 3 seed asset (+59 roots + 365 words, approved by LovMus).
const bundledRootsBatch3SeedAssetPath =
    'assets/seed/etyra_v0_3_roots_batch3.json';

/// Bundled ET-10D Batch 4 seed asset (+4,284 open-license words, approved by LovMus).
const bundledWordsBatch4SeedAssetPath =
    'assets/seed/etyra_v0_3_words_batch4.json';

/// Bundled ET-10D Batch 5 seed asset (+292 clean open-license gap words, approved by LovMus).
const bundledWordsBatch5SeedAssetPath =
    'assets/seed/etyra_v0_3_words_batch5.json';

/// Bundled ET-14 Batch 6 seed asset (+50 verified open-license affixes + 413 word-affix links, approved by LovMus).
const bundledAffixesBatch6SeedAssetPath =
    'assets/seed/etyra_v0_5_affixes_batch6.json';

/// Ordered list of bundled approved v0.1 seed packages (total: 50 roots, 446 words).
const bundledV01SeedAssetPaths = <String>[
  bundledPilotSeedAssetPath,
  bundledCoreBatch2SeedAssetPath,
];

/// Full ordered list of all approved bundled seed packages (total: 109 roots, 50 affixes, 5,387 words).
const bundledAllSeedAssetPaths = <String>[
  bundledPilotSeedAssetPath,
  bundledCoreBatch2SeedAssetPath,
  bundledRootsBatch3SeedAssetPath,
  bundledWordsBatch4SeedAssetPath,
  bundledWordsBatch5SeedAssetPath,
  bundledAffixesBatch6SeedAssetPath,
];

/// Immutable `(packageId, version)` manifest for bundled app assets so repeat
/// cold launches can skip decoding multi-megabyte JSON files when the exact
/// bundled package version is already recorded in `seed_imports`.
const _bundledSeedManifest = <String, ({String packageId, int version})>{
  bundledPilotSeedAssetPath: (packageId: 'etyra-v0.1-pilot-batch1', version: 1),
  bundledCoreBatch2SeedAssetPath: (
    packageId: 'etyra-v0.1-core-batch2',
    version: 1,
  ),
  bundledRootsBatch3SeedAssetPath: (
    packageId: 'etyra-v0.3-roots-batch3',
    version: 1,
  ),
  bundledWordsBatch4SeedAssetPath: (
    packageId: 'etyra-v0.3-words-batch4',
    version: 1,
  ),
  bundledWordsBatch5SeedAssetPath: (
    packageId: 'etyra-v0.3-words-batch5',
    version: 1,
  ),
  bundledAffixesBatch6SeedAssetPath: (
    packageId: 'etyra-v0.5-affixes-batch6',
    version: 1,
  ),
};

/// Loads and idempotently imports a single bundled approved seed package into
/// [database]. Never overwrites existing content or user learning progress.
Future<Result<SeedImportReceipt>> ensureBundledSeedAssetImported(
  AppDatabase database, {
  required String assetPath,
  AssetBundle? bundle,
}) async {
  // Fast-path only for immutable app-bundled assets (never bypass when a
  // custom test AssetBundle is injected).
  final manifestEntry = bundle == null ? _bundledSeedManifest[assetPath] : null;
  if (manifestEntry != null) {
    try {
      final rows = await database
          .customSelect(
            'SELECT item_count FROM seed_imports '
            'WHERE package_id = ? AND version = ? LIMIT 1',
            variables: [
              Variable<String>(manifestEntry.packageId),
              Variable<int>(manifestEntry.version),
            ],
          )
          .get();
      if (rows.isNotEmpty) {
        return Success(
          SeedImportReceipt(
            packageId: manifestEntry.packageId,
            version: manifestEntry.version,
            itemCount: rows.single.read<int>('item_count'),
            alreadyImported: true,
          ),
        );
      }
    } catch (_) {
      // Fall through to full loader + importer path on any query error.
    }
  }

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

/// Loads and idempotently imports all bundled approved seed packages
/// (Pilot + Batch 2 + Batch 3 + Batch 4 + Batch 5 = 109 roots + 5,387 words,
/// 26/26 A-Z coverage) into [database]. Never overwrites existing content or
/// user learning progress.
Future<Result<List<SeedImportReceipt>>> ensureBundledV01SeedsImported(
  AppDatabase database, {
  AssetBundle? bundle,
  List<String> assetPaths = bundledAllSeedAssetPaths,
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

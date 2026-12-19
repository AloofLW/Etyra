import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/backup/application/study_backup_use_cases.dart';
import 'package:etyra/features/backup/data/drift_study_backup_repository.dart';
import 'package:etyra/features/content_import/application/content_package_use_cases.dart';
import 'package:etyra/features/content_import/data/drift_content_package_repository.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package_loader.dart';
import 'package:etyra/features/review/application/get_review_stats.dart';
import 'package:etyra/features/review/application/review_use_cases.dart';
import 'package:etyra/features/review/data/dart_fsrs_engine_adapter.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/review/data/drift_review_stats_repository.dart';
import 'package:etyra/features/review/data/drift_study_preferences_repository.dart';
import 'package:etyra/features/review/data/ffi_local_fsrs_optimizer_adapter.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/roots/application/affix_queries.dart';
import 'package:etyra/features/shared/application/get_catalog_overview.dart';
import 'package:etyra/features/shared/data/drift_content_repository.dart';
import 'package:etyra/features/shared/domain/catalog_overview.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/words/application/word_queries.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_test_support.dart';

T _value<T>(Result<T> result) => switch (result) {
  Success(:final value) => value,
  Failure(:final error) => fail(
    'Expected Success<$T>, got Failure(${error.kind}, ${error.messageKey})',
  ),
};

const _bundledSeedAssets = <String>[
  'assets/seed/etyra_v0_1_pilot_batch1.json',
  'assets/seed/etyra_v0_1_core_batch2.json',
  'assets/seed/etyra_v0_3_roots_batch3.json',
  'assets/seed/etyra_v0_3_words_batch4.json',
  'assets/seed/etyra_v0_3_words_batch5.json',
  'assets/seed/etyra_v0_5_affixes_batch6.json',
];

void main() {
  test('v1.0 release readiness: real 6-pack seed integrity, full learning loop, backup round-trip, and FFI parity', () async {
    allowIntentionalMultipleDatabases();
    final tempDir = await Directory.systemTemp.createTemp('etyra_v1_audit_');
    final dbFile = File('${tempDir.path}/etyra_v1_real.sqlite');
    final restoreDbFile = File('${tempDir.path}/etyra_v1_restore.sqlite');
    final db = AppDatabase(NativeDatabase(dbFile));
    final restoreDb = AppDatabase(NativeDatabase(restoreDbFile));
    try {
      const loader = SeedPackageLoader();
      var now = DateTime.utc(2026, 12, 19, 10, 0);
      final importer = SeedImporter(db, clock: () => now);

      // 1. Validate & import all 6 real bundled seed packages into file SQLite.
      var totalJsonBytes = 0;
      var totalParseMs = 0;
      var totalColdImportMs = 0;
      var totalIdempotentMs = 0;
      final perPackStats = <String>[];
      final loadedPackages = [];

      for (final assetPath in _bundledSeedAssets) {
        final file = File(assetPath);
        expect(
          file.existsSync(),
          isTrue,
          reason: 'Missing bundled seed asset: $assetPath',
        );
        final rawJson = file.readAsStringSync();
        final byteLen = utf8.encode(rawJson).length;
        totalJsonBytes += byteLen;

        final swParse = Stopwatch()..start();
        final inspection = loader.inspect(rawJson);
        swParse.stop();
        expect(
          inspection.isValid,
          isTrue,
          reason: '$assetPath failed SeedPackageLoader: ${inspection.issues}',
        );
        expect(inspection.issues, isEmpty);
        final pkg = inspection.package!;
        loadedPackages.add(pkg);
        totalParseMs += swParse.elapsedMilliseconds;

        final swImport = Stopwatch()..start();
        final receipt = _value(await importer.importPackage(pkg));
        swImport.stop();
        expect(receipt.alreadyImported, isFalse);
        totalColdImportMs += swImport.elapsedMilliseconds;

        final swRepeat = Stopwatch()..start();
        final repeatReceipt = _value(await importer.importPackage(pkg));
        swRepeat.stop();
        expect(repeatReceipt.alreadyImported, isTrue);
        totalIdempotentMs += swRepeat.elapsedMilliseconds;

        perPackStats.add(
          '${pkg.packageId}(bytes=$byteLen,parseMs=${swParse.elapsedMilliseconds},'
          'importMs=${swImport.elapsedMilliseconds},repeatMs=${swRepeat.elapsedMilliseconds},'
          'items=${receipt.itemCount})',
        );
      }

      final dbBytes = await dbFile.length();

      // 2. Exact catalog totals, 26/26 A-Z coverage, and installed package list.
      final contentRepo = DriftContentRepository(db);
      final overview = _value(await GetCatalogOverview(contentRepo)());
      expect(
        overview,
        const CatalogOverview(rootCount: 109, wordCount: 5387, affixCount: 50),
      );

      final initials = _value(await ListWordInitialLetters(contentRepo)());
      expect(initials.length, 26);
      expect(initials.first, 'A');
      expect(initials.last, 'Z');

      final installedPackages = _value(
        await ListInstalledContentPackages(DriftContentPackageRepository(db))(),
      );
      expect(installedPackages.length, 6);
      expect(installedPackages.map((p) => p.packageId).toSet(), {
        'etyra-v0.1-pilot-batch1',
        'etyra-v0.1-core-batch2',
        'etyra-v0.3-roots-batch3',
        'etyra-v0.3-words-batch4',
        'etyra-v0.3-words-batch5',
        'etyra-v0.5-affixes-batch6',
      });

      // 3. SQLite referential integrity & content audit boundaries (zero defects).
      Future<int> scalar(String sql) async =>
          (await db.customSelect(sql).getSingle()).read<int>('n');

      expect(
        await scalar(
          'SELECT COUNT(*) AS n FROM word_components '
          'WHERE word_id NOT IN (SELECT id FROM words)',
        ),
        0,
        reason: 'dangling word_components.word_id',
      );
      expect(
        await scalar(
          "SELECT COUNT(*) AS n FROM word_components "
          "WHERE component_type = 'root' "
          'AND component_id NOT IN (SELECT id FROM roots)',
        ),
        0,
        reason: 'dangling word_components root target',
      );
      expect(
        await scalar(
          "SELECT COUNT(*) AS n FROM word_components "
          "WHERE component_type = 'affix' "
          'AND component_id NOT IN (SELECT id FROM affixes)',
        ),
        0,
        reason: 'dangling word_components affix target',
      );
      expect(
        await scalar(
          "SELECT COUNT(*) AS n FROM roots "
          "WHERE verification_status != 'verified' "
          "OR trim(source_refs) IN ('', '[]')",
        ),
        0,
        reason: 'unverified or unsourced roots',
      );
      expect(
        await scalar(
          "SELECT COUNT(*) AS n FROM affixes "
          "WHERE verification_status != 'verified' "
          "OR trim(source_refs) IN ('', '[]')",
        ),
        0,
        reason: 'unverified or unsourced affixes',
      );
      expect(
        await scalar(
          'SELECT COUNT(*) AS n FROM words '
          "WHERE trim(definition) = '' "
          "OR translation IS NULL OR trim(translation) = '' "
          "OR trim(source_refs) IN ('', '[]')",
        ),
        0,
        reason: 'blank definition/translation/source_refs in words',
      );
      final componentCount = await scalar(
        'SELECT COUNT(*) AS n FROM word_components',
      );
      expect(componentCount, greaterThan(0));

      // 4. End-to-end learning loop on the real 5,387-word DB.
      final linkedSample = await db
          .customSelect(
            'SELECT w.id AS word_id, w.definition AS word_def, '
            'w.translation AS word_zh, r.id AS root_id, '
            'r.meaning AS root_meaning, a.id AS affix_id '
            'FROM words w '
            "INNER JOIN word_components wcr ON wcr.word_id = w.id AND wcr.component_type = 'root' "
            'INNER JOIN roots r ON r.id = wcr.component_id '
            "INNER JOIN word_components wca ON wca.word_id = w.id AND wca.component_type = 'affix' "
            'INNER JOIN affixes a ON a.id = wca.component_id '
            'ORDER BY w.id ASC LIMIT 1',
          )
          .getSingle();
      final sampleWordId = linkedSample.read<String>('word_id');
      final sampleWordDef = linkedSample.read<String>('word_def');
      final sampleWordZh = linkedSample.read<String>('word_zh');
      final sampleRootId = linkedSample.read<String>('root_id');
      final sampleRootMeaning = linkedSample.read<String>('root_meaning');
      final sampleAffixId = linkedSample.read<String>('affix_id');

      final reviewRepo = DriftReviewRepository(db, clock: () => now);
      final swDailyPlan = Stopwatch()..start();
      final dailyPlan = _value(
        await GetDailyStudyPlan(reviewRepo)(
          asOfUtc: now,
          localUtcOffset: const Duration(hours: 8),
        ),
      );
      swDailyPlan.stop();
      expect(dailyPlan.items, isNotEmpty);

      // Drive sampleWordId through initial learn -> review -> 2 consecutive
      // cross-day lapses so it becomes a real leech with a verified root anchor.
      final submit = SubmitReviewRating(reviewRepo);
      const tz = Duration(hours: 8);

      final swSubmit = Stopwatch()..start();
      var sub = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: sampleWordId,
            rating: FsrsRating.good,
            localUtcOffset: tz,
          ),
        ),
      );
      swSubmit.stop();

      // Graduate to review stage (second learning step)
      now = now.add(const Duration(minutes: 15));
      sub = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: sampleWordId,
            rating: FsrsRating.good,
            localUtcOffset: tz,
          ),
        ),
      );
      expect(sub.updatedState.state, FsrsMemoryState.review);

      // Cross-day successful review (creates cross-day recalled sample)
      now = sub.updatedState.dueAtUtc!.add(const Duration(hours: 1));
      sub = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: sampleWordId,
            rating: FsrsRating.good,
            localUtcOffset: tz,
          ),
        ),
      );

      // 1st cross-day lapse -> relearning -> re-graduate
      now = sub.updatedState.dueAtUtc!.add(const Duration(hours: 1));
      sub = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: sampleWordId,
            rating: FsrsRating.again,
            localUtcOffset: tz,
          ),
        ),
      );
      now = now.add(const Duration(minutes: 15));
      sub = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: sampleWordId,
            rating: FsrsRating.good,
            localUtcOffset: tz,
          ),
        ),
      );
      // 2nd consecutive cross-day lapse -> becomes leech!
      now = sub.updatedState.dueAtUtc!.add(const Duration(hours: 1));
      sub = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: sampleWordId,
            rating: FsrsRating.again,
            localUtcOffset: tz,
          ),
        ),
      );
      expect(sub.updatedState.isLeech, isTrue);

      // Measure getReviewStats on full real DB.
      final statsRepo = DriftReviewStatsRepository(
        db,
        clock: () => now,
        localUtcOffset: tz,
      );
      final swStats = Stopwatch()..start();
      final stats = _value(await GetReviewStats(statsRepo)(now: now));
      swStats.stop();
      expect(stats.rootMastery.totalCount, 109);
      expect(stats.wordMastery.totalCount, 5387);
      expect(stats.wordMastery.studiedCount, 1);
      expect(stats.wordMastery.leechCount, 1);
      expect(stats.recent30Days.length, 30);
      expect(stats.retention.crossDayReviewCount, 3);
      expect(stats.retention.crossDayRecalledCount, 1);
      expect(stats.retention.observedRetention, closeTo(1 / 3, 1e-9));
      expect(stats.leechItems.length, 1);
      expect(stats.leechItems.single.contentId, sampleWordId);
      expect(stats.leechItems.single.hasAnchorRoot, isTrue);
      expect(stats.leechItems.single.anchorRootId, sampleRootId);

      // Measure listAffixes, getAffixDetail, and listWordsByInitial.
      final swAffixList = Stopwatch()..start();
      final affixPage = _value(await ListAffixes(contentRepo)(limit: 50));
      swAffixList.stop();
      expect(affixPage.items.length, 50);

      final swAffixDetail = Stopwatch()..start();
      final affixDetail = _value(
        await GetAffixDetail(contentRepo)(sampleAffixId),
      );
      swAffixDetail.stop();
      expect(affixDetail.words, isNotEmpty);

      final swWordPrefix = Stopwatch()..start();
      final sWords = _value(
        await ListWordsByInitial(contentRepo)(startsWith: 'S', limit: 30),
      );
      swWordPrefix.stop();
      expect(sWords.items.length, 30);

      // 5. Full 11-preference + review backup round-trip with zero vocab leakage.
      final prefsRepo = DriftStudyPreferencesRepository(db, clock: () => now);
      _value(
        await UpdateStudyPreferences(prefsRepo)(
          StudyPreferences.defaults.copyWith(
            dailyNewLimit: 20,
            dailyReminderEnabled: true,
            dailyReminderHour: 21,
            dailyReminderMinute: 15,
            pronunciationAccent: PronunciationAccent.enGb,
            autoPlayPronunciation: true,
          ),
        ),
      );

      final backupRepo = DriftStudyBackupRepository(
        db,
        clock: () => now,
        appVersion: '1.0.0',
      );
      final swExport = Stopwatch()..start();
      final exported = _value(await ExportStudyBackup(backupRepo)());
      swExport.stop();

      final decodedEnvelope = jsonDecode(exported.json) as Map<String, dynamic>;
      expect(decodedEnvelope['appVersion'], '1.0.0');
      expect(exported.counts.studyPreferences, 11);
      expect(exported.counts.reviewLogs, 6);
      expect(exported.counts.learningStates, 1);
      // Zero vocabulary content text leaked into backup JSON!
      expect(exported.json, isNot(contains(sampleWordDef)));
      expect(exported.json, isNot(contains(sampleWordZh)));
      expect(exported.json, isNot(contains(sampleRootMeaning)));

      // Cross-DB inspect (0 conflicts) -> import -> idempotent repeat.
      final restoreBackupRepo = DriftStudyBackupRepository(
        restoreDb,
        clock: () => now,
        appVersion: '1.0.0',
      );
      final swInspect = Stopwatch()..start();
      final inspected = _value(
        await InspectStudyBackup(restoreBackupRepo)(exported.json),
      );
      swInspect.stop();
      expect(inspected.isValid, isTrue);
      expect(inspected.preview.conflictCount, 0);
      expect(inspected.preview.updatedPreferences, 11);
      expect(inspected.preview.newReviewLogs, 6);

      final swRestore = Stopwatch()..start();
      final imported = _value(
        await ImportStudyBackup(restoreBackupRepo)(exported.json),
      );
      swRestore.stop();
      expect(imported.alreadyApplied, isFalse);

      final restoredPrefs = _value(
        await GetStudyPreferences(DriftStudyPreferencesRepository(restoreDb))(),
      );
      expect(restoredPrefs.dailyReminderEnabled, isTrue);
      expect(restoredPrefs.dailyReminderHour, 21);
      expect(restoredPrefs.dailyReminderMinute, 15);
      expect(restoredPrefs.pronunciationAccent, PronunciationAccent.enGb);
      expect(restoredPrefs.autoPlayPronunciation, isTrue);

      final repeatRestore = _value(
        await ImportStudyBackup(restoreBackupRepo)(exported.json),
      );
      expect(repeatRestore.alreadyApplied, isTrue);
      expect(repeatRestore.applied.totalChanges, 0);

      // 6. Native FSRS FFI availability & default-weight parity check (when dylib present).
      final ffiAdapter = FfiLocalFsrsOptimizerAdapter();
      var ffiStatus = 'unavailable';
      if (ffiAdapter.isAvailable) {
        expect(
          ffiAdapter.info,
          const FsrsEngineInfo(
            engineName: 'fsrs-rs',
            engineVersion: '6.6.2',
            algorithmVersion: 'fsrs-6',
          ),
        );
        final rustWeights = ffiAdapter.nativeDefaultWeights!;
        expect(rustWeights.length, 21);
        const dartEngine = DartFsrsEngineAdapter();
        final dartParams = dartEngine.defaultParameters();
        final rustNext = _value(
          await ffiAdapter.queryNextStates(
            weights: dartParams.weights,
            desiredRetention: dartParams.desiredRetention,
            elapsedDays: 0,
          ),
        );
        final dartOut = _value(
          dartEngine.schedule(
            current: dartEngine.initialState(),
            rating: FsrsRating.good,
            reviewedAtUtc: now,
            parameters: dartParams,
          ),
        );
        final diffS = (dartOut.nextState.stability! - rustNext.good.stability)
            .abs();
        expect(diffS, lessThan(1e-4));
        ffiStatus =
            'available(fsrs-rs-6.6.2,initGoodDeltaS=${diffS.toStringAsExponential(2)})';
      }

      // ignore: avoid_print
      print(
        'V1_RELEASE_AUDIT_REPORT: '
        'totalJsonBytes=$totalJsonBytes, dbBytes=$dbBytes, '
        'totalParseMs=$totalParseMs, totalColdImportMs=$totalColdImportMs, '
        'totalColdMs=${totalParseMs + totalColdImportMs}, '
        'totalIdempotentMs=$totalIdempotentMs, '
        'components=$componentCount, '
        'dailyPlanMs=${swDailyPlan.elapsedMilliseconds}, '
        'submitMs=${swSubmit.elapsedMilliseconds}, '
        'statsMs=${swStats.elapsedMilliseconds}, '
        'affixListMs=${swAffixList.elapsedMilliseconds}, '
        'affixDetailMs=${swAffixDetail.elapsedMilliseconds}, '
        'wordPrefixSMs=${swWordPrefix.elapsedMilliseconds}, '
        'backupExportMs=${swExport.elapsedMilliseconds}, '
        'backupInspectMs=${swInspect.elapsedMilliseconds}, '
        'backupRestoreMs=${swRestore.elapsedMilliseconds}, '
        'ffi=$ffiStatus',
      );
      // ignore: avoid_print
      print('V1_PACK_BREAKDOWN: ${perPackStats.join(' ; ')}');
    } finally {
      await db.close();
      await restoreDb.close();
      await tempDir.delete(recursive: true);
    }
  });
}

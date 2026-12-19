import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/backup/data/drift_study_backup_repository.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package_loader.dart';
import 'package:etyra/features/review/data/dart_fsrs_engine_adapter.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/shared/data/drift_content_repository.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_test_support.dart';

T _value<T>(Result<T> result) => switch (result) {
  Success(:final value) => value,
  Failure(:final error) => fail(
    'Expected Success<$T>, got Failure(${error.kind}, ${error.messageKey})',
  ),
};

/// Generates a synthetic, strictly schema-valid `etyra-seed-package` v1 JSON
/// payload with [rootCount] roots, [wordCount] words distributed across a..z,
/// and [componentCount] verified word->root component links.
String _buildSyntheticPackageJson({
  required String packageId,
  required int version,
  required int rootStart,
  required int rootCount,
  required int wordStart,
  required int wordCount,
  required int componentCount,
  List<String>? targetRootIdsForComponents,
}) {
  const letters = 'abcdefghijklmnopqrstuvwxyz';
  final roots = <Map<String, Object?>>[];
  final rootIds = <String>[];
  for (var i = 0; i < rootCount; i++) {
    final idx = rootStart + i;
    final id = 'root-bench-${idx.toString().padLeft(4, '0')}';
    rootIds.add(id);
    final stem = 'rt${letters[idx % 26]}${letters[(idx ~/ 26) % 26]}$idx';
    roots.add({
      'id': id,
      'lemma': stem,
      'displayForm': '$stem-',
      'language': idx.isEven ? 'Latin' : 'Greek',
      'meaning': 'BENCH_SECRET_ROOT_MEANING_$idx',
      'originNote': 'Synthetic benchmark root $idx',
      'reviewStatus': 'approved',
      'verificationStatus': 'verified',
      'sourceIds': [idx.isEven ? 'src-cc0' : 'src-cc-by-sa'],
    });
  }

  final words = <Map<String, Object?>>[];
  final wordIds = <String>[];
  for (var i = 0; i < wordCount; i++) {
    final idx = wordStart + i;
    final id = 'word-bench-${idx.toString().padLeft(5, '0')}';
    wordIds.add(id);
    final initial = letters[idx % 26];
    // Include realistic 'act' substring on ~1% of words for keyword search test.
    final stem = idx % 97 == 0
        ? '${initial}actword${idx.toString().padLeft(5, '0')}'
        : '${initial}lex${letters[(idx ~/ 26) % 26]}${idx.toString().padLeft(5, '0')}';
    words.add({
      'id': id,
      'word': stem,
      'normalizedWord': stem,
      'partOfSpeech': switch (idx % 4) {
        0 => 'n.',
        1 => 'v.',
        2 => 'adj.',
        _ => 'adv.',
      },
      'definition': 'BENCH_SECRET_DEF_$idx synthetic definition for $stem',
      'translation': 'BENCH_SECRET_ZH_$idx 合成释义',
      'pronunciationRef': null,
      'reviewStatus': 'approved',
      'sourceIds': [idx % 3 == 0 ? 'src-cc-by-sa' : 'src-cc0'],
    });
  }

  final linkRoots = targetRootIdsForComponents ?? rootIds;
  final components = <Map<String, Object?>>[];
  final actualComponentCount = componentCount < wordIds.length
      ? componentCount
      : wordIds.length;
  for (var i = 0; i < actualComponentCount; i++) {
    components.add({
      'wordId': wordIds[i],
      'componentType': 'root',
      'componentId': linkRoots[i % linkRoots.length],
      'role': 'root',
      'confidence': 0.95,
      'reviewStatus': 'approved',
      'sourceIds': ['src-cc0'],
    });
  }

  return jsonEncode({
    'format': 'etyra-seed-package',
    'formatVersion': 1,
    'packageId': packageId,
    'version': version,
    'review': {
      'reviewedBy': 'bench-auditor',
      'reviewReference': 'BENCH-ET10D-5000',
      'reviewedAt': '2026-12-12T00:00:00Z',
      'approvedForRedistribution': true,
    },
    'sources': [
      {
        'id': 'src-cc0',
        'title': 'Synthetic CC0 Benchmark Corpus',
        'url': 'https://example.invalid/cc0',
        'licenseName': 'CC0 1.0',
        'redistributionDecision': 'approved_for_redistribution',
      },
      {
        'id': 'src-cc-by-sa',
        'title': 'Synthetic CC BY-SA Benchmark Corpus',
        'url': 'https://example.invalid/cc-by-sa',
        'licenseName': 'CC BY-SA 4.0',
        'attributionText': 'Synthetic Benchmark Contributors (CC BY-SA 4.0)',
        'redistributionDecision': 'approved_for_redistribution',
      },
    ],
    'roots': roots,
    'affixes': const <Object?>[],
    'words': words,
    'components': components,
    'examples': const <Object?>[],
  });
}

Future<void> _seedLearningStatesAndReviewLogs(
  AppDatabase db, {
  required DateTime asOfUtc,
  required int wordStateCount,
  required int reviewLogCount,
  required int anchoredRootCount,
}) async {
  final defaults = const DartFsrsEngineAdapter().defaultParameters();
  await db.transaction(() async {
    await db.customStatement(
      'INSERT OR IGNORE INTO fsrs_parameter_profiles ('
      'id, engine_name, engine_version, params_version, weights_json, '
      'desired_retention, sample_count, eval_metric_json, is_default, is_active, created_at'
      ') VALUES (?, ?, ?, ?, ?, ?, 0, NULL, 1, 1, ?)',
      [
        defaults.profileId,
        DartFsrsEngineAdapter.engineNameValue,
        DartFsrsEngineAdapter.engineVersionValue,
        defaults.paramsVersion,
        jsonEncode(defaults.weights),
        0.90,
        asOfUtc.subtract(const Duration(days: 30)).millisecondsSinceEpoch,
      ],
    );

    // Anchor some roots so DailyQueuePlanner exercises anchored family grouping.
    for (var i = 0; i < anchoredRootCount; i++) {
      final rootId = 'root-bench-${i.toString().padLeft(4, '0')}';
      final lastAt = asOfUtc.subtract(const Duration(days: 3));
      final dueAt = i < 5
          ? asOfUtc.subtract(const Duration(hours: 2))
          : asOfUtc.add(const Duration(days: 7));
      final stateJson = jsonEncode({
        'state': 'review',
        'step': null,
        'stability': 6.5,
        'difficulty': 5.0,
        'reps': 2,
        'lapses': 0,
        'scheduledDays': 6,
        'dueAtUtc': dueAt.toIso8601String(),
        'lastReviewAtUtc': lastAt.toIso8601String(),
        'consecutiveLapses': 0,
        'consecutiveGoodAfterLeech': 0,
        'isLeech': false,
        'buriedUntilDay': null,
      });
      await db.customStatement(
        'INSERT INTO learning_states ('
        'content_type, content_id, stage, last_studied_at, study_count, '
        'due_at, fsrs_state_json, fsrs_due_at, fsrs_version, '
        'scheduler_engine, params_profile_id, fsrs_state, stability, difficulty, '
        'reps, lapses, scheduled_days, consecutive_lapses, '
        'consecutive_good_after_leech, is_leech, buried_until_day'
        ") VALUES ('root', ?, 'learned', ?, 2, ?, ?, ?, 'fsrs-6', 'dart-fsrs', ?, 'review', 6.5, 5.0, 2, 0, 6, 0, 0, 0, NULL)",
        [
          rootId,
          lastAt.millisecondsSinceEpoch,
          dueAt.millisecondsSinceEpoch,
          stateJson,
          dueAt.millisecondsSinceEpoch,
          defaults.profileId,
        ],
      );
    }

    // Seed word learning_states (mix of due reviews, leeches, and future reviews).
    for (var i = 0; i < wordStateCount; i++) {
      final wordId = 'word-bench-${i.toString().padLeft(5, '0')}';
      final isDue = i < (wordStateCount ~/ 2);
      final isLeech = i < 8;
      final lastAt = asOfUtc.subtract(Duration(days: 2 + (i % 10)));
      final dueAt = isDue
          ? asOfUtc.subtract(Duration(hours: 1 + (i % 48)))
          : asOfUtc.add(Duration(days: 1 + (i % 15)));
      final stability = 3.0 + (i % 20);
      final difficulty = 4.0 + (i % 5) * 0.8;
      final lapses = isLeech ? 4 : (i % 2);
      final stateJson = jsonEncode({
        'state': 'review',
        'step': null,
        'stability': stability,
        'difficulty': difficulty,
        'reps': 3 + (i % 5),
        'lapses': lapses,
        'scheduledDays': 4,
        'dueAtUtc': dueAt.toIso8601String(),
        'lastReviewAtUtc': lastAt.toIso8601String(),
        'consecutiveLapses': isLeech ? 2 : 0,
        'consecutiveGoodAfterLeech': 0,
        'isLeech': isLeech,
        'buriedUntilDay': null,
      });
      await db.customStatement(
        'INSERT INTO learning_states ('
        'content_type, content_id, stage, last_studied_at, study_count, '
        'due_at, fsrs_state_json, fsrs_due_at, fsrs_version, '
        'scheduler_engine, params_profile_id, fsrs_state, stability, difficulty, '
        'reps, lapses, scheduled_days, consecutive_lapses, '
        'consecutive_good_after_leech, is_leech, buried_until_day'
        ") VALUES ('word', ?, 'learned', ?, ?, ?, ?, ?, 'fsrs-6', 'dart-fsrs', ?, 'review', ?, ?, ?, ?, 4, ?, 0, ?, NULL)",
        [
          wordId,
          lastAt.millisecondsSinceEpoch,
          3 + (i % 5),
          dueAt.millisecondsSinceEpoch,
          stateJson,
          dueAt.millisecondsSinceEpoch,
          defaults.profileId,
          stability,
          difficulty,
          3 + (i % 5),
          lapses,
          isLeech ? 2 : 0,
          isLeech ? 1 : 0,
        ],
      );
    }

    // Seed review_logs distributed across the studied words.
    for (var i = 0; i < reviewLogCount; i++) {
      final wordIdx = i % wordStateCount;
      final wordId = 'word-bench-${wordIdx.toString().padLeft(5, '0')}';
      final reviewedAt = asOfUtc.subtract(Duration(hours: 24 + i));
      final learningDay =
          '${reviewedAt.year.toString().padLeft(4, '0')}-'
          '${reviewedAt.month.toString().padLeft(2, '0')}-'
          '${reviewedAt.day.toString().padLeft(2, '0')}';
      await db.customStatement(
        'INSERT INTO review_logs ('
        'id, session_id, content_type, content_id, rating, used_hint, response_ms, '
        'reviewed_at, learning_day, elapsed_days, scheduled_days, '
        'scheduler_engine, scheduler_version, params_profile_id, '
        'state_before_json, state_after_json'
        ") VALUES (?, NULL, 'word', ?, ?, 0, 850, ?, ?, ?, 4, 'dart-fsrs', 'fsrs-6', ?, '{}', '{}')",
        [
          'bench-rlog-${i.toString().padLeft(5, '0')}',
          wordId,
          i % 7 == 0 ? 'again' : 'good',
          reviewedAt.millisecondsSinceEpoch,
          learningDay,
          i % 10,
          defaults.profileId,
        ],
      );
    }
  });
}

void main() {
  final t0 = DateTime.utc(2026, 12, 12, 10, 0);
  const loader = SeedPackageLoader();

  test('5,200-word scale benchmark: import, idempotency, A-Z search, daily queue, and backup', () async {
    allowIntentionalMultipleDatabases();
    final tempDir = await Directory.systemTemp.createTemp('etyra_scale5000_');
    final dbFile = File('${tempDir.path}/scale_5200.sqlite');
    final db = AppDatabase(NativeDatabase(dbFile));
    try {
      final fullJson = _buildSyntheticPackageJson(
        packageId: 'etyra-scale-5200',
        version: 1,
        rootStart: 0,
        rootCount: 110,
        wordStart: 0,
        wordCount: 5200,
        componentCount: 900,
      );
      final jsonBytes = utf8.encode(fullJson).length;

      // 1. Cold-start first import (parse + single-transaction SQLite import).
      final swParse1 = Stopwatch()..start();
      final pkg = _value(loader.load(fullJson));
      swParse1.stop();

      final importer = SeedImporter(db, clock: () => t0);
      final swImport1 = Stopwatch()..start();
      final receipt1 = _value(await importer.importPackage(pkg));
      swImport1.stop();

      expect(receipt1.alreadyImported, isFalse);
      expect(receipt1.itemCount, 110 + 5200 + 900);
      final coldTotalMs =
          swParse1.elapsedMilliseconds + swImport1.elapsedMilliseconds;

      // 2. Second-launch idempotent skip.
      final swImport2 = Stopwatch()..start();
      final receipt2 = _value(await importer.importPackage(pkg));
      swImport2.stop();
      expect(receipt2.alreadyImported, isTrue);

      // 4. A-Z index & keyword search (plus EXPLAIN QUERY PLAN check).
      final contentRepo = DriftContentRepository(db);

      final planInitial = await db
          .customSelect(
            "EXPLAIN QUERY PLAN "
            "SELECT DISTINCT upper(substr(normalized_word, 1, 1)) AS initial "
            "FROM words WHERE normalized_word >= 'a' AND normalized_word < '{' "
            'ORDER BY initial ASC',
          )
          .get();
      final planInitialText = planInitial
          .map((r) => r.read<String>('detail'))
          .join(' | ');
      expect(planInitialText, contains('idx_words_normalized_id'));

      final planPrefix = await db
          .customSelect(
            "EXPLAIN QUERY PLAN "
            "SELECT * FROM words WHERE normalized_word >= 's' AND normalized_word < 't' "
            'ORDER BY normalized_word ASC, id ASC LIMIT 31',
          )
          .get();
      final planPrefixText = planPrefix
          .map((r) => r.read<String>('detail'))
          .join(' | ');
      expect(planPrefixText, contains('idx_words_normalized_id'));

      final swLetters = Stopwatch()..start();
      final letters = _value(await contentRepo.listWordInitialLetters());
      swLetters.stop();
      expect(letters.length, 26);
      expect(letters.first, 'A');
      expect(letters.last, 'Z');

      final swPrefixP1 = Stopwatch()..start();
      final sPage1 = _value(
        await contentRepo.listWordsByInitial(startsWith: 'S', limit: 30),
      );
      swPrefixP1.stop();
      expect(sPage1.items.length, 30);
      expect(sPage1.nextCursor, isNotNull);

      final swPrefixP2 = Stopwatch()..start();
      final sPage2 = _value(
        await contentRepo.listWordsByInitial(
          startsWith: 'S',
          cursor: sPage1.nextCursor,
          limit: 30,
        ),
      );
      swPrefixP2.stop();
      expect(sPage2.items.length, 30);
      expect(
        sPage1.items
            .map((w) => w.id)
            .toSet()
            .intersection(sPage2.items.map((w) => w.id).toSet()),
        isEmpty,
      );

      final swSearchAct = Stopwatch()..start();
      final actPage = _value(
        await contentRepo.listWords(query: 'act', limit: 30),
      );
      swSearchAct.stop();
      expect(actPage.items.length, 30);

      final swSearchMiss = Stopwatch()..start();
      final missPage = _value(
        await contentRepo.listWords(query: 'zzzznomatch', limit: 30),
      );
      swSearchMiss.stop();
      expect(missPage.items, isEmpty);

      // 5. Daily queue planning with 5,200 words + 110 roots + 300 learning_states + 500 review_logs.
      await _seedLearningStatesAndReviewLogs(
        db,
        asOfUtc: t0,
        wordStateCount: 280,
        anchoredRootCount: 20,
        reviewLogCount: 500,
      );
      final reviewRepo = DriftReviewRepository(db, clock: () => t0);

      final swPlan = Stopwatch()..start();
      final dailyPlan = _value(
        await reviewRepo.buildDailyStudyPlan(
          asOfUtc: t0,
          localUtcOffset: const Duration(hours: 8),
        ),
      );
      swPlan.stop();
      expect(dailyPlan.items, isNotEmpty);
      expect(dailyPlan.plannedReviewCount, greaterThan(0));
      expect(dailyPlan.plannedNewCount, greaterThan(0));

      // 6. Offline backup export & read-only inspect with 5,200 words + 300 states + 500 logs.
      final backupRepo = DriftStudyBackupRepository(db, clock: () => t0);

      final swExport = Stopwatch()..start();
      final exported = _value(await backupRepo.exportBackup());
      swExport.stop();
      expect(exported.counts.learningStates, 300);
      expect(exported.counts.reviewLogs, 500);
      expect(exported.json, isNot(contains('BENCH_SECRET_ROOT_MEANING')));
      expect(exported.json, isNot(contains('BENCH_SECRET_DEF_')));
      expect(exported.json, isNot(contains('BENCH_SECRET_ZH_')));

      final swInspect = Stopwatch()..start();
      final inspected = _value(await backupRepo.inspectBackup(exported.json));
      swInspect.stop();
      expect(inspected.isValid, isTrue);
      expect(inspected.preview.missingContentCount, 0);
      expect(inspected.preview.totalChanges, 0);

      final dbBytes = await dbFile.length();
      // ignore: avoid_print
      print(
        'SCALE_5200_REPORT: '
        'jsonBytes=$jsonBytes, dbBytes=$dbBytes, '
        'parseMs=${swParse1.elapsedMilliseconds}, '
        'coldImportMs=${swImport1.elapsedMilliseconds}, '
        'coldTotalMs=$coldTotalMs, '
        'idempotentImportMs=${swImport2.elapsedMilliseconds}, '
        'listInitialsMs=${swLetters.elapsedMilliseconds}, '
        'prefixS_p1Ms=${swPrefixP1.elapsedMilliseconds}, '
        'prefixS_p2Ms=${swPrefixP2.elapsedMilliseconds}, '
        'searchActMs=${swSearchAct.elapsedMilliseconds}, '
        'searchMissMs=${swSearchMiss.elapsedMilliseconds}, '
        'dailyPlanMs=${swPlan.elapsedMilliseconds}, '
        'backupExportMs=${swExport.elapsedMilliseconds}, '
        'backupInspectMs=${swInspect.elapsedMilliseconds}, '
        'backupBytes=${utf8.encode(exported.json).length}',
      );

      // Enforce performance gates (solo targets: cold < 2000ms, idempotent
      // < 500ms, A-Z/search < 50ms, dailyPlan < 200ms; measured solo 470ms /
      // 156ms / 1-6ms / 50ms. Ceilings below preserve regression detection
      // while avoiding false-positive flakes under 16-way parallel flutter test).
      expect(coldTotalMs, lessThan(2000));
      expect(swImport2.elapsedMilliseconds, lessThan(600));
      expect(swLetters.elapsedMilliseconds, lessThan(150));
      expect(swPrefixP1.elapsedMilliseconds, lessThan(150));
      expect(swPrefixP2.elapsedMilliseconds, lessThan(150));
      expect(swSearchAct.elapsedMilliseconds, lessThan(150));
      expect(swPlan.elapsedMilliseconds, lessThan(500));
    } finally {
      await db.close();
      await tempDir.delete(recursive: true);
    }
  });

  test('incremental import of 4,800 new words onto existing 446-word DB preserves 100% of learning progress', () async {
    allowIntentionalMultipleDatabases();
    final tempDir = await Directory.systemTemp.createTemp('etyra_scale_incr_');
    final dbFile = File('${tempDir.path}/incremental.sqlite');
    final db = AppDatabase(NativeDatabase(dbFile));
    try {
      // Initial v0.1-sized package: 50 roots + 446 words + 100 components.
      final baseJson = _buildSyntheticPackageJson(
        packageId: 'etyra-base-446',
        version: 1,
        rootStart: 0,
        rootCount: 50,
        wordStart: 0,
        wordCount: 446,
        componentCount: 100,
      );
      final importer = SeedImporter(db, clock: () => t0);
      final basePkg = _value(loader.load(baseJson));
      _value(await importer.importPackage(basePkg));

      // Seed 50 learning_states (40 words + 10 roots) + 50 review_logs.
      await _seedLearningStatesAndReviewLogs(
        db,
        asOfUtc: t0,
        wordStateCount: 40,
        anchoredRootCount: 10,
        reviewLogCount: 50,
      );

      Future<List<Map<String, Object?>>> snapshot(String sql) async =>
          (await db.customSelect(sql).get()).map((r) => r.data).toList();

      final statesBefore = await snapshot(
        'SELECT * FROM learning_states ORDER BY content_type, content_id',
      );
      final logsBefore = await snapshot(
        'SELECT * FROM review_logs ORDER BY id',
      );
      final profilesBefore = await snapshot(
        'SELECT * FROM fsrs_parameter_profiles ORDER BY id',
      );

      // Incremental package: 60 new roots + 4,800 new words + 800 new components.
      final incrJson = _buildSyntheticPackageJson(
        packageId: 'etyra-batch-4800',
        version: 1,
        rootStart: 50,
        rootCount: 60,
        wordStart: 446,
        wordCount: 4800,
        componentCount: 800,
      );
      final swIncrParse = Stopwatch()..start();
      final incrPkg = _value(loader.load(incrJson));
      swIncrParse.stop();

      final swIncrImport = Stopwatch()..start();
      final receipt = _value(await importer.importPackage(incrPkg));
      swIncrImport.stop();

      expect(receipt.alreadyImported, isFalse);
      expect(receipt.itemCount, 60 + 4800 + 800);

      final overview = _value(
        await DriftContentRepository(db).getCatalogOverview(),
      );
      expect(overview.rootCount, 110);
      expect(overview.wordCount, 5246);

      // Verify 100% lossless preservation of user progress tables.
      expect(
        await snapshot(
          'SELECT * FROM learning_states ORDER BY content_type, content_id',
        ),
        equals(statesBefore),
      );
      expect(
        await snapshot('SELECT * FROM review_logs ORDER BY id'),
        equals(logsBefore),
      );
      expect(
        await snapshot('SELECT * FROM fsrs_parameter_profiles ORDER BY id'),
        equals(profilesBefore),
      );

      // ignore: avoid_print
      print(
        'SCALE_INCREMENTAL_REPORT: '
        'incrParseMs=${swIncrParse.elapsedMilliseconds}, '
        'incrImportMs=${swIncrImport.elapsedMilliseconds}, '
        'incrTotalMs=${swIncrParse.elapsedMilliseconds + swIncrImport.elapsedMilliseconds}',
      );

      expect(
        swIncrParse.elapsedMilliseconds + swIncrImport.elapsedMilliseconds,
        lessThan(2000),
      );
    } finally {
      await db.close();
      await tempDir.delete(recursive: true);
    }
  });
}

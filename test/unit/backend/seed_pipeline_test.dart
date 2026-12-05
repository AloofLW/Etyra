import 'dart:convert';

import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/content_import/data/seed_package_loader.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter_test/flutter_test.dart';

/// All data below is synthetic (`TEST_ONLY`). Nothing is read from the Muse
/// workbook, and no test touches `outputs/`.
Map<String, Object?> validPackage() => {
  'format': 'etyra-seed-package',
  'formatVersion': 1,
  'packageId': 'test-seed',
  'version': 1,
  'review': {
    'reviewedBy': 'test-reviewer',
    'reviewReference': 'TEST_ONLY_REVIEW',
    'reviewedAt': '2026-11-29T00:00:00Z',
    'approvedForRedistribution': true,
  },
  'sources': [
    {
      'id': 'src-1',
      'title': 'TEST_ONLY source',
      'url': 'https://example.invalid/source',
      'licenseName': 'TEST_ONLY licence',
      'attributionText': 'TEST_ONLY attribution',
      'accessedAt': '2026-11-29T00:00:00Z',
      'redistributionDecision': 'approved_for_redistribution',
    },
  ],
  'roots': [
    {
      'id': 'root-1',
      'lemma': 'test-root',
      'displayForm': 'test-root',
      'language': 'la',
      'meaning': 'TEST_ONLY meaning',
      'reviewStatus': 'approved',
      'verificationStatus': 'verified',
      'sourceIds': ['src-1'],
    },
  ],
  'affixes': [
    {
      'id': 'affix-1',
      'form': 'test-',
      'kind': 'prefix',
      'meaning': 'TEST_ONLY prefix',
      'reviewStatus': 'approved',
      'verificationStatus': 'verified',
      'sourceIds': ['src-1'],
    },
  ],
  'words': [
    {
      'id': 'word-1',
      'word': 'alpha',
      'normalizedWord': 'alpha',
      'partOfSpeech': 'n.',
      'definition': 'TEST_ONLY definition',
      'translation': 'TEST_ONLY 释义',
      'reviewStatus': 'approved',
      'sourceIds': ['src-1'],
    },
    {
      'id': 'word-2',
      'word': 'beta',
      'normalizedWord': 'beta',
      'definition': 'TEST_ONLY definition',
      'translation': 'TEST_ONLY 释义二',
      'reviewStatus': 'approved',
      'sourceIds': ['src-1'],
    },
  ],
  'components': [
    {
      'wordId': 'word-1',
      'componentType': 'root',
      'componentId': 'root-1',
      'role': 'root',
      'confidence': 0.8,
      'reviewStatus': 'approved',
      'sourceIds': ['src-1'],
    },
    {
      'wordId': 'word-1',
      'componentType': 'affix',
      'componentId': 'affix-1',
      'role': 'prefix',
      'reviewStatus': 'approved',
      'sourceIds': ['src-1'],
    },
  ],
  'examples': [
    {
      'id': 'example-1',
      'wordId': 'word-1',
      'sentence': 'TEST_ONLY sentence.',
      'reviewStatus': 'approved',
      'sourceIds': ['src-1'],
    },
  ],
};

Map<String, Object?> mutated(void Function(Map<String, dynamic> p) change) {
  final copy = jsonDecode(jsonEncode(validPackage())) as Map<String, dynamic>;
  change(copy);
  return copy;
}

String encode(Map<String, Object?> p) => jsonEncode(p);

void main() {
  const loader = SeedPackageLoader();

  group('SeedPackageLoader', () {
    test('accepts a fully approved synthetic package', () {
      final inspection = loader.inspect(encode(validPackage()));
      expect(inspection.issues, isEmpty);
      final package = inspection.package!;
      expect(package.roots.single.id, 'root-1');
      expect(package.words, hasLength(2));
      expect(package.components, hasLength(2));
      expect(package.words.first.translation, 'TEST_ONLY 释义');
      expect(
        package.roots.single.sources.single.licenseName,
        'TEST_ONLY licence',
      );
      expect(loader.load(encode(validPackage())), isA<Success>());
    });

    // Each case: description, mutation, expected path, expected code.
    final cases =
        <(String, void Function(Map<String, dynamic>), String, String)>[
          for (final status in [
            'candidate_only',
            'unverified',
            'decided_by_agent',
            'pending',
            'APPROVED',
            '',
          ])
            (
              'root reviewStatus "$status"',
              (p) => p['roots'][0]['reviewStatus'] = status,
              r'$.roots[0].reviewStatus',
              'seed.record_not_approved',
            ),
          (
            'word reviewStatus missing',
            (p) => (p['words'][0] as Map).remove('reviewStatus'),
            r'$.words[0].reviewStatus',
            'seed.record_not_approved',
          ),
          (
            'component decided_by_agent',
            (p) => p['components'][0]['reviewStatus'] = 'decided_by_agent',
            r'$.components[0].reviewStatus',
            'seed.record_not_approved',
          ),
          (
            'example candidate_only',
            (p) => p['examples'][0]['reviewStatus'] = 'candidate_only',
            r'$.examples[0].reviewStatus',
            'seed.record_not_approved',
          ),
          (
            'root unverified',
            (p) => p['roots'][0]['verificationStatus'] = 'unverified',
            r'$.roots[0].verificationStatus',
            'seed.record_not_verified',
          ),
          (
            'affix disputed',
            (p) => p['affixes'][0]['verificationStatus'] = 'disputed',
            r'$.affixes[0].verificationStatus',
            'seed.record_not_verified',
          ),
          (
            'empty translation',
            (p) => p['words'][0]['translation'] = '',
            r'$.words[0].translation',
            'seed.required_text_missing',
          ),
          (
            'null translation',
            (p) => p['words'][0]['translation'] = null,
            r'$.words[0].translation',
            'seed.required_text_missing',
          ),
          (
            'blank definition',
            (p) => p['words'][1]['definition'] = '   ',
            r'$.words[1].definition',
            'seed.required_text_missing',
          ),
          (
            'blank root meaning',
            (p) => p['roots'][0]['meaning'] = '',
            r'$.roots[0].meaning',
            'seed.required_text_missing',
          ),
          for (final decision in [
            'do_not_redistribute_pending',
            'verification_only_pending',
            'conditional_pending',
            'citation_only',
            'do_not_use',
            '',
          ])
            (
              'source decision "$decision"',
              (p) => p['sources'][0]['redistributionDecision'] = decision,
              r'$.sources[0].redistributionDecision',
              'seed.source_not_redistributable',
            ),
          (
            'source decision missing',
            (p) => (p['sources'][0] as Map).remove('redistributionDecision'),
            r'$.sources[0].redistributionDecision',
            'seed.source_not_redistributable',
          ),
          (
            'source without licence',
            (p) => (p['sources'][0] as Map).remove('licenseName'),
            r'$.sources[0].licenseName',
            'seed.required_text_missing',
          ),
          (
            'source without url or locator',
            (p) => (p['sources'][0] as Map).remove('url'),
            r'$.sources[0]',
            'seed.source_or_license_missing',
          ),
          (
            'dangling root component (RC-136 pattern)',
            (p) => p['components'][0]['componentId'] = 'RC-136',
            r'$.components[0]',
            'seed.dangling_component',
          ),
          (
            'dangling affix component',
            (p) => p['components'][1]['componentId'] = 'missing-affix',
            r'$.components[1]',
            'seed.dangling_component',
          ),
          (
            'component of unknown word',
            (p) => p['components'][0]['wordId'] = 'missing-word',
            r'$.components[0]',
            'seed.dangling_component',
          ),
          (
            'dangling example',
            (p) => p['examples'][0]['wordId'] = 'missing-word',
            r'$.examples[0].wordId',
            'seed.dangling_example',
          ),
          (
            'duplicate word id',
            (p) => p['words'][1]['id'] = 'word-1',
            r'$.words[1].id',
            'seed.duplicate_id',
          ),
          (
            'duplicate root id',
            (p) =>
                (p['roots'] as List).add(jsonDecode(jsonEncode(p['roots'][0]))),
            r'$.roots[1].id',
            'seed.duplicate_id',
          ),
          (
            'duplicate source id',
            (p) => (p['sources'] as List).add(
              jsonDecode(jsonEncode(p['sources'][0])),
            ),
            r'$.sources[1].id',
            'seed.duplicate_source_id',
          ),
          (
            'duplicate component',
            (p) => (p['components'] as List).add(
              jsonDecode(jsonEncode(p['components'][0])),
            ),
            r'$.components[2]',
            'seed.duplicate_component',
          ),
          (
            'unknown source reference',
            (p) => p['words'][0]['sourceIds'] = ['nope'],
            r'$.words[0].sourceIds[0]',
            'seed.unknown_source',
          ),
          (
            'empty source list',
            (p) => p['roots'][0]['sourceIds'] = <String>[],
            r'$.roots[0].sourceIds',
            'seed.source_or_license_missing',
          ),
          (
            'unknown field',
            (p) => p['words'][0]['guessedEtymology'] = 'x',
            r'$.words[0].guessedEtymology',
            'seed.unknown_field',
          ),
          (
            'unknown top-level field',
            (p) => p['extra'] = 1,
            r'$.extra',
            'seed.unknown_field',
          ),
          (
            'confidence above 1',
            (p) => p['components'][0]['confidence'] = 1.5,
            r'$.components[0].confidence',
            'seed.invalid_confidence',
          ),
          (
            'confidence not a number',
            (p) => p['components'][0]['confidence'] = 'high',
            r'$.components[0].confidence',
            'seed.invalid_confidence',
          ),
          (
            'unknown component type',
            (p) => p['components'][0]['componentType'] = 'future',
            r'$.components[0].componentType',
            'seed.invalid_enum',
          ),
          (
            'timestamp without zone',
            (p) => p['sources'][0]['accessedAt'] = '2026-11-29T00:00:00',
            r'$.sources[0].accessedAt',
            'seed.invalid_timestamp',
          ),
          (
            'review not approved for redistribution',
            (p) => p['review']['approvedForRedistribution'] = false,
            r'$.review.approvedForRedistribution',
            'seed.review_required',
          ),
          (
            'missing reviewer',
            (p) => p['review']['reviewedBy'] = ' ',
            r'$.review.reviewedBy',
            'seed.required_text_missing',
          ),
          (
            'wrong format',
            (p) => p['format'] = 'etyra-muse-xlsx',
            r'$.format',
            'seed.unsupported_format',
          ),
          (
            'future format version',
            (p) => p['formatVersion'] = 2,
            r'$.formatVersion',
            'seed.unsupported_format_version',
          ),
          (
            'non-positive version',
            (p) => p['version'] = 0,
            r'$.version',
            'seed.invalid_manifest',
          ),
          (
            'empty package',
            (p) {
              p['roots'] = [];
              p['affixes'] = [];
              p['words'] = [];
              p['components'] = [];
              p['examples'] = [];
            },
            r'$',
            'seed.empty_package',
          ),
          for (final license in [
            'CC BY 4.0',
            'CC-BY-4.0',
            'CC BY-SA 4.0',
            'CC-BY-SA-3.0',
            'cc by-sa 4.0 / GFDL',
            'Creative Commons Attribution 4.0 International',
            'Creative Commons Attribution-ShareAlike 4.0',
          ]) ...[
            (
              '$license missing attributionText',
              (p) {
                p['sources'][0]['licenseName'] = license;
                (p['sources'][0] as Map).remove('attributionText');
              },
              r'$.sources[0].attributionText',
              'seed.attribution_required',
            ),
            (
              '$license blank attributionText',
              (p) {
                p['sources'][0]['licenseName'] = license;
                p['sources'][0]['attributionText'] = '   ';
              },
              r'$.sources[0].attributionText',
              'seed.attribution_required',
            ),
          ],
        ];

    for (final (name, change, path, code) in cases) {
      test('blocks: $name', () {
        final inspection = loader.inspect(encode(mutated(change)));
        expect(inspection.package, isNull);
        expect(
          inspection.issues.map((i) => (i.path, i.code)),
          contains((path, code)),
        );
        final result = loader.load(encode(mutated(change)));
        expect(result, isA<Failure<SeedPackage>>());
        expect(
          (result as Failure<SeedPackage>).error.kind,
          FailureKind.validation,
        );
      });
    }

    test('reports every defect, not only the first, without repairing', () {
      final inspection = loader.inspect(
        encode(
          mutated((p) {
            p['roots'][0]['reviewStatus'] = 'decided_by_agent';
            p['words'][0]['translation'] = '';
            p['components'][0]['componentId'] = 'RC-105';
            p['sources'][0]['redistributionDecision'] =
                'do_not_redistribute_pending';
          }),
        ),
      );
      expect(
        inspection.issues.map((i) => i.code).toSet(),
        containsAll([
          'seed.record_not_approved',
          'seed.required_text_missing',
          'seed.dangling_component',
          'seed.source_not_redistributable',
        ]),
      );
    });

    test('accepts CC BY / CC BY-SA with attributionText and CC0 / Public Domain without it', () {
      for (final license in [
        'CC BY 4.0',
        'CC BY-SA 4.0',
        'CC-BY-SA-3.0 / GFDL',
        'Creative Commons Attribution-ShareAlike 4.0',
      ]) {
        final inspection = loader.inspect(
          encode(
            mutated((p) {
              p['sources'][0]['licenseName'] = license;
              p['sources'][0]['attributionText'] = 'TEST_ONLY attribution';
            }),
          ),
        );
        expect(inspection.isValid, isTrue, reason: license);
      }

      for (final license in [
        'CC0 1.0',
        'CC0-1.0',
        'Public Domain',
        'CC0 1.0 Universal (Public Domain Dedication)',
      ]) {
        final omitted = loader.inspect(
          encode(
            mutated((p) {
              p['sources'][0]['licenseName'] = license;
              (p['sources'][0] as Map).remove('attributionText');
            }),
          ),
        );
        expect(omitted.isValid, isTrue, reason: '$license omitted');

        final nulled = loader.inspect(
          encode(
            mutated((p) {
              p['sources'][0]['licenseName'] = license;
              p['sources'][0]['attributionText'] = null;
            }),
          ),
        );
        expect(nulled.isValid, isTrue, reason: '$license null');
      }
    });

    test('malformed JSON and spreadsheet bytes are rejected, not parsed', () {
      for (final raw in ['', '{', 'PK\u0003\u0004[Content_Types].xml', '[]']) {
        final inspection = loader.inspect(raw);
        expect(inspection.package, isNull);
        expect(inspection.issues, isNotEmpty);
      }
      expect(
        loader.inspect('PK\u0003\u0004').issues.single.code,
        'seed.malformed_json',
      );
    });
  });

  group('isolated import of loader output', () {
    late AppDatabase database;
    late SeedImporter importer;
    final clock = DateTime.utc(2026, 11, 29, 8);

    Future<int> count(String table) async =>
        (await database
                .customSelect('SELECT COUNT(*) AS n FROM $table')
                .getSingle())
            .read<int>('n');

    Future<List<Map<String, Object?>>> learningRows() async =>
        (await database
                .customSelect(
                  'SELECT * FROM learning_states ORDER BY content_type, content_id',
                )
                .get())
            .map((r) => r.data)
            .toList();

    SeedPackage load(Map<String, Object?> json) {
      final result = loader.load(encode(json));
      expect(result, isA<Success<SeedPackage>>());
      return (result as Success<SeedPackage>).value;
    }

    Future<void> seedProgress() => database.customStatement(
      "INSERT INTO learning_states (content_type, content_id, stage, last_studied_at, study_count) VALUES ('root', 'root-1', 'learned', 1000, 3), ('word', 'word-1', 'learning', 2000, 1), ('word', 'unrelated', 'learned', 3000, 7)",
    );

    setUp(() {
      database = AppDatabase(NativeDatabase.memory());
      importer = SeedImporter(database, clock: () => clock);
    });
    tearDown(() async => database.close());

    test(
      'imports once, is idempotent, and leaves progress untouched',
      () async {
        await seedProgress();
        final before = await learningRows();

        final first = await importer.importPackage(load(validPackage()));
        final again = await importer.importPackage(load(validPackage()));

        expect(
          (first as Success<SeedImportReceipt>).value.alreadyImported,
          isFalse,
        );
        expect(
          (again as Success<SeedImportReceipt>).value.alreadyImported,
          isTrue,
        );
        expect(first.value.itemCount, 7);
        expect(await count('roots'), 1);
        expect(await count('affixes'), 1);
        expect(await count('words'), 2);
        expect(await count('word_components'), 2);
        expect(await count('examples'), 1);
        expect(await count('seed_imports'), 1);
        expect(await learningRows(), before);
        expect(await count('study_sessions'), 0);
        expect(await count('study_logs'), 0);
      },
    );

    test(
      'reordered but equivalent package is the same idempotent import',
      () async {
        await importer.importPackage(load(validPackage()));
        final reordered = mutated((p) {
          p['words'] = (p['words'] as List).reversed.toList();
          p['components'] = (p['components'] as List).reversed.toList();
        });
        final result = await importer.importPackage(load(reordered));
        expect(
          (result as Success<SeedImportReceipt>).value.alreadyImported,
          isTrue,
        );
        expect(await count('seed_imports'), 1);
      },
    );

    test(
      'same version with a different payload conflicts with zero writes',
      () async {
        await importer.importPackage(load(validPackage()));
        final changed = mutated((p) => p['words'][0]['translation'] = '改动');
        final result = await importer.importPackage(load(changed));
        expect(result, isA<Failure<SeedImportReceipt>>());
        final error = (result as Failure<SeedImportReceipt>).error;
        expect(error.kind, FailureKind.conflict);
        expect(error.messageKey, 'seed.version_payload_changed');
        final row = await database
            .customSelect("SELECT translation FROM words WHERE id = 'word-1'")
            .getSingle();
        expect(row.read<String>('translation'), 'TEST_ONLY 释义');
      },
    );

    test(
      'new version may not rewrite an existing stable ID; nothing is added',
      () async {
        await seedProgress();
        await importer.importPackage(load(validPackage()));
        final before = await learningRows();
        final v2 = mutated((p) {
          p['version'] = 2;
          p['words'][0]['definition'] = 'rewritten definition';
          (p['words'] as List).add({
            'id': 'word-3',
            'word': 'gamma',
            'normalizedWord': 'gamma',
            'definition': 'TEST_ONLY definition',
            'translation': 'TEST_ONLY 释义三',
            'reviewStatus': 'approved',
            'sourceIds': ['src-1'],
          });
        });
        final result = await importer.importPackage(load(v2));
        expect(
          (result as Failure<SeedImportReceipt>).error.messageKey,
          'seed.existing_content_changed',
        );
        expect(await count('words'), 2);
        expect(await count('seed_imports'), 1);
        expect(await learningRows(), before);
      },
    );

    test(
      'new version adds content additively and keeps progress identical',
      () async {
        await seedProgress();
        await importer.importPackage(load(validPackage()));
        final before = await learningRows();
        final v2 = mutated((p) {
          p['version'] = 2;
          (p['words'] as List).add({
            'id': 'word-3',
            'word': 'gamma',
            'normalizedWord': 'gamma',
            'definition': 'TEST_ONLY definition',
            'translation': 'TEST_ONLY 释义三',
            'reviewStatus': 'approved',
            'sourceIds': ['src-1'],
          });
          (p['components'] as List).add({
            'wordId': 'word-3',
            'componentType': 'root',
            'componentId': 'root-1',
            'role': 'root',
            'reviewStatus': 'approved',
            'sourceIds': ['src-1'],
          });
        });
        final result = await importer.importPackage(load(v2));
        expect(result, isA<Success<SeedImportReceipt>>());
        expect(await count('words'), 3);
        expect(await count('word_components'), 3);
        expect(await count('seed_imports'), 2);
        expect(await learningRows(), before);
      },
    );

    test('downgrade is rejected', () async {
      await importer.importPackage(load(mutated((p) => p['version'] = 2)));
      final result = await importer.importPackage(load(validPackage()));
      expect(
        (result as Failure<SeedImportReceipt>).error.messageKey,
        'seed.downgrade_rejected',
      );
      expect(await count('seed_imports'), 1);
    });

    test(
      'a failure part-way through rolls back every table and the receipt',
      () async {
        await seedProgress();
        final before = await learningRows();
        // Examples are written last, after roots, words and components.
        await database.customStatement(
          "CREATE TRIGGER fail_example BEFORE INSERT ON examples BEGIN SELECT RAISE(ABORT, 'test failure'); END",
        );
        final result = await importer.importPackage(load(validPackage()));
        expect(result, isA<Failure<SeedImportReceipt>>());
        expect(
          (result as Failure<SeedImportReceipt>).error.kind,
          FailureKind.storage,
        );
        for (final table in [
          'roots',
          'affixes',
          'words',
          'word_components',
          'examples',
          'seed_imports',
        ]) {
          expect(await count(table), 0, reason: table);
        }
        expect(await learningRows(), before);

        await database.customStatement('DROP TRIGGER fail_example');
        final retry = await importer.importPackage(load(validPackage()));
        expect(
          (retry as Success<SeedImportReceipt>).value.alreadyImported,
          isFalse,
        );
        expect(await count('words'), 2);
      },
    );

    test(
      'importer independently refuses unreviewed or dangling packages',
      () async {
        final unreviewed = SeedPackage(
          packageId: 'x',
          version: 1,
          reviewedBy: 'r',
          reviewReference: 'ref',
          reviewedAt: clock,
          approvedForRedistribution: false,
          roots: load(validPackage()).roots,
        );
        final valid = load(validPackage());
        final broken = SeedPackage(
          packageId: 'x',
          version: 1,
          reviewedBy: 'r',
          reviewReference: 'ref',
          reviewedAt: clock,
          approvedForRedistribution: true,
          roots: valid.roots,
          words: valid.words,
          examples: [
            ExampleSentence(
              id: 'orphan',
              wordId: 'missing',
              sentence: 'TEST_ONLY',
              sources: valid.words.first.sources,
            ),
          ],
        );
        for (final package in [unreviewed, broken]) {
          final result = await importer.importPackage(package);
          expect(result, isA<Failure<SeedImportReceipt>>());
          expect(
            (result as Failure<SeedImportReceipt>).error.kind,
            FailureKind.validation,
          );
        }
        expect(await count('roots'), 0);
        expect(await count('seed_imports'), 0);
      },
    );

    test('importer independently rejects CC BY / CC BY-SA sources without attributionText', () async {
      final ccByWithoutAttribution = SourceRef(
        id: 'src-cc',
        title: 'TEST_ONLY',
        url: 'https://example.invalid/cc',
        licenseName: 'CC BY-SA 4.0',
      );
      final package = SeedPackage(
        packageId: 'cc-test',
        version: 1,
        reviewedBy: 'r',
        reviewReference: 'ref',
        reviewedAt: clock,
        approvedForRedistribution: true,
        roots: [
          Root(
            id: 'r-cc',
            lemma: 'TEST_ONLY',
            displayForm: 'TEST_ONLY',
            language: 'la',
            meaning: 'TEST_ONLY',
            verificationStatus: VerificationStatus.verified,
            sources: [ccByWithoutAttribution],
          ),
        ],
      );
      final result = await importer.importPackage(package);
      expect(result, isA<Failure<SeedImportReceipt>>());
      final error = (result as Failure<SeedImportReceipt>).error;
      expect(error.kind, FailureKind.validation);
      expect(error.messageKey, 'seed.attribution_required');
      expect(await count('roots'), 0);
      expect(await count('seed_imports'), 0);
    });
  });
}

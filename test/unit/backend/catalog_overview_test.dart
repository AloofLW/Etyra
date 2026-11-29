import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/shared/application/get_catalog_overview.dart';
import 'package:etyra/features/shared/data/drift_content_repository.dart';
import 'package:etyra/features/shared/data/in_memory_content_repository.dart';
import 'package:etyra/features/shared/domain/catalog_overview.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter_test/flutter_test.dart';

Root _root(String id) => Root(
  id: id,
  lemma: 'TEST_ONLY',
  displayForm: 'TEST_ONLY',
  language: 'TEST_ONLY',
  meaning: 'TEST_ONLY',
  verificationStatus: VerificationStatus.unverified,
  sources: const [],
);

Word _word(String id) => Word(
  id: id,
  word: 'TEST_ONLY',
  normalizedWord: 'test_only',
  definition: 'TEST_ONLY',
  sources: const [],
);

void main() {
  group('InMemoryContentRepository CatalogOverview', () {
    test('returns zeros for empty catalog', () async {
      final useCase = GetCatalogOverview(InMemoryContentRepository());
      final result = await useCase();
      expect(result, isA<Success<CatalogOverview>>());
      expect(
        (result as Success<CatalogOverview>).value,
        const CatalogOverview(rootCount: 0, wordCount: 0),
      );
    });

    test('returns exact counts for populated catalog', () async {
      final useCase = GetCatalogOverview(
        InMemoryContentRepository(
          roots: [_root('r1'), _root('r2')],
          words: [_word('w1'), _word('w2'), _word('w3')],
        ),
      );
      final result = await useCase();
      expect(result, isA<Success<CatalogOverview>>());
      expect(
        (result as Success<CatalogOverview>).value,
        const CatalogOverview(rootCount: 2, wordCount: 3),
      );
    });
  });

  group('DriftContentRepository CatalogOverview', () {
    late AppDatabase database;
    late GetCatalogOverview getCatalogOverview;

    Future<void> insertRoot(String id) => database.customStatement(
      'INSERT INTO roots (id, lemma, display_form, language, meaning, verification_status, source_refs, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, 0, 0)',
      [
        id,
        'TEST_ONLY',
        'TEST_ONLY',
        'TEST_ONLY',
        'TEST_ONLY',
        'unverified',
        '[]',
      ],
    );

    Future<void> insertWord(String id) => database.customStatement(
      'INSERT INTO words (id, word, normalized_word, definition, source_refs) '
      'VALUES (?, ?, ?, ?, ?)',
      [id, 'TEST_ONLY', 'test_only', 'TEST_ONLY', '[]'],
    );

    setUp(() {
      database = AppDatabase(NativeDatabase.memory());
      getCatalogOverview = GetCatalogOverview(DriftContentRepository(database));
    });

    tearDown(() async => database.close());

    test('returns zeros on an empty SQLite database', () async {
      final result = await getCatalogOverview();
      expect(result, isA<Success<CatalogOverview>>());
      expect(
        (result as Success<CatalogOverview>).value,
        const CatalogOverview(rootCount: 0, wordCount: 0),
      );
    });

    test('returns accurate SQL COUNT(*) values as content is added', () async {
      await insertRoot('r1');
      final rootsOnly =
          (await getCatalogOverview() as Success<CatalogOverview>).value;
      expect(rootsOnly, const CatalogOverview(rootCount: 1, wordCount: 0));

      await insertRoot('r2');
      await insertWord('w1');
      await insertWord('w2');
      await insertWord('w3');
      final populated =
          (await getCatalogOverview() as Success<CatalogOverview>).value;
      expect(populated, const CatalogOverview(rootCount: 2, wordCount: 3));
    });

    test('maps database read errors to a stable storage failure', () async {
      await database.customStatement('DROP TABLE words');
      final result = await getCatalogOverview();
      expect(result, isA<Failure<CatalogOverview>>());
      final error = (result as Failure<CatalogOverview>).error;
      expect(error.kind, FailureKind.storage);
      expect(error.messageKey, 'storage.read_failed');
    });
  });
}

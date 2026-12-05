import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/shared/data/content_mapper.dart';
import 'package:etyra/features/shared/data/cursor_codec.dart';
import 'package:etyra/features/shared/data/drift_content_repository.dart';
import 'package:etyra/features/shared/data/in_memory_content_repository.dart';
import 'package:etyra/features/shared/domain/page.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/words/application/word_queries.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:etyra/features/words/domain/word_repository.dart';
import 'package:flutter_test/flutter_test.dart';

T _value<T>(Result<T> result) {
  expect(result, isA<Success<T>>());
  return (result as Success<T>).value;
}

DomainFailure _failure<T>(Result<T> result, FailureKind kind) {
  expect(result, isA<Failure<T>>());
  final error = (result as Failure<T>).error;
  expect(error.kind, kind);
  return error;
}

Word _word({
  required String id,
  required String word,
  required String normalizedWord,
  String definition = 'TEST_ONLY definition',
}) => Word(
  id: id,
  word: word,
  normalizedWord: normalizedWord,
  definition: definition,
  sources: const [],
);

Future<List<Word>> _drainAll(
  WordRepository repo, {
  String? query,
  required int limit,
}) async {
  final listWords = ListWords(repo);
  final collected = <Word>[];
  String? cursor;
  var guard = 0;
  do {
    guard++;
    expect(guard, lessThan(50), reason: 'pagination did not terminate');
    final Page<Word> page = _value(
      await listWords(query: query, cursor: cursor, limit: limit),
    );
    expect(page.items.length, lessThanOrEqualTo(limit));
    collected.addAll(page.items);
    cursor = page.nextCursor;
  } while (cursor != null);
  return collected;
}

void main() {
  // Deliberately give alphabetically earlier words larger hash-like IDs and
  // include duplicate normalizedWord entries plus adjacent prefixes so keyset
  // pagination cannot pass by accident.
  final sampleWords = [
    _word(
      id: 'vocab-ff01',
      word: 'able',
      normalizedWord: 'able',
      definition: 'having skill to act',
    ),
    _word(
      id: 'vocab-aa99',
      word: 'zebra',
      normalizedWord: 'zebra',
      definition: 'striped animal',
    ),
    _word(
      id: 'vocab-c300',
      word: 'Act',
      normalizedWord: 'act',
      definition: 'to do something (sense 3)',
    ),
    _word(
      id: 'vocab-c100',
      word: 'act',
      normalizedWord: 'act',
      definition: 'a deed (sense 1)',
    ),
    _word(
      id: 'vocab-c200',
      word: 'act',
      normalizedWord: 'act',
      definition: 'a law or statute (sense 2)',
    ),
    _word(
      id: 'vocab-0001',
      word: 'action',
      normalizedWord: 'action',
      definition: 'process of acting',
    ),
    _word(
      id: 'vocab-9999',
      word: 'actor',
      normalizedWord: 'actor',
      definition: 'person who performs',
    ),
    _word(
      id: 'vocab-5000',
      word: 'actual',
      normalizedWord: 'actual',
      definition: 'existing in fact',
    ),
    _word(
      id: 'vocab-0100',
      word: 'benefit',
      normalizedWord: 'benefit',
      definition: 'an advantage gained',
    ),
  ];

  // Expected strict (normalized_word ASC, id ASC) order.
  final expectedIds = [
    'vocab-ff01', // able
    'vocab-c100', // act (1)
    'vocab-c200', // act (2)
    'vocab-c300', // act (3)
    'vocab-0001', // action (note id < act ids!)
    'vocab-9999', // actor
    'vocab-5000', // actual
    'vocab-0100', // benefit
    'vocab-aa99', // zebra
  ];

  Future<AppDatabase> seededDb(List<Word> words) async {
    final db = AppDatabase(NativeDatabase.memory());
    const mapper = ContentMapper();
    for (final w in words) {
      await db.customStatement(
        'INSERT INTO words (id, word, normalized_word, part_of_speech, definition, translation, pronunciation_ref, source_refs) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          w.id,
          w.word,
          w.normalizedWord,
          w.partOfSpeech,
          w.definition,
          w.translation,
          w.pronunciationRef,
          mapper.sourcesToJson(w.sources),
        ],
      );
    }
    return db;
  }

  void runSharedSuite(
    String label,
    Future<(WordRepository, Future<void> Function())> Function(List<Word>) open,
  ) {
    group(label, () {
      test(
        'sorts A-Z by (normalized_word ASC, id ASC) across all page sizes',
        () async {
          final (repo, close) = await open(sampleWords);
          addTearDown(close);

          for (final limit in [1, 2, 3, 4, 9, 30]) {
            final all = await _drainAll(repo, limit: limit);
            expect(
              all.map((w) => w.id).toList(),
              expectedIds,
              reason: 'limit=$limit',
            );
            // Verify no duplicates and exact length.
            expect(all.map((w) => w.id).toSet().length, expectedIds.length);
          }
        },
      );

      test('paginates filtered query without skips or duplicates', () async {
        final (repo, close) = await open(sampleWords);
        addTearDown(close);

        // Matches: able ("act" in definition), act x3, action, actor, actual
        final expectedActIds = [
          'vocab-ff01', // able (definition contains 'act')
          'vocab-c100', // act
          'vocab-c200', // act
          'vocab-c300', // act
          'vocab-0001', // action
          'vocab-9999', // actor
          'vocab-5000', // actual
        ];

        for (final limit in [1, 2, 3]) {
          final all = await _drainAll(repo, query: '  ACT ', limit: limit);
          expect(
            all.map((w) => w.id).toList(),
            expectedActIds,
            reason: 'query ACT limit=$limit',
          );
        }

        final noMatches = await _drainAll(
          repo,
          query: 'nonexistent-term',
          limit: 5,
        );
        expect(noMatches, isEmpty);
      });

      test('rejects mismatched query, cross-scope, legacy v1, malformed cursors, and invalid limit', () async {
        final (repo, close) = await open(sampleWords);
        addTearDown(close);

        final first = _value(await repo.listWords(query: 'act', limit: 2));
        expect(first.nextCursor, isNotNull);

        // Changed query with cursor from 'act'.
        expect(
          _failure(
            await repo.listWords(query: 'ben', cursor: first.nextCursor),
            FailureKind.validation,
          ).messageKey,
          'pagination.invalid_cursor',
        );

        // Legacy v1 single-key cursor rejected by composite decoder.
        const codec = CursorCodec();
        final v1WordsCursor = codec.encode('words', '', 'vocab-c100');
        expect(
          _failure(
            await repo.listWords(cursor: v1WordsCursor),
            FailureKind.validation,
          ).messageKey,
          'pagination.invalid_cursor',
        );

        // Cross-scope composite cursor rejected.
        final wrongScopeCursor = codec.encodeComposite(
          'roots',
          '',
          'act',
          'vocab-c100',
        );
        expect(
          _failure(
            await repo.listWords(cursor: wrongScopeCursor),
            FailureKind.validation,
          ).messageKey,
          'pagination.invalid_cursor',
        );

        // Malformed cursor and non-positive limit.
        expect(
          _failure(
            await repo.listWords(cursor: 'not-valid-base64!'),
            FailureKind.validation,
          ).messageKey,
          'pagination.invalid_cursor',
        );
        expect(
          _failure(
            await repo.listWords(limit: 0),
            FailureKind.validation,
          ).messageKey,
          'pagination.invalid_limit',
        );
      });
    });
  }

  runSharedSuite('DriftContentRepository.listWords', (words) async {
    final db = await seededDb(words);
    return (DriftContentRepository(db), db.close);
  });

  runSharedSuite('InMemoryContentRepository.listWords', (words) async {
    return (InMemoryContentRepository(words: words), () async {});
  });

  test(
    'Drift and InMemory produce identical pages and nextCursor tokens',
    () async {
      final db = await seededDb(sampleWords);
      addTearDown(db.close);
      final drift = DriftContentRepository(db);
      final memory = InMemoryContentRepository(words: sampleWords);

      String? cursor;
      do {
        final dPage = _value(
          await drift.listWords(query: 'act', cursor: cursor, limit: 2),
        );
        final mPage = _value(
          await memory.listWords(query: 'act', cursor: cursor, limit: 2),
        );
        expect(
          dPage.items.map((w) => w.id).toList(),
          mPage.items.map((w) => w.id).toList(),
        );
        expect(dPage.nextCursor, mPage.nextCursor);
        cursor = dPage.nextCursor;
      } while (cursor != null);
    },
  );
}

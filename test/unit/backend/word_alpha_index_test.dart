import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/shared/data/content_mapper.dart';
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

Future<List<Word>> _drainByInitial(
  WordIndexRepository repo, {
  String? startsWith,
  String? query,
  required int limit,
}) async {
  final useCase = ListWordsByInitial(repo);
  final collected = <Word>[];
  String? cursor;
  var guard = 0;
  do {
    guard++;
    expect(guard, lessThan(50));
    final Page<Word> page = _value(
      await useCase(
        query: query,
        startsWith: startsWith,
        cursor: cursor,
        limit: limit,
      ),
    );
    expect(page.items.length, lessThanOrEqualTo(limit));
    collected.addAll(page.items);
    cursor = page.nextCursor;
  } while (cursor != null);
  return collected;
}

void main() {
  final sampleWords = [
    _word(
      id: 'w-a-able',
      word: 'able',
      normalizedWord: 'able',
      definition: 'capable of acting',
    ),
    _word(
      id: 'w-a-act-2',
      word: 'act',
      normalizedWord: 'act',
      definition: 'a statute',
    ),
    _word(
      id: 'w-a-act-1',
      word: 'act',
      normalizedWord: 'act',
      definition: 'a deed',
    ),
    _word(
      id: 'w-a-action',
      word: 'action',
      normalizedWord: 'action',
      definition: 'process of acting',
    ),
    _word(
      id: 'w-b-benefit',
      word: 'benefit',
      normalizedWord: 'benefit',
      definition: 'an advantage',
    ),
    _word(
      id: 'w-z-zone',
      word: 'zone',
      normalizedWord: 'zone',
      definition: 'a region or area',
    ),
    _word(
      id: 'w-z-zebra',
      word: 'zebra',
      normalizedWord: 'zebra',
      definition: 'striped animal',
    ),
    // Boundary/non-ASCII rows to verify 'z' upper bound '{' and A-Z filtering.
    _word(
      id: 'w-brace',
      word: '{brace',
      normalizedWord: '{brace',
      definition: 'curly brace boundary',
    ),
    _word(
      id: 'w-digit',
      word: '3d',
      normalizedWord: '3d',
      definition: 'three dimensional',
    ),
    _word(
      id: 'w-accent',
      word: 'élan',
      normalizedWord: 'élan',
      definition: 'energy and style',
    ),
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
    Future<(WordRepository, WordIndexRepository, Future<void> Function())>
    Function(List<Word>)
    open,
  ) {
    group(label, () {
      test('listWordInitialLetters returns empty list and empty page on empty catalog', () async {
        final (_, emptyIndex, closeEmpty) = await open(const []);
        addTearDown(closeEmpty);
        expect(_value(await ListWordInitialLetters(emptyIndex)()), isEmpty);
        final emptyPage = _value(
          await ListWordsByInitial(emptyIndex)(startsWith: 'A'),
        );
        expect(emptyPage.items, isEmpty);
        expect(emptyPage.nextCursor, isNull);
      });

      test('listWordInitialLetters returns sorted A-Z letters on populated catalog', () async {
        final (_, index, close) = await open(sampleWords);
        addTearDown(close);
        expect(_value(await ListWordInitialLetters(index)()), ['A', 'B', 'Z']);
      });

      test('normalizes uppercase/lowercase startsWith and handles z upper bound accurately', () async {
        final (wordRepo, index, close) = await open(sampleWords);
        addTearDown(close);

        // 'A' and 'a' return identical results and nextCursor.
        final upperA = _value(
          await ListWords(wordRepo, indexRepository: index)(
            startsWith: 'A',
            limit: 2,
          ),
        );
        final lowerA = _value(
          await ListWordsByInitial(index)(startsWith: 'a', limit: 2),
        );
        expect(upperA.items.map((w) => w.id).toList(), [
          'w-a-able',
          'w-a-act-1',
        ]);
        expect(
          lowerA.items.map((w) => w.id).toList(),
          upperA.items.map((w) => w.id).toList(),
        );
        expect(upperA.nextCursor, lowerA.nextCursor);

        // Full pagination of 'A' across small limits (duplicate normalizedWord 'act').
        for (final limit in [1, 2, 3, 10]) {
          final allA = await _drainByInitial(
            index,
            startsWith: 'A',
            limit: limit,
          );
          expect(allA.map((w) => w.id).toList(), [
            'w-a-able',
            'w-a-act-1',
            'w-a-act-2',
            'w-a-action',
          ], reason: 'A limit=$limit');
        }

        // 'Z'/'z' includes 'zebra' and 'zone', and NEVER leaks '{brace' or 'élan'.
        final allZ = await _drainByInitial(index, startsWith: 'Z', limit: 1);
        expect(allZ.map((w) => w.id).toList(), ['w-z-zebra', 'w-z-zone']);

        // Present-free letter 'M' returns empty page.
        expect(
          await _drainByInitial(index, startsWith: 'M', limit: 5),
          isEmpty,
        );
      });

      test('combines startsWith and query across multiple pages without skips or duplicates', () async {
        final (_, index, close) = await open(sampleWords);
        addTearDown(close);

        // 'act' matches: able ("acting"), act-1, act-2, action — all under 'a'.
        for (final limit in [1, 2]) {
          final filtered = await _drainByInitial(
            index,
            startsWith: 'a',
            query: '  ACT ',
            limit: limit,
          );
          expect(filtered.map((w) => w.id).toList(), [
            'w-a-able',
            'w-a-act-1',
            'w-a-act-2',
            'w-a-action',
          ]);
        }

        // Query matching only 'benefit' under startsWith 'a' yields empty.
        expect(
          await _drainByInitial(
            index,
            startsWith: 'a',
            query: 'advantage',
            limit: 5,
          ),
          isEmpty,
        );
      });

      test('rejects invalid startsWith values with validation error', () async {
        final (wordRepo, index, close) = await open(sampleWords);
        addTearDown(close);

        for (final bad in [
          '',
          ' ',
          ' a',
          'a ',
          'ab',
          '1',
          '{',
          '[',
          '中',
          'ä',
        ]) {
          expect(
            _failure(
              await ListWordsByInitial(index)(startsWith: bad),
              FailureKind.validation,
            ).messageKey,
            'word.invalid_initial',
            reason: 'ListWordsByInitial bad="$bad"',
          );
          expect(
            _failure(
              await ListWords(wordRepo)(startsWith: bad),
              FailureKind.validation,
            ).messageKey,
            'word.invalid_initial',
            reason: 'ListWords bad="$bad"',
          );
        }
      });

      test('rejects cursors across different startsWith, unfiltered list, or changed query', () async {
        final (_, index, close) = await open(sampleWords);
        addTearDown(close);

        final pageA = _value(
          await ListWordsByInitial(index)(startsWith: 'a', limit: 2),
        );
        expect(pageA.nextCursor, isNotNull);

        // Cursor from 'a' rejected by 'b'.
        expect(
          _failure(
            await ListWordsByInitial(index)(
              startsWith: 'b',
              cursor: pageA.nextCursor,
            ),
            FailureKind.validation,
          ).messageKey,
          'pagination.invalid_cursor',
        );

        // Cursor from 'a' rejected by unfiltered listWords (startsWith: null).
        expect(
          _failure(
            await ListWordsByInitial(index)(cursor: pageA.nextCursor),
            FailureKind.validation,
          ).messageKey,
          'pagination.invalid_cursor',
        );

        // Cursor from unfiltered list rejected by startsWith 'a'.
        final pageAll = _value(await ListWordsByInitial(index)(limit: 2));
        expect(
          _failure(
            await ListWordsByInitial(index)(
              startsWith: 'a',
              cursor: pageAll.nextCursor,
            ),
            FailureKind.validation,
          ).messageKey,
          'pagination.invalid_cursor',
        );

        // Cursor from (startsWith: 'a', query: '') rejected when query changes.
        expect(
          _failure(
            await ListWordsByInitial(index)(
              startsWith: 'a',
              query: 'act',
              cursor: pageA.nextCursor,
            ),
            FailureKind.validation,
          ).messageKey,
          'pagination.invalid_cursor',
        );
      });
    });
  }

  runSharedSuite('DriftContentRepository WordIndexRepository', (words) async {
    final db = await seededDb(words);
    final repo = DriftContentRepository(db);
    return (repo, repo, db.close);
  });

  runSharedSuite('InMemoryContentRepository WordIndexRepository', (
    words,
  ) async {
    final repo = InMemoryContentRepository(words: words);
    return (repo, repo, () async {});
  });

  test(
    'Drift and InMemory produce identical pages, cursors, and initial letters',
    () async {
      final db = await seededDb(sampleWords);
      addTearDown(db.close);
      final drift = DriftContentRepository(db);
      final memory = InMemoryContentRepository(words: sampleWords);

      expect(
        _value(await drift.listWordInitialLetters()),
        _value(await memory.listWordInitialLetters()),
      );

      String? cursor;
      do {
        final dPage = _value(
          await drift.listWordsByInitial(
            startsWith: 'A',
            query: 'act',
            cursor: cursor,
            limit: 2,
          ),
        );
        final mPage = _value(
          await memory.listWordsByInitial(
            startsWith: 'a',
            query: 'ACT',
            cursor: cursor,
            limit: 2,
          ),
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

  test(
    'SQLite query plan uses idx_words_normalized_id for prefix range scan',
    () async {
      final db = await seededDb(sampleWords);
      addTearDown(db.close);

      final plan = await db
          .customSelect(
            "EXPLAIN QUERY PLAN "
            "SELECT * FROM words "
            "WHERE normalized_word >= 'a' AND normalized_word < 'b' "
            'ORDER BY normalized_word ASC, id ASC LIMIT 31',
          )
          .map((r) => r.read<String>('detail'))
          .get();
      expect(
        plan.any((line) => line.contains('idx_words_normalized_id')),
        isTrue,
        reason: 'Query plan was: $plan',
      );
    },
  );
}

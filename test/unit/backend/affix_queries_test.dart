import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/roots/application/affix_queries.dart';
import 'package:etyra/features/roots/domain/affix_repository.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/shared/application/get_catalog_overview.dart';
import 'package:etyra/features/shared/data/drift_content_repository.dart';
import 'package:etyra/features/shared/data/in_memory_content_repository.dart';
import 'package:etyra/features/shared/domain/catalog_overview.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter_test/flutter_test.dart';

T _value<T>(Result<T> result) => switch (result) {
  Success(:final value) => value,
  Failure(:final error) => fail(
    'Expected Success<$T>, got Failure(${error.kind}, ${error.messageKey})',
  ),
};

DomainFailure _failure<T>(Result<T> result, FailureKind expectedKind) =>
    switch (result) {
      Failure(:final error) => (() {
        expect(error.kind, expectedKind);
        return error;
      })(),
      Success(:final value) => fail(
        'Expected Failure($expectedKind), got Success($value)',
      ),
    };

SeedPackage _buildTestPackage() {
  final source = SourceRef(
    id: 'src-wikt-cc-by-sa',
    title: 'English Wiktionary',
    url: 'https://en.wiktionary.org/w/index.php?oldid=123456',
    licenseName: 'CC BY-SA 4.0',
    attributionText: 'Wiktionary Contributors (CC BY-SA 4.0)',
  );

  final roots = [
    Root(
      id: 'root.port',
      lemma: 'port',
      displayForm: 'port-',
      language: 'Latin',
      meaning: 'carry',
      verificationStatus: VerificationStatus.verified,
      sources: [source],
    ),
    Root(
      id: 'root.act',
      lemma: 'act',
      displayForm: 'act-',
      language: 'Latin',
      meaning: 'do',
      verificationStatus: VerificationStatus.verified,
      sources: [source],
    ),
    Root(
      id: 'root.unused',
      lemma: 'duc',
      displayForm: 'duc-',
      language: 'Latin',
      meaning: 'lead',
      verificationStatus: VerificationStatus.verified,
      sources: [source],
    ),
  ];

  final affixes = [
    Affix(
      id: 'affix.other.o',
      form: '-o-',
      kind: AffixKind.other,
      meaning: 'linking vowel',
      verificationStatus: VerificationStatus.verified,
      sources: [source],
    ),
    Affix(
      id: 'affix.prefix.ex',
      form: 'ex-',
      kind: AffixKind.prefix,
      meaning: 'out of',
      verificationStatus: VerificationStatus.verified,
      sources: [source],
    ),
    Affix(
      id: 'affix.prefix.re',
      form: 're-',
      kind: AffixKind.prefix,
      meaning: 'again; back',
      verificationStatus: VerificationStatus.verified,
      sources: [source],
    ),
    Affix(
      id: 'affix.prefix.un',
      form: 'un-',
      kind: AffixKind.prefix,
      meaning: 'not; opposite of',
      verificationStatus: VerificationStatus.verified,
      sources: [source],
    ),
    Affix(
      id: 'affix.suffix.able',
      form: '-able',
      kind: AffixKind.suffix,
      meaning: 'capable of being',
      verificationStatus: VerificationStatus.verified,
      sources: [source],
    ),
    Affix(
      id: 'affix.suffix.tion',
      form: '-tion',
      kind: AffixKind.suffix,
      meaning: 'action or state',
      verificationStatus: VerificationStatus.verified,
      sources: [source],
    ),
  ];

  final words = [
    Word(
      id: 'word.report.b',
      word: 'report',
      normalizedWord: 'report',
      definition: 'give an account (sense 2)',
      translation: '报道',
      sources: [source],
    ),
    Word(
      id: 'word.report.a',
      word: 'report',
      normalizedWord: 'report',
      definition: 'bring back an account',
      translation: '报告',
      sources: [source],
    ),
    Word(
      id: 'word.react',
      word: 'react',
      normalizedWord: 'react',
      definition: 'respond to an action',
      translation: '反应',
      sources: [source],
    ),
    Word(
      id: 'word.export',
      word: 'export',
      normalizedWord: 'export',
      definition: 'send goods abroad',
      translation: '出口',
      sources: [source],
    ),
  ];

  final components = [
    // word.react -> affix.prefix.re + root.act
    WordComponent(
      wordId: 'word.react',
      componentType: ComponentType.affix,
      componentId: 'affix.prefix.re',
      role: ComponentRole.prefix,
      confidence: 0.95,
      sources: [source],
    ),
    WordComponent(
      wordId: 'word.react',
      componentType: ComponentType.root,
      componentId: 'root.act',
      role: ComponentRole.root,
      confidence: 0.98,
      sources: [source],
    ),
    // word.report.a -> affix.prefix.re + root.port
    WordComponent(
      wordId: 'word.report.a',
      componentType: ComponentType.affix,
      componentId: 'affix.prefix.re',
      role: ComponentRole.prefix,
      confidence: 0.92,
      sources: [source],
    ),
    WordComponent(
      wordId: 'word.report.a',
      componentType: ComponentType.root,
      componentId: 'root.port',
      role: ComponentRole.root,
      confidence: 0.96,
      sources: [source],
    ),
    // word.report.b -> affix.prefix.re + root.port
    WordComponent(
      wordId: 'word.report.b',
      componentType: ComponentType.affix,
      componentId: 'affix.prefix.re',
      role: ComponentRole.prefix,
      confidence: 0.90,
      sources: [source],
    ),
    WordComponent(
      wordId: 'word.report.b',
      componentType: ComponentType.root,
      componentId: 'root.port',
      role: ComponentRole.root,
      confidence: 0.90,
      sources: [source],
    ),
    // word.export -> affix.prefix.ex + root.port (unrelated to affix.prefix.re)
    WordComponent(
      wordId: 'word.export',
      componentType: ComponentType.affix,
      componentId: 'affix.prefix.ex',
      role: ComponentRole.prefix,
      confidence: 0.95,
      sources: [source],
    ),
    WordComponent(
      wordId: 'word.export',
      componentType: ComponentType.root,
      componentId: 'root.port',
      role: ComponentRole.root,
      confidence: 0.95,
      sources: [source],
    ),
  ];

  return SeedPackage(
    packageId: 'etyra-affix-test',
    version: 1,
    reviewedBy: 'tester',
    reviewReference: 'TEST-ET14',
    reviewedAt: DateTime.utc(2026, 12, 19),
    approvedForRedistribution: true,
    roots: roots,
    affixes: affixes,
    words: words,
    components: components,
  );
}

void main() {
  test(
    'CatalogOverview defaults affixCount to 0 and supports equality/toString',
    () {
      const legacy = CatalogOverview(rootCount: 2, wordCount: 5);
      const explicitZero = CatalogOverview(
        rootCount: 2,
        wordCount: 5,
        affixCount: 0,
      );
      const withAffixes = CatalogOverview(
        rootCount: 2,
        wordCount: 5,
        affixCount: 3,
      );

      expect(legacy.affixCount, 0);
      expect(legacy, explicitZero);
      expect(legacy.hashCode, explicitZero.hashCode);
      expect(legacy, isNot(withAffixes));
      expect(
        withAffixes.toString(),
        'CatalogOverview(rootCount: 2, wordCount: 5, affixCount: 3)',
      );
    },
  );

  test('empty Drift and InMemory repos return empty affix lists and zero affixCount', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final driftRepo = DriftContentRepository(db);
    final memoryRepo = InMemoryContentRepository();

    for (final (name, repo, overviewRepo) in [
      (
        'drift',
        driftRepo as AffixRepository,
        driftRepo as CatalogOverviewRepository,
      ),
      (
        'memory',
        memoryRepo as AffixRepository,
        memoryRepo as CatalogOverviewRepository,
      ),
    ]) {
      final page = _value(await ListAffixes(repo)());
      expect(page.items, isEmpty, reason: name);
      expect(page.nextCursor, isNull, reason: name);

      final overview = _value(await GetCatalogOverview(overviewRepo)());
      expect(
        overview,
        const CatalogOverview(rootCount: 0, wordCount: 0, affixCount: 0),
        reason: name,
      );

      expect(
        _failure(
          await GetAffixDetail(repo)('affix.missing'),
          FailureKind.notFound,
        ).messageKey,
        'affix.not_found',
        reason: name,
      );
    }
  });

  test('Drift and InMemory AffixRepository share 100% parity on filtering, search, pagination, cursor scoping, detail, and overview', () async {
    final pkg = _buildTestPackage();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    _value(
      await SeedImporter(
        db,
        clock: () => DateTime.utc(2026, 12, 19),
      ).importPackage(pkg),
    );

    final driftRepo = DriftContentRepository(db);
    final memoryRepo = InMemoryContentRepository(
      roots: pkg.roots,
      affixes: pkg.affixes,
      words: pkg.words,
      components: pkg.components,
    );

    // 1. CatalogOverview reflects imported affixCount accurately.
    final driftOverview = _value(await GetCatalogOverview(driftRepo)());
    final memOverview = _value(await GetCatalogOverview(memoryRepo)());
    expect(
      driftOverview,
      const CatalogOverview(rootCount: 3, wordCount: 4, affixCount: 6),
    );
    expect(memOverview, driftOverview);

    // 2. Unfiltered pagination by id ASC (limit: 2) -> exact cursor & item parity.
    final driftAll = <String>[];
    final memAll = <String>[];
    String? driftCursor;
    String? memCursor;
    do {
      final dPage = _value(
        await ListAffixes(driftRepo)(cursor: driftCursor, limit: 2),
      );
      final mPage = _value(
        await ListAffixes(memoryRepo)(cursor: memCursor, limit: 2),
      );
      expect(
        dPage.items.map((a) => a.id).toList(),
        mPage.items.map((a) => a.id).toList(),
      );
      expect(dPage.nextCursor, mPage.nextCursor);
      driftAll.addAll(dPage.items.map((a) => a.id));
      memAll.addAll(mPage.items.map((a) => a.id));
      driftCursor = dPage.nextCursor;
      memCursor = mPage.nextCursor;
    } while (driftCursor != null);

    expect(driftAll, [
      'affix.other.o',
      'affix.prefix.ex',
      'affix.prefix.re',
      'affix.prefix.un',
      'affix.suffix.able',
      'affix.suffix.tion',
    ]);
    expect(memAll, driftAll);

    // 3. Kind filtering (prefix / suffix / other) + query search parity.
    for (final (kind, expectedIds) in [
      (
        AffixKind.prefix,
        ['affix.prefix.ex', 'affix.prefix.re', 'affix.prefix.un'],
      ),
      (AffixKind.suffix, ['affix.suffix.able', 'affix.suffix.tion']),
      (AffixKind.other, ['affix.other.o']),
    ]) {
      final dPage = _value(await ListAffixes(driftRepo)(kind: kind));
      final mPage = _value(await ListAffixes(memoryRepo)(kind: kind));
      expect(dPage.items.map((a) => a.id).toList(), expectedIds);
      expect(mPage.items.map((a) => a.id).toList(), expectedIds);
    }

    // Case-insensitive, whitespace-trimmed search across form & meaning.
    for (final (query, expectedIds) in [
      ('  RE- ', ['affix.prefix.re']),
      ('AGAIN', ['affix.prefix.re']),
      ('ACTION', ['affix.suffix.tion']),
      ('not', ['affix.prefix.un']),
      ('zzzz', <String>[]),
    ]) {
      final dPage = _value(await ListAffixes(driftRepo)(query: query));
      final mPage = _value(await ListAffixes(memoryRepo)(query: query));
      expect(dPage.items.map((a) => a.id).toList(), expectedIds, reason: query);
      expect(mPage.items.map((a) => a.id).toList(), expectedIds, reason: query);
    }

    // 4. Cursor scoping & validation errors match across Drift and InMemory.
    final prefixPage1 = _value(
      await ListAffixes(driftRepo)(kind: AffixKind.prefix, limit: 1),
    );
    expect(prefixPage1.items.single.id, 'affix.prefix.ex');
    final prefixCursor = prefixPage1.nextCursor!;

    final allPage1 = _value(await ListAffixes(driftRepo)(limit: 1));
    final allCursor = allPage1.nextCursor!;

    final queryPage1 = _value(
      await ListAffixes(driftRepo)(query: 'a', limit: 1),
    );
    final queryCursor = queryPage1.nextCursor!;

    for (final (name, repo) in [
      ('drift', driftRepo as AffixRepository),
      ('memory', memoryRepo as AffixRepository),
    ]) {
      // limit <= 0
      expect(
        _failure(
          await ListAffixes(repo)(limit: 0),
          FailureKind.validation,
        ).messageKey,
        'pagination.invalid_limit',
        reason: name,
      );
      expect(
        _failure(
          await ListAffixes(repo)(limit: -5),
          FailureKind.validation,
        ).messageKey,
        'pagination.invalid_limit',
        reason: name,
      );

      // AffixKind.unknown
      expect(
        _failure(
          await ListAffixes(repo)(kind: AffixKind.unknown),
          FailureKind.validation,
        ).messageKey,
        'affix.invalid_kind',
        reason: name,
      );

      // Cross-kind cursor rejected (prefix cursor used for suffix or null kind).
      expect(
        _failure(
          await ListAffixes(repo)(kind: AffixKind.suffix, cursor: prefixCursor),
          FailureKind.validation,
        ).messageKey,
        'pagination.invalid_cursor',
        reason: '$name cross-kind suffix',
      );
      expect(
        _failure(
          await ListAffixes(repo)(cursor: prefixCursor),
          FailureKind.validation,
        ).messageKey,
        'pagination.invalid_cursor',
        reason: '$name cross-kind null',
      );
      expect(
        _failure(
          await ListAffixes(repo)(kind: AffixKind.prefix, cursor: allCursor),
          FailureKind.validation,
        ).messageKey,
        'pagination.invalid_cursor',
        reason: '$name null->prefix',
      );

      // Cross-query cursor rejected.
      expect(
        _failure(
          await ListAffixes(repo)(query: 'e', cursor: queryCursor),
          FailureKind.validation,
        ).messageKey,
        'pagination.invalid_cursor',
        reason: '$name cross-query',
      );

      // Corrupted cursor rejected.
      expect(
        _failure(
          await ListAffixes(repo)(cursor: 'not-valid-base64!!!'),
          FailureKind.validation,
        ).messageKey,
        'pagination.invalid_cursor',
        reason: '$name corrupted',
      );

      // Valid prefix cursor advances cleanly to page 2.
      final p2 = _value(
        await ListAffixes(repo)(
          kind: AffixKind.prefix,
          cursor: prefixCursor,
          limit: 2,
        ),
      );
      expect(p2.items.map((a) => a.id).toList(), [
        'affix.prefix.re',
        'affix.prefix.un',
      ], reason: name);
      expect(p2.nextCursor, isNull, reason: name);
    }

    // 5. getAffixDetail aggregation, deterministic ordering, and not_found.
    final driftDetail = _value(
      await GetAffixDetail(driftRepo)('affix.prefix.re'),
    );
    final memDetail = _value(
      await GetAffixDetail(memoryRepo)('affix.prefix.re'),
    );

    for (final (name, detail) in [
      ('drift', driftDetail),
      ('memory', memDetail),
    ]) {
      expect(detail.affix.id, 'affix.prefix.re', reason: name);
      expect(detail.affix.form, 're-', reason: name);
      expect(detail.affix.kind, AffixKind.prefix, reason: name);
      // Words sorted by normalized_word ASC, id ASC ('react' < 'report.a' < 'report.b').
      expect(detail.words.map((w) => w.id).toList(), [
        'word.react',
        'word.report.a',
        'word.report.b',
      ], reason: name);
      // Roots sorted by id ASC ('root.act' < 'root.port'; excludes unrelated 'root.unused').
      expect(detail.roots.map((r) => r.id).toList(), [
        'root.act',
        'root.port',
      ], reason: name);
      // All components for the 3 linked words sorted by (word_id, component_type, component_id, role).
      expect(
        detail.components
            .map(
              (c) =>
                  (c.wordId, c.componentType.name, c.componentId, c.role.name),
            )
            .toList(),
        [
          ('word.react', 'affix', 'affix.prefix.re', 'prefix'),
          ('word.react', 'root', 'root.act', 'root'),
          ('word.report.a', 'affix', 'affix.prefix.re', 'prefix'),
          ('word.report.a', 'root', 'root.port', 'root'),
          ('word.report.b', 'affix', 'affix.prefix.re', 'prefix'),
          ('word.report.b', 'root', 'root.port', 'root'),
        ],
        reason: name,
      );
    }

    // Affix with zero linked words returns empty words/roots/components cleanly.
    final driftEmptyDetail = _value(
      await GetAffixDetail(driftRepo)('affix.suffix.able'),
    );
    final memEmptyDetail = _value(
      await GetAffixDetail(memoryRepo)('affix.suffix.able'),
    );
    expect(driftEmptyDetail.words, isEmpty);
    expect(driftEmptyDetail.roots, isEmpty);
    expect(driftEmptyDetail.components, isEmpty);
    expect(memEmptyDetail.words, isEmpty);
    expect(memEmptyDetail.roots, isEmpty);
    expect(memEmptyDetail.components, isEmpty);

    // Nonexistent affix -> NotFound('affix.not_found').
    expect(
      _failure(
        await GetAffixDetail(driftRepo)('affix.nonexistent'),
        FailureKind.notFound,
      ).messageKey,
      'affix.not_found',
    );
    expect(
      _failure(
        await GetAffixDetail(memoryRepo)('affix.nonexistent'),
        FailureKind.notFound,
      ).messageKey,
      'affix.not_found',
    );
  });
}

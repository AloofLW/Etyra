import '../../roots/domain/affix_repository.dart';
import '../../roots/domain/root.dart';
import '../../roots/domain/root_repository.dart';
import '../../words/domain/word.dart';
import '../../words/domain/word_detail.dart';
import '../../words/domain/word_repository.dart';
import '../domain/catalog_overview.dart';
import '../domain/content_types.dart';
import '../domain/page.dart';
import '../domain/result.dart';
import 'cursor_codec.dart';

/// Explicitly ephemeral fake for presentation development. No built-in content.
final class InMemoryContentRepository
    implements
        RootRepository,
        AffixRepository,
        WordRepository,
        CatalogOverviewRepository,
        WordIndexRepository {
  InMemoryContentRepository({
    Iterable<Root> roots = const [],
    Iterable<Affix> affixes = const [],
    Iterable<Word> words = const [],
    Iterable<WordComponent> components = const [],
    Iterable<ExampleSentence> examples = const [],
  }) : roots = List.unmodifiable(roots),
       affixes = List.unmodifiable(affixes),
       words = List.unmodifiable(words),
       components = List.unmodifiable(components),
       examples = List.unmodifiable(examples);
  final List<Root> roots;
  final List<Affix> affixes;
  final List<Word> words;
  final List<WordComponent> components;
  final List<ExampleSentence> examples;
  static const _codec = CursorCodec();

  @override
  Future<Result<CatalogOverview>> getCatalogOverview() async => Success(
    CatalogOverview(
      rootCount: roots.length,
      wordCount: words.length,
      affixCount: affixes.length,
    ),
  );

  @override
  Future<Result<Page<Root>>> listRoots({
    String? query,
    String? cursor,
    int limit = 30,
  }) async {
    final q = (query ?? '').trim().toLowerCase();
    return _page(
      roots.where(
        (r) => '${r.lemma} ${r.displayForm} ${r.meaning}'
            .toLowerCase()
            .contains(q),
      ),
      (r) => r.id,
      'roots',
      q,
      cursor,
      limit,
    );
  }

  @override
  Future<Result<Page<Affix>>> listAffixes({
    String? query,
    AffixKind? kind,
    String? cursor,
    int limit = 30,
  }) async {
    if (limit <= 0) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'pagination.invalid_limit'),
      );
    }
    if (kind == AffixKind.unknown) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'affix.invalid_kind'),
      );
    }
    final q = (query ?? '').trim().toLowerCase();
    final scope = kind == null ? 'affixes' : 'affixes:${kind.name}';
    return _page(
      affixes.where((a) {
        if (kind != null && a.kind != kind) return false;
        if (q.isEmpty) return true;
        return '${a.form} ${a.meaning}'.toLowerCase().contains(q);
      }),
      (a) => a.id,
      scope,
      q,
      cursor,
      limit,
    );
  }

  @override
  Future<Result<AffixDetail>> getAffixDetail(String affixId) async {
    final matches = affixes.where((a) => a.id == affixId);
    if (matches.isEmpty) {
      return const Failure(
        DomainFailure(FailureKind.notFound, 'affix.not_found'),
      );
    }
    final wordIds = components
        .where(
          (c) =>
              c.componentType == ComponentType.affix &&
              c.componentId == affixId,
        )
        .map((c) => c.wordId)
        .toSet();
    final relatedWords = words.where((w) => wordIds.contains(w.id)).toList()
      ..sort((a, b) {
        final byWord = a.normalizedWord.compareTo(b.normalizedWord);
        return byWord != 0 ? byWord : a.id.compareTo(b.id);
      });
    final relatedComponents =
        components.where((c) => wordIds.contains(c.wordId)).toList()
          ..sort((a, b) {
            final byWord = a.wordId.compareTo(b.wordId);
            if (byWord != 0) return byWord;
            final byType = a.componentType.name.compareTo(b.componentType.name);
            if (byType != 0) return byType;
            final byComp = a.componentId.compareTo(b.componentId);
            return byComp != 0 ? byComp : a.role.name.compareTo(b.role.name);
          });
    final rootIds = relatedComponents
        .where((c) => c.componentType == ComponentType.root)
        .map((c) => c.componentId)
        .toSet();
    final relatedRoots = roots.where((r) => rootIds.contains(r.id)).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    return Success(
      AffixDetail(
        affix: matches.first,
        words: relatedWords,
        roots: relatedRoots,
        components: relatedComponents,
      ),
    );
  }

  @override
  Future<Result<Page<Word>>> listWords({
    String? query,
    String? cursor,
    int limit = 30,
  }) => listWordsByInitial(query: query, cursor: cursor, limit: limit);

  @override
  Future<Result<Page<Word>>> listWordsByInitial({
    String? query,
    String? startsWith,
    String? cursor,
    int limit = 30,
  }) async {
    if (limit <= 0) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'pagination.invalid_limit'),
      );
    }
    String? prefix;
    if (startsWith != null) {
      prefix = normalizeWordInitial(startsWith);
      if (prefix == null) {
        return const Failure(
          DomainFailure(FailureKind.validation, 'word.invalid_initial'),
        );
      }
    }
    final q = (query ?? '').trim().toLowerCase();
    final scope = prefix == null ? 'words' : 'words:$prefix';
    final (String, String)? after;
    try {
      after = _codec.decodeComposite(cursor, scope, q);
    } on FormatException {
      return const Failure(
        DomainFailure(FailureKind.validation, 'pagination.invalid_cursor'),
      );
    }
    final upperBound = prefix == null
        ? null
        : String.fromCharCode(prefix.codeUnitAt(0) + 1);
    final items =
        words.where((w) {
          if (prefix != null) {
            if (w.normalizedWord.compareTo(prefix) < 0 ||
                w.normalizedWord.compareTo(upperBound!) >= 0) {
              return false;
            }
          }
          if (q.isNotEmpty) {
            final text = '${w.word} ${w.normalizedWord} ${w.definition}'
                .toLowerCase();
            if (!text.contains(q)) return false;
          }
          if (after == null) return true;
          final byWord = w.normalizedWord.compareTo(after.$1);
          return byWord > 0 || (byWord == 0 && w.id.compareTo(after.$2) > 0);
        }).toList()..sort((a, b) {
          final byWord = a.normalizedWord.compareTo(b.normalizedWord);
          return byWord != 0 ? byWord : a.id.compareTo(b.id);
        });
    final page = items.take(limit).toList();
    return Success(
      Page(
        items: page,
        nextCursor: items.length > limit
            ? _codec.encodeComposite(
                scope,
                q,
                page.last.normalizedWord,
                page.last.id,
              )
            : null,
      ),
    );
  }

  @override
  Future<Result<List<String>>> listWordInitialLetters() async {
    final letters = <String>{};
    for (final w in words) {
      if (w.normalizedWord.isEmpty) continue;
      final code = w.normalizedWord.codeUnitAt(0);
      if (code >= 0x61 && code <= 0x7A) {
        letters.add(String.fromCharCode(code - 0x20));
      }
    }
    final sorted = letters.toList()..sort();
    return Success(List.unmodifiable(sorted));
  }

  Result<Page<T>> _page<T>(
    Iterable<T> values,
    String Function(T) id,
    String scope,
    String query,
    String? cursor,
    int limit,
  ) {
    if (limit <= 0) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'pagination.invalid_limit'),
      );
    }
    try {
      final after = _codec.decode(cursor, scope, query);
      final items =
          values
              .where((v) => after == null || id(v).compareTo(after) > 0)
              .toList()
            ..sort((a, b) => id(a).compareTo(id(b)));
      final page = items.take(limit).toList();
      return Success(
        Page(
          items: page,
          nextCursor: items.length > limit
              ? _codec.encode(scope, query, id(page.last))
              : null,
        ),
      );
    } on FormatException {
      return const Failure(
        DomainFailure(FailureKind.validation, 'pagination.invalid_cursor'),
      );
    }
  }

  @override
  Future<Result<RootDetail>> getRootDetail(String rootId) async {
    final matches = roots.where((r) => r.id == rootId);
    if (matches.isEmpty) {
      return const Failure(
        DomainFailure(FailureKind.notFound, 'root.not_found'),
      );
    }
    final wordIds = components
        .where(
          (c) =>
              c.componentType == ComponentType.root && c.componentId == rootId,
        )
        .map((c) => c.wordId)
        .toSet();
    final related = components
        .where((c) => wordIds.contains(c.wordId))
        .toList();
    final affixIds = related
        .where((c) => c.componentType == ComponentType.affix)
        .map((c) => c.componentId)
        .toSet();
    return Success(
      RootDetail(
        root: matches.first,
        words: words.where((w) => wordIds.contains(w.id)),
        affixes: affixes.where((a) => affixIds.contains(a.id)),
        components: related,
        examples: examples.where((e) => wordIds.contains(e.wordId)),
      ),
    );
  }

  @override
  Future<Result<Word>> getWord(String id) async {
    final matches = words.where((w) => w.id == id);
    return matches.isEmpty
        ? const Failure(DomainFailure(FailureKind.notFound, 'word.not_found'))
        : Success(matches.first);
  }

  @override
  Future<Result<WordDetail>> getWordDetail(String id) async {
    final matches = words.where((word) => word.id == id);
    if (matches.isEmpty) {
      return const Failure(
        DomainFailure(FailureKind.notFound, 'word.not_found'),
      );
    }
    final related =
        components.where((component) => component.wordId == id).toList()
          ..sort((a, b) {
            final type = a.componentType.name.compareTo(b.componentType.name);
            if (type != 0) return type;
            final component = a.componentId.compareTo(b.componentId);
            return component != 0
                ? component
                : a.role.name.compareTo(b.role.name);
          });
    final rootIds = related
        .where((c) => c.componentType == ComponentType.root)
        .map((c) => c.componentId)
        .toSet();
    final affixIds = related
        .where((c) => c.componentType == ComponentType.affix)
        .map((c) => c.componentId)
        .toSet();
    final relatedRoots =
        roots.where((root) => rootIds.contains(root.id)).toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final relatedAffixes =
        affixes.where((affix) => affixIds.contains(affix.id)).toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final relatedExamples =
        examples.where((example) => example.wordId == id).toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    return Success(
      WordDetail(
        word: matches.first,
        roots: relatedRoots,
        affixes: relatedAffixes,
        components: related,
        examples: relatedExamples,
      ),
    );
  }

  @override
  Future<Result<List<ExampleSentence>>> getExamples(String wordId) async {
    if (!words.any((w) => w.id == wordId)) {
      return const Failure(
        DomainFailure(FailureKind.notFound, 'word.not_found'),
      );
    }
    return Success(
      List.unmodifiable(examples.where((e) => e.wordId == wordId)),
    );
  }
}

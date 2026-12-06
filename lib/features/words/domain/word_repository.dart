import '../../shared/domain/page.dart';
import '../../shared/domain/result.dart';
import 'word.dart';
import 'word_detail.dart';

/// Validates and normalizes a single ASCII letter (`a`–`z` / `A`–`Z`) to
/// lowercase. Returns null for empty, whitespace, multi-char, or non-ASCII inputs.
String? normalizeWordInitial(String raw) {
  if (raw.length != 1) return null;
  final code = raw.codeUnitAt(0);
  if (code >= 0x61 && code <= 0x7A) return raw;
  if (code >= 0x41 && code <= 0x5A) return String.fromCharCode(code + 0x20);
  return null;
}

abstract interface class WordRepository {
  Future<Result<Word>> getWord(String id);
  Future<Result<WordDetail>> getWordDetail(String id);
  Future<Result<Page<Word>>> listWords({
    String? query,
    String? cursor,
    int limit = 30,
  });
  Future<Result<List<ExampleSentence>>> getExamples(String wordId);
}

/// Indexed A–Z prefix pagination and initial-letter lookup for words.
/// Kept as a separate interface (consistent with `CatalogOverviewRepository`
/// and `StudySessionRecoveryRepository`) so existing `WordRepository` fakes
/// stay source-compatible while concrete content repositories implement both.
abstract interface class WordIndexRepository {
  Future<Result<Page<Word>>> listWordsByInitial({
    String? query,
    String? startsWith,
    String? cursor,
    int limit = 30,
  });

  /// Returns sorted uppercase ASCII initial letters (`'A'`..`'Z'`) present in
  /// the local catalog, or an empty list when the catalog is empty.
  Future<Result<List<String>>> listWordInitialLetters();
}

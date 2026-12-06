import '../../shared/domain/page.dart';
import '../../shared/domain/result.dart';
import '../domain/word.dart';
import '../domain/word_detail.dart';
import '../domain/word_repository.dart';

final class GetWord {
  const GetWord(this.repository);
  final WordRepository repository;
  Future<Result<Word>> call(String id) => repository.getWord(id);
}

final class GetWordDetail {
  const GetWordDetail(this.repository);
  final WordRepository repository;
  Future<Result<WordDetail>> call(String id) => repository.getWordDetail(id);
}

final class ListWords {
  const ListWords(this.repository, {this.indexRepository});
  final WordRepository repository;
  final WordIndexRepository? indexRepository;

  Future<Result<Page<Word>>> call({
    String? query,
    String? startsWith,
    String? cursor,
    int limit = 30,
  }) {
    if (limit <= 0) {
      return Future.value(
        const Failure(
          DomainFailure(FailureKind.validation, 'pagination.invalid_limit'),
        ),
      );
    }
    if (startsWith == null) {
      return repository.listWords(query: query, cursor: cursor, limit: limit);
    }
    final normalized = normalizeWordInitial(startsWith);
    if (normalized == null) {
      return Future.value(
        const Failure(
          DomainFailure(FailureKind.validation, 'word.invalid_initial'),
        ),
      );
    }
    final index =
        indexRepository ??
        (repository is WordIndexRepository
            ? repository as WordIndexRepository
            : null);
    if (index == null) {
      return Future.value(
        const Failure(
          DomainFailure(
            FailureKind.unsupported,
            'word.initial_index_unsupported',
          ),
        ),
      );
    }
    return index.listWordsByInitial(
      query: query,
      startsWith: normalized,
      cursor: cursor,
      limit: limit,
    );
  }
}

final class ListWordsByInitial {
  const ListWordsByInitial(this.repository);
  final WordIndexRepository repository;

  Future<Result<Page<Word>>> call({
    String? query,
    String? startsWith,
    String? cursor,
    int limit = 30,
  }) {
    if (limit <= 0) {
      return Future.value(
        const Failure(
          DomainFailure(FailureKind.validation, 'pagination.invalid_limit'),
        ),
      );
    }
    if (startsWith != null && normalizeWordInitial(startsWith) == null) {
      return Future.value(
        const Failure(
          DomainFailure(FailureKind.validation, 'word.invalid_initial'),
        ),
      );
    }
    return repository.listWordsByInitial(
      query: query,
      startsWith: startsWith,
      cursor: cursor,
      limit: limit,
    );
  }
}

final class ListWordInitialLetters {
  const ListWordInitialLetters(this.repository);
  final WordIndexRepository repository;

  Future<Result<List<String>>> call() => repository.listWordInitialLetters();
}

final class GetExamples {
  const GetExamples(this.repository);
  final WordRepository repository;
  Future<Result<List<ExampleSentence>>> call(String wordId) =>
      repository.getExamples(wordId);
}

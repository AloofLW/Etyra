import 'result.dart';

/// Read-only counts of locally imported catalog content, used to detect whether
/// the local database is empty without issuing paginated list queries.
final class CatalogOverview {
  const CatalogOverview({required this.rootCount, required this.wordCount})
    : assert(rootCount >= 0 && wordCount >= 0);

  final int rootCount;
  final int wordCount;

  @override
  bool operator ==(Object other) =>
      other is CatalogOverview &&
      other.rootCount == rootCount &&
      other.wordCount == wordCount;

  @override
  int get hashCode => Object.hash(rootCount, wordCount);

  @override
  String toString() =>
      'CatalogOverview(rootCount: $rootCount, wordCount: $wordCount)';
}

abstract interface class CatalogOverviewRepository {
  Future<Result<CatalogOverview>> getCatalogOverview();
}

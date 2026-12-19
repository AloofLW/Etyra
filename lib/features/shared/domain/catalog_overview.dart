import 'result.dart';

/// Read-only counts of locally imported catalog content, used to detect whether
/// the local database is empty without issuing paginated list queries.
final class CatalogOverview {
  const CatalogOverview({
    required this.rootCount,
    required this.wordCount,
    this.affixCount = 0,
  }) : assert(rootCount >= 0 && wordCount >= 0 && affixCount >= 0);

  final int rootCount;
  final int wordCount;
  final int affixCount;

  @override
  bool operator ==(Object other) =>
      other is CatalogOverview &&
      other.rootCount == rootCount &&
      other.wordCount == wordCount &&
      other.affixCount == affixCount;

  @override
  int get hashCode => Object.hash(rootCount, wordCount, affixCount);

  @override
  String toString() =>
      'CatalogOverview(rootCount: $rootCount, wordCount: $wordCount, affixCount: $affixCount)';
}

abstract interface class CatalogOverviewRepository {
  Future<Result<CatalogOverview>> getCatalogOverview();
}

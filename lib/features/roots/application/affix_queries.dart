import '../../shared/domain/content_types.dart';
import '../../shared/domain/page.dart';
import '../../shared/domain/result.dart';
import '../domain/affix_repository.dart';
import '../domain/root.dart';

final class ListAffixes {
  const ListAffixes(this.repository);

  final AffixRepository repository;

  Future<Result<Page<Affix>>> call({
    String? query,
    AffixKind? kind,
    String? cursor,
    int limit = 30,
  }) => repository.listAffixes(
    query: query,
    kind: kind,
    cursor: cursor,
    limit: limit,
  );
}

final class GetAffixDetail {
  const GetAffixDetail(this.repository);

  final AffixRepository repository;

  Future<Result<AffixDetail>> call(String affixId) =>
      repository.getAffixDetail(affixId);
}

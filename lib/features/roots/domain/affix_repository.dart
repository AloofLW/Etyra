import '../../shared/domain/content_types.dart';
import '../../shared/domain/page.dart';
import '../../shared/domain/result.dart';
import 'root.dart';

/// Pure-Dart read-only boundary for affix browsing, filtering, pagination, and
/// detail exploration (ET-14 / ADR-039).
abstract interface class AffixRepository {
  Future<Result<Page<Affix>>> listAffixes({
    String? query,
    AffixKind? kind,
    String? cursor,
    int limit = 30,
  });

  Future<Result<AffixDetail>> getAffixDetail(String affixId);
}

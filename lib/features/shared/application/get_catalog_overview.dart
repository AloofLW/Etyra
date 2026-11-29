import '../domain/catalog_overview.dart';
import '../domain/result.dart';

final class GetCatalogOverview {
  const GetCatalogOverview(this.repository);
  final CatalogOverviewRepository repository;

  Future<Result<CatalogOverview>> call() => repository.getCatalogOverview();
}

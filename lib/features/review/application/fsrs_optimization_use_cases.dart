import '../../shared/domain/result.dart';
import '../domain/fsrs_optimization_repository.dart';
import '../domain/review_models.dart';

final class PreviewFsrsOptimization {
  const PreviewFsrsOptimization(this.repository);

  final FsrsOptimizationRepository repository;

  Future<Result<FsrsOptimizationResult>> call() =>
      repository.previewOptimization();
}

final class ActivateFsrsOptimization {
  const ActivateFsrsOptimization(this.repository);

  final FsrsOptimizationRepository repository;

  Future<Result<FsrsParameters>> call(FsrsOptimizationResult optimization) =>
      repository.activateOptimizedParameters(optimization);
}

final class RollbackFsrsParameters {
  const RollbackFsrsParameters(this.repository);

  final FsrsOptimizationRepository repository;

  Future<Result<FsrsParameters>> call() =>
      repository.rollbackToDefaultParameters();
}

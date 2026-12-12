import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/features/review/data/dart_fsrs_engine_adapter.dart';
import 'package:etyra/features/review/domain/fsrs_adapter.dart';
import 'package:etyra/features/review/domain/fsrs_optimization_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/review/domain/review_repository.dart';
import 'package:etyra/features/settings/presentation/settings_page.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

final class _FakeOptimizerAdapter implements LocalFsrsOptimizerAdapter {
  const _FakeOptimizerAdapter({required this.isAvailable});

  @override
  final bool isAvailable;

  @override
  int get minimumReviewCount => 400;

  @override
  FsrsEngineInfo? get info => isAvailable
      ? const FsrsEngineInfo(
          engineName: 'fsrs-rs',
          engineVersion: '5.1.2',
          algorithmVersion: 'fsrs-6',
        )
      : null;

  @override
  Future<Result<FsrsOptimizationResult>> optimize({
    required List<FsrsTrainingItem> items,
    required FsrsParameters baselineParameters,
    void Function(double progress)? onProgress,
  }) => throw UnimplementedError();

  @override
  Future<Result<FsrsEvaluationMetrics>> evaluate({
    required List<FsrsTrainingItem> items,
    required FsrsParameters parameters,
  }) => throw UnimplementedError();
}

final class _FakeReviewRepository implements ReviewRepository {
  _FakeReviewRepository({
    required this.validCount,
    required this.activeProfile,
  });

  int validCount;
  FsrsParameters activeProfile;

  @override
  Future<Result<DailyStudyPlan>> buildDailyStudyPlan({
    DateTime? asOfUtc,
    Duration? localUtcOffset,
    bool pauseNewWordsForCatchUp = false,
  }) => throw UnimplementedError();

  @override
  Future<Result<ReviewSubmissionResult>> submitReview(
    ReviewSubmissionInput input,
  ) => throw UnimplementedError();

  @override
  Future<Result<FsrsCardState>> getCardState(
    ContentType contentType,
    String contentId,
  ) => throw UnimplementedError();

  @override
  Future<Result<FsrsParameters>> getActiveProfile() async =>
      Success(activeProfile);

  @override
  Future<Result<int>> getValidReviewLogCount() async => Success(validCount);
}

final class _FakeOptimizationRepository implements FsrsOptimizationRepository {
  _FakeOptimizationRepository({
    required this.reviewRepo,
    required this.previewResult,
  });

  final _FakeReviewRepository reviewRepo;
  Result<FsrsOptimizationResult> previewResult;
  int activateCalls = 0;
  int rollbackCalls = 0;

  @override
  Future<Result<List<FsrsTrainingItem>>> loadTrainingItems() async =>
      const Success([]);

  @override
  Future<Result<FsrsOptimizationResult>> previewOptimization() async =>
      previewResult;

  @override
  Future<Result<FsrsParameters>> activateOptimizedParameters(
    FsrsOptimizationResult optimization,
  ) async {
    activateCalls++;
    final activated = FsrsParameters(
      profileId: 'opt-20261211',
      paramsVersion: 'fsrs-6-opt-20261211',
      weights: optimization.optimizedWeights,
      desiredRetention: 0.90,
      isDefault: false,
    );
    reviewRepo.activeProfile = activated;
    return Success(activated);
  }

  @override
  Future<Result<FsrsParameters>> rollbackToDefaultParameters() async {
    rollbackCalls++;
    final def = const DartFsrsEngineAdapter().defaultParameters();
    reviewRepo.activeProfile = def;
    return Success(def);
  }
}

FsrsOptimizationResult _sampleOptimization({required bool improved}) {
  final defaultParams = const DartFsrsEngineAdapter().defaultParameters();
  return FsrsOptimizationResult(
    engineInfo: const FsrsEngineInfo(
      engineName: 'fsrs-rs',
      engineVersion: '5.1.2',
      algorithmVersion: 'fsrs-6',
    ),
    optimizedWeights: defaultParams.weights,
    baselineMetrics: const FsrsEvaluationMetrics(
      logLoss: 0.3412,
      rmseBins: 0.0825,
      sampleCount: 420,
    ),
    optimizedMetrics: FsrsEvaluationMetrics(
      logLoss: improved ? 0.2981 : 0.3600,
      rmseBins: improved ? 0.0610 : 0.0950,
      sampleCount: 420,
    ),
    improvedOverBaseline: improved,
    elapsedMilliseconds: 120,
  );
}

Future<void> _tapScrollable(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(find.text(label), 200);
  await tester.ensureVisible(find.text(label));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('不可用引擎态诚实提示且不展示优化按钮', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final reviewRepo = _FakeReviewRepository(
      validCount: 500,
      activeProfile: const DartFsrsEngineAdapter().defaultParameters(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          reviewRepositoryProvider.overrideWithValue(reviewRepo),
          localFsrsOptimizerAdapterProvider.overrideWithValue(
            const _FakeOptimizerAdapter(isAvailable: false),
          ),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('当前设备未启用本地离线参数微调引擎。'), 200);
    expect(find.text('当前设备未启用本地离线参数微调引擎。'), findsOneWidget);
    expect(find.text('开始本地离线微调'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('有效复习不足 400 条时展示剩余条数且禁用触发按钮', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final reviewRepo = _FakeReviewRepository(
      validCount: 125,
      activeProfile: const DartFsrsEngineAdapter().defaultParameters(),
    );
    final optRepo = _FakeOptimizationRepository(
      reviewRepo: reviewRepo,
      previewResult: Success(_sampleOptimization(improved: true)),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          reviewRepositoryProvider.overrideWithValue(reviewRepo),
          localFsrsOptimizerAdapterProvider.overrideWithValue(
            const _FakeOptimizerAdapter(isAvailable: true),
          ),
          fsrsOptimizationRepositoryProvider.overrideWithValue(optRepo),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('开始本地离线微调'), 200);
    expect(find.text('已累计有效复习：125 / 400 条'), findsOneWidget);
    expect(find.textContaining('还差 275 条有效复习记录'), findsOneWidget);

    await _tapScrollable(tester, '开始本地离线微调');
    expect(find.text('评估对比'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('满足 400 条后：预览对比(改善) -> 确认激活 -> 刷新 revision -> 一键回退默认', (
    tester,
  ) async {
    final db = openWidgetTestMemoryDatabase();
    final reviewRepo = _FakeReviewRepository(
      validCount: 420,
      activeProfile: const DartFsrsEngineAdapter().defaultParameters(),
    );
    final optRepo = _FakeOptimizationRepository(
      reviewRepo: reviewRepo,
      previewResult: Success(_sampleOptimization(improved: true)),
    );
    late WidgetRef capturedRef;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          reviewRepositoryProvider.overrideWithValue(reviewRepo),
          localFsrsOptimizerAdapterProvider.overrideWithValue(
            const _FakeOptimizerAdapter(isAvailable: true),
          ),
          fsrsOptimizationRepositoryProvider.overrideWithValue(optRepo),
        ],
        child: CupertinoApp(
          home: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              return const SettingsPage();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final initialRev = capturedRef.read(studyDataRevisionProvider);

    await _tapScrollable(tester, '开始本地离线微调');

    // Preview page opens without activating yet.
    expect(find.text('评估对比'), findsOneWidget);
    expect(find.textContaining('0.3412'), findsOneWidget);
    expect(find.textContaining('0.2981'), findsOneWidget);
    expect(optRepo.activateCalls, 0);

    // Activate optimized parameters.
    await _tapScrollable(tester, '应用优化参数');
    expect(optRepo.activateCalls, 1);
    expect(find.text('已启用本地优化参数（fsrs-6-opt-20261211）。'), findsOneWidget);
    expect(
      find.text('当前算法：FSRS-6 本地优化参数（fsrs-6-opt-20261211）'),
      findsOneWidget,
    );
    expect(capturedRef.read(studyDataRevisionProvider), initialRev + 1);

    // Rollback to official default parameters via confirmation dialog.
    await _tapScrollable(tester, '恢复官方默认参数');
    expect(find.text('恢复官方默认参数？'), findsOneWidget);
    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();

    expect(optRepo.rollbackCalls, 1);
    expect(find.text('已恢复 FSRS-6 官方默认参数。'), findsOneWidget);
    expect(find.textContaining('当前算法：FSRS-6 官方默认参数'), findsOneWidget);
    expect(capturedRef.read(studyDataRevisionProvider), initialRev + 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('无改善态诚实提示暂不建议替换，深色 2x 大字号可滚动不溢出', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.platformDispatcher.clearPlatformBrightnessTestValue();
    });

    final db = openWidgetTestMemoryDatabase();
    final reviewRepo = _FakeReviewRepository(
      validCount: 420,
      activeProfile: const DartFsrsEngineAdapter().defaultParameters(),
    );
    final optRepo = _FakeOptimizationRepository(
      reviewRepo: reviewRepo,
      previewResult: Success(_sampleOptimization(improved: false)),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          reviewRepositoryProvider.overrideWithValue(reviewRepo),
          localFsrsOptimizerAdapterProvider.overrideWithValue(
            const _FakeOptimizerAdapter(isAvailable: true),
          ),
          fsrsOptimizationRepositoryProvider.overrideWithValue(optRepo),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await _tapScrollable(tester, '开始本地离线微调');

    expect(find.textContaining('当前参数已表现更佳，暂不建议替换'), findsOneWidget);
    await _tapScrollable(tester, '暂不应用');
    expect(optRepo.activateCalls, 0);
    expect(find.textContaining('FSRS-6 官方默认参数'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('优化失败展示友好中文错误且不泄露内部 key', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final reviewRepo = _FakeReviewRepository(
      validCount: 420,
      activeProfile: const DartFsrsEngineAdapter().defaultParameters(),
    );
    final optRepo = _FakeOptimizationRepository(
      reviewRepo: reviewRepo,
      previewResult: const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.not_enough_data'),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          reviewRepositoryProvider.overrideWithValue(reviewRepo),
          localFsrsOptimizerAdapterProvider.overrideWithValue(
            const _FakeOptimizerAdapter(isAvailable: true),
          ),
          fsrsOptimizationRepositoryProvider.overrideWithValue(optRepo),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await _tapScrollable(tester, '开始本地离线微调');

    expect(find.text('有效复习记录尚未达到微调所需样本量，请继续积累后再试。'), findsOneWidget);
    expect(find.textContaining('fsrs.not_enough_data'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

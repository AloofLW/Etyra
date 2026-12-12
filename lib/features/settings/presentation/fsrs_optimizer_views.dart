import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/providers.dart';
import '../../review/domain/review_models.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../../shared/domain/result.dart';

/// Maps FSRS optimization & parameter rollback machine codes to user-friendly
/// Chinese messages without leaking internal keys or stack details.
String fsrsOptimizationErrorMessage(String? code) => switch (code) {
  'fsrs.optimizer_unavailable' => '当前设备未启用本地离线参数微调引擎。',
  'fsrs.not_enough_data' => '有效复习记录尚未达到微调所需样本量，请继续积累后再试。',
  'fsrs.invalid_parameters' => '计算得到或读取的参数不符合安全范围，未更改当前设置。',
  'fsrs.invalid_input' ||
  'fsrs.invalid_deck_size' => '复习样本数据格式不支持微调，当前参数未改变。',
  'fsrs.interrupted' => '离线计算已中断，当前参数未改变。',
  'fsrs.optimal_not_found' => '未能找到更优参数，建议继续保持当前参数。',
  'fsrs.serialization_error' ||
  'storage.write_failed' => '参数未能成功保存，请重试。',
  _ => '本地参数微调暂时无法完成，当前参数未被修改。',
};

/// Read-only evaluation comparison page presented before activating optimized
/// FSRS-6 weights.
class FsrsOptimizationPreviewPage extends ConsumerStatefulWidget {
  const FsrsOptimizationPreviewPage({super.key, required this.optimization});

  final FsrsOptimizationResult optimization;

  @override
  ConsumerState<FsrsOptimizationPreviewPage> createState() =>
      _FsrsOptimizationPreviewPageState();
}

class _FsrsOptimizationPreviewPageState
    extends ConsumerState<FsrsOptimizationPreviewPage> {
  bool _busy = false;
  String? _activateError;

  Future<void> _activate() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _activateError = null;
    });

    try {
      final result = await ref.read(activateFsrsOptimizationProvider)(
        widget.optimization,
      );
      if (!mounted) return;
      switch (result) {
        case Success<FsrsParameters>(:final value):
          Navigator.of(context).pop(value);
        case Failure<FsrsParameters>(:final error):
          setState(() {
            _busy = false;
            _activateError = fsrsOptimizationErrorMessage(error.messageKey);
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _activateError = fsrsOptimizationErrorMessage('storage.write_failed');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final opt = widget.optimization;
    final base = opt.baselineMetrics;
    final next = opt.optimizedMetrics;
    final secondary = FixtureTokens.secondary(context);
    final improved = opt.improvedOverBaseline;

    return FixtureScaffold(
      title: '参数微调评估',
      leading: Semantics(
        button: true,
        label: '返回',
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _busy ? null : () => Navigator.of(context).pop(null),
          child: ExcludeSemantics(
            child: Text(
              '返回',
              style: TextStyle(color: FixtureTokens.accent(context)),
            ),
          ),
        ),
      ),
      children: [
        FixturePanel(
          children: [
            const FixtureHeading('评估对比'),
            Text(
              '样本量：${base.sampleCount} 项学习内容 · 耗时 ${opt.elapsedMilliseconds} ms',
              style: TextStyle(color: secondary),
            ),
            Text(
              '当前参数：LogLoss ${base.logLoss.toStringAsFixed(4)} · RMSE ${base.rmseBins.toStringAsFixed(4)}',
              style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
            ),
            Text(
              '优化后：LogLoss ${next.logLoss.toStringAsFixed(4)} · RMSE ${next.rmseBins.toStringAsFixed(4)}',
              style: TextStyle(
                color: improved ? FixtureTokens.accent(context) : secondary,
                fontWeight: FixtureTypography.headingWeight,
              ),
            ),
            Semantics(
              liveRegion: true,
              child: Text(
                improved
                    ? '预测误差较当前参数有所降低，建议启用；仅作用于后续复习，不改写历史记录，可随时恢复默认。'
                    : '当前参数已表现更佳，暂不建议替换；如仍需启用，仅作用于后续复习且可随时恢复默认。',
                style: TextStyle(
                  color: improved
                      ? FixtureTokens.accent(context)
                      : CupertinoColors.systemOrange.resolveFrom(context),
                  fontWeight: FixtureTypography.bodyWeight,
                ),
              ),
            ),
          ],
        ),
        if (_activateError != null)
          Semantics(
            liveRegion: true,
            child: FixturePanel(
              children: [
                Text(
                  _activateError!,
                  style: TextStyle(
                    color: CupertinoColors.systemRed.resolveFrom(context),
                  ),
                ),
              ],
            ),
          ),
        if (_busy)
          Semantics(
            liveRegion: true,
            child: Text('正在应用参数…', style: TextStyle(color: secondary)),
          ),
        if (improved) ...[
          FixtureAction(
            label: '应用优化参数',
            primary: true,
            onPressed: _busy ? null : _activate,
          ),
          FixtureAction(
            label: '暂不应用',
            onPressed: _busy ? null : () => Navigator.of(context).pop(null),
          ),
        ] else ...[
          FixtureAction(
            label: '暂不应用',
            primary: true,
            onPressed: _busy ? null : () => Navigator.of(context).pop(null),
          ),
          FixtureAction(
            label: '仍要应用优化参数',
            onPressed: _busy ? null : _activate,
          ),
        ],
      ],
    );
  }
}

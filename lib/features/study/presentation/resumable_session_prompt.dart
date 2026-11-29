import 'package:flutter/cupertino.dart';

import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../domain/study_models.dart';

/// Pure presentation prompt for an unfinished offline study session.
///
/// Decoupled from `findResumableSessionProvider` until BE-03 and app
/// composition wiring land; consumes plain view parameters and callbacks.
class ResumableSessionPrompt extends StatelessWidget {
  const ResumableSessionPrompt({
    super.key,
    required this.mode,
    required this.completedCount,
    required this.skippedCount,
    required this.totalCount,
    this.contextLabel,
    this.busy = false,
    this.errorMessage,
    this.onResume,
    this.onAbandonAndRestart,
  });

  final StudyMode mode;
  final int completedCount;
  final int skippedCount;
  final int totalCount;
  final String? contextLabel;
  final bool busy;
  final String? errorMessage;
  final VoidCallback? onResume;
  final VoidCallback? onAbandonAndRestart;

  String get _modeLabel => mode == StudyMode.roots ? '词根学习' : '单词学习';

  int get _handledCount =>
      (completedCount + skippedCount).clamp(0, totalCount < 0 ? 0 : totalCount);

  double get _progressFactor =>
      totalCount > 0 ? (_handledCount / totalCount).clamp(0.0, 1.0) : 0.0;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    final progressText = skippedCount > 0
        ? '已完成 $completedCount / $totalCount 项 · 跳过 $skippedCount 项'
        : '已完成 $completedCount / $totalCount 项';
    final semanticProgress =
        '$_modeLabel未完成，共 $totalCount 项，已完成 $completedCount 项，跳过 $skippedCount 项';

    return FixturePanel(
      children: [
        const FixtureHeading('继续上次学习'),
        Text(
          contextLabel != null && contextLabel!.trim().isNotEmpty
              ? '$_modeLabel · ${contextLabel!.trim()}'
              : _modeLabel,
          style: TextStyle(
            color: secondary,
            fontWeight: FixtureTypography.bodyWeight,
          ),
        ),
        Semantics(
          container: true,
          liveRegion: true,
          label: semanticProgress,
          child: ExcludeSemantics(
            child: Text(
              progressText,
              style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
            ),
          ),
        ),
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Container(
              height: 4,
              color: CupertinoColors.systemGrey5.resolveFrom(context),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: _progressFactor,
                child: Container(color: FixtureTokens.accent(context)),
              ),
            ),
          ),
        ),
        Text(
          '放弃当前会话会保留已提交的学习记录，并可重新开始新一组学习。',
          style: TextStyle(color: secondary),
        ),
        if (errorMessage != null && errorMessage!.trim().isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Text(
              errorMessage!,
              style: TextStyle(
                color: CupertinoColors.systemRed.resolveFrom(context),
                fontWeight: FixtureTypography.bodyWeight,
              ),
            ),
          ),
        if (busy)
          Semantics(
            liveRegion: true,
            child: Text('正在处理学习会话…', style: TextStyle(color: secondary)),
          ),
        FixtureAction(
          label: '继续学习',
          primary: true,
          onPressed: busy ? null : onResume,
        ),
        FixtureAction(
          label: '放弃并重新开始',
          onPressed: busy ? null : onAbandonAndRestart,
        ),
      ],
    );
  }
}

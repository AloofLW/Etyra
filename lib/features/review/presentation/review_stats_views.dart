import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/providers.dart';
import '../../roots/presentation/root_catalog_page.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import '../../words/presentation/word_catalog_page.dart';
import '../domain/review_stats_models.dart';

/// Maps domain `ReviewStatsSnapshot` to presentation `ReviewStatsViewData`.
ReviewStatsViewData reviewStatsViewDataFromDomain(
  ReviewStatsSnapshot snapshot,
) => ReviewStatsViewData(
  todayLearningDay: snapshot.todayLearningDay,
  rootMastery: _masteryFromDomain(snapshot.rootMastery),
  wordMastery: _masteryFromDomain(snapshot.wordMastery),
  retention: RetentionSummaryView(
    crossDayReviewCount: snapshot.retention.crossDayReviewCount,
    crossDayRecalledCount: snapshot.retention.crossDayRecalledCount,
    targetRetention: snapshot.retention.targetRetention,
  ),
  totalReviewCount: snapshot.totalReviewCount,
  todayReviewCount: snapshot.todayReviewCount,
  recent30Days: [
    for (final day in snapshot.recent30Days)
      DailyStudyActivityView(
        learningDay: day.learningDay,
        reviewCount: day.reviewCount,
        recalledCount: day.recalledCount,
        againCount: day.againCount,
      ),
  ],
  leechItems: [
    for (final item in snapshot.leechItems)
      LeechReviewItemView(
        isRoot: item.contentType == ContentType.root,
        contentId: item.contentId,
        displayText: item.displayText,
        meaning: item.meaning,
        lapses: item.lapses,
        reps: item.reps,
        lastStudiedAt: item.lastStudiedAt,
        anchorRootId: item.anchorRootId,
        anchorRootDisplayForm: item.anchorRootDisplayForm,
        anchorRootMeaning: item.anchorRootMeaning,
      ),
  ],
);

MasteryBreakdownView _masteryFromDomain(MasteryBreakdown breakdown) =>
    MasteryBreakdownView(
      totalCount: breakdown.totalCount,
      learningCount: breakdown.learningCount,
      reviewingCount: breakdown.reviewingCount,
      stableCount: breakdown.stableCount,
      leechCount: breakdown.leechCount,
    );

/// Presentation-only mastery stage breakdown mirroring `MasteryBreakdown`.
final class MasteryBreakdownView {
  const MasteryBreakdownView({
    required this.totalCount,
    required this.learningCount,
    required this.reviewingCount,
    required this.stableCount,
    required this.leechCount,
  });

  final int totalCount;
  final int learningCount;
  final int reviewingCount;
  final int stableCount;
  final int leechCount;

  int get studiedCount => learningCount + reviewingCount + stableCount;
  int get unstudiedCount => (totalCount - studiedCount).clamp(0, totalCount);
}

/// Presentation-only single learning day activity mirroring `DailyStudyActivity`.
final class DailyStudyActivityView {
  const DailyStudyActivityView({
    required this.learningDay,
    required this.reviewCount,
    required this.recalledCount,
    required this.againCount,
  });

  final String learningDay;
  final int reviewCount;
  final int recalledCount;
  final int againCount;
}

/// Presentation-only cross-day retention summary mirroring `RetentionSummary`.
final class RetentionSummaryView {
  const RetentionSummaryView({
    required this.crossDayReviewCount,
    required this.crossDayRecalledCount,
    required this.targetRetention,
  });

  final int crossDayReviewCount;
  final int crossDayRecalledCount;
  final double targetRetention;

  /// Null when `crossDayReviewCount == 0`; never fabricates 0% or 100%.
  double? get observedRetention => crossDayReviewCount == 0
      ? null
      : crossDayRecalledCount / crossDayReviewCount;
}

/// Presentation-only leech item mirroring `LeechReviewItem`.
final class LeechReviewItemView {
  LeechReviewItemView({
    required this.isRoot,
    required this.contentId,
    required this.displayText,
    required this.meaning,
    required this.lapses,
    required this.reps,
    DateTime? lastStudiedAt,
    this.anchorRootId,
    this.anchorRootDisplayForm,
    this.anchorRootMeaning,
  }) : lastStudiedAt = lastStudiedAt?.toUtc();

  final bool isRoot;
  final String contentId;
  final String displayText;
  final String meaning;
  final int lapses;
  final int reps;
  final DateTime? lastStudiedAt;
  final String? anchorRootId;
  final String? anchorRootDisplayForm;
  final String? anchorRootMeaning;

  bool get hasAnchorRoot => anchorRootId != null && anchorRootId!.isNotEmpty;
}

/// Presentation-only aggregate stats snapshot mirroring `ReviewStatsSnapshot`.
final class ReviewStatsViewData {
  ReviewStatsViewData({
    required this.todayLearningDay,
    required this.rootMastery,
    required this.wordMastery,
    required this.retention,
    required this.totalReviewCount,
    required this.todayReviewCount,
    required Iterable<DailyStudyActivityView> recent30Days,
    required Iterable<LeechReviewItemView> leechItems,
  }) : recent30Days = List.unmodifiable(recent30Days),
       leechItems = List.unmodifiable(leechItems);

  final String todayLearningDay;
  final MasteryBreakdownView rootMastery;
  final MasteryBreakdownView wordMastery;
  final RetentionSummaryView retention;
  final int totalReviewCount;
  final int todayReviewCount;
  final List<DailyStudyActivityView> recent30Days;
  final List<LeechReviewItemView> leechItems;

  int get activeDaysLast30 =>
      recent30Days.where((day) => day.reviewCount > 0).length;
}

/// Displays root & word mastery breakdown with segmented progress bars.
class MasteryOverviewCard extends StatelessWidget {
  const MasteryOverviewCard({
    super.key,
    required this.rootMastery,
    required this.wordMastery,
  });

  final MasteryBreakdownView rootMastery;
  final MasteryBreakdownView wordMastery;

  @override
  Widget build(BuildContext context) {
    return FixturePanel(
      children: [
        const FixtureHeading('掌握分布'),
        _MasterySection(title: '词根掌握分布', breakdown: rootMastery),
        _MasterySection(title: '单词掌握分布', breakdown: wordMastery),
      ],
    );
  }
}

class _MasterySection extends StatelessWidget {
  const _MasterySection({required this.title, required this.breakdown});

  final String title;
  final MasteryBreakdownView breakdown;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    final accent = FixtureTokens.warmAction.resolveFrom(context);
    final unstudiedColor = _neutralTileColor(context);

    final semanticsSummary =
        '$title，已学 ${breakdown.studiedCount} / ${breakdown.totalCount}，初学中 ${breakdown.learningCount}，巩固中 ${breakdown.reviewingCount}，已稳定 ${breakdown.stableCount}，未学 ${breakdown.unstudiedCount}';

    return Semantics(
      container: true,
      label: semanticsSummary,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FixtureTypography.headingWeight,
                  ),
                ),
                Text(
                  '已学 ${breakdown.studiedCount} / ${breakdown.totalCount}',
                  style: TextStyle(color: secondary),
                ),
              ],
            ),
          if (breakdown.totalCount == 0)
            Text('本地词库暂无条目。', style: TextStyle(color: secondary))
          else ...[
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: SizedBox(
                  height: 10,
                  child: Row(
                    children: [
                      if (breakdown.stableCount > 0)
                        Expanded(
                          flex: breakdown.stableCount,
                          child: Container(color: accent),
                        ),
                      if (breakdown.reviewingCount > 0)
                        Expanded(
                          flex: breakdown.reviewingCount,
                          child: Container(
                            color: accent.withValues(alpha: 0.62),
                          ),
                        ),
                      if (breakdown.learningCount > 0)
                        Expanded(
                          flex: breakdown.learningCount,
                          child: Container(
                            color: accent.withValues(alpha: 0.30),
                          ),
                        ),
                      if (breakdown.unstudiedCount > 0)
                        Expanded(
                          flex: breakdown.unstudiedCount,
                          child: Container(color: unstudiedColor),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (breakdown.studiedCount == 0)
              Text(
                '尚未开始学习，完成首次复习后会在此记录掌握分布。',
                style: TextStyle(color: secondary),
              )
            else
              Text(
                '初学中 ${breakdown.learningCount} · 巩固中 ${breakdown.reviewingCount} · 已稳定 ${breakdown.stableCount} · 未学 ${breakdown.unstudiedCount}',
                style: TextStyle(color: secondary),
              ),
            if (breakdown.leechCount > 0)
              Text(
                '其中难点标注 ${breakdown.leechCount} 项',
                style: TextStyle(color: secondary),
              ),
          ],
          ],
        ),
      ),
    );
  }
}

/// Displays a gentle 30-day terracotta-intensity study calendar without
/// anxiety-inducing streak penalties.
class RecentStudyCalendarCard extends StatelessWidget {
  const RecentStudyCalendarCard({
    super.key,
    required this.recent30Days,
    required this.todayLearningDay,
    required this.todayReviewCount,
    required this.totalReviewCount,
  });

  final List<DailyStudyActivityView> recent30Days;
  final String todayLearningDay;
  final int todayReviewCount;
  final int totalReviewCount;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    final accent = FixtureTokens.warmAction.resolveFrom(context);
    final emptyColor = _neutralTileColor(context);
    final activeDays = recent30Days.where((d) => d.reviewCount > 0).length;
    final startDay = recent30Days.isNotEmpty
        ? recent30Days.first.learningDay
        : todayLearningDay;

    // Pad or slice to 30 cells arranged as 3 rows x 10 columns.
    final cells = _normalized30Cells(recent30Days);

    return FixturePanel(
      children: [
        const FixtureHeading('近 30 天学习日历'),
        Text(
          '近 30 天学习 $activeDays 天 · 今日复习 $todayReviewCount 次 · 累计 $totalReviewCount 次',
          style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
        ),
        Semantics(
          container: true,
          label:
              '近 30 天共活跃 $activeDays 天，起始日期 $startDay，今日 $todayLearningDay，今日复习 $todayReviewCount 次',
          child: ExcludeSemantics(
            child: Column(
              spacing: 6,
              children: [
                for (var row = 0; row < 3; row++)
                  Row(
                    spacing: 6,
                    children: [
                      for (var col = 0; col < 10; col++)
                        Expanded(
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: _tileColor(
                                  cells[row * 10 + col].reviewCount,
                                  accent,
                                  emptyColor,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '$startDay ~ $todayLearningDay',
              style: TextStyle(color: secondary),
            ),
            ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Text('少', style: TextStyle(color: secondary)),
                  _LegendSwatch(color: emptyColor),
                  _LegendSwatch(color: accent.withValues(alpha: 0.30)),
                  _LegendSwatch(color: accent.withValues(alpha: 0.62)),
                  _LegendSwatch(color: accent),
                  Text('多', style: TextStyle(color: secondary)),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  List<DailyStudyActivityView> _normalized30Cells(
    List<DailyStudyActivityView> source,
  ) {
    if (source.length == 30) return source;
    if (source.length > 30) return source.sublist(source.length - 30);
    return [
      for (var i = 0; i < 30 - source.length; i++)
        const DailyStudyActivityView(
          learningDay: '',
          reviewCount: 0,
          recalledCount: 0,
          againCount: 0,
        ),
      ...source,
    ];
  }

  Color _tileColor(int reviewCount, Color accent, Color emptyColor) {
    if (reviewCount <= 0) return emptyColor;
    if (reviewCount <= 5) return accent.withValues(alpha: 0.30);
    if (reviewCount <= 15) return accent.withValues(alpha: 0.62);
    return accent;
  }
}

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 10,
      height: 10,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// Displays honest cross-day observed retention vs target retention.
class RetentionSummaryCard extends StatelessWidget {
  const RetentionSummaryCard({super.key, required this.retention});

  final RetentionSummaryView retention;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    final observed = retention.observedRetention;
    final targetPct = (retention.targetRetention * 100).round();

    return FixturePanel(
      children: [
        const FixtureHeading('跨天复习保留率'),
        if (observed == null) ...[
          Text(
            '暂无跨天复习样本 · 完成次日及以后的复习后将自动统计真实保留率',
            style: TextStyle(color: secondary),
          ),
          Text('当前目标保留率：$targetPct%', style: TextStyle(color: secondary)),
        ] else ...[
          Text(
            '${(observed * 100).round()}%',
            style: CupertinoTheme.of(context).textTheme.navLargeTitleTextStyle
                .copyWith(color: FixtureTokens.accent(context)),
          ),
          Text(
            '回忆成功 ${retention.crossDayRecalledCount} / ${retention.crossDayReviewCount} 次 · 目标 $targetPct%',
            style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
          ),
          Text(
            '仅统计跨天复习（间隔超过 1 天），不含当日初次记忆。',
            style: TextStyle(color: secondary),
          ),
        ],
      ],
    );
  }
}

/// Displays leech items with optional verified root-anchor navigation.
class LeechReviewListCard extends StatelessWidget {
  const LeechReviewListCard({
    super.key,
    required this.items,
    this.onOpenItem,
    this.onOpenAnchorRoot,
  });

  final List<LeechReviewItemView> items;
  final void Function(LeechReviewItemView item)? onOpenItem;
  final void Function(String anchorRootId)? onOpenAnchorRoot;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    return FixturePanel(
      children: [
        const FixtureHeading('难点词回顾'),
        if (items.isEmpty)
          Text(
            '当前没有需要特别回看的难点词，继续保持温和节奏即可。',
            style: TextStyle(color: secondary),
          )
        else
          for (final item in items)
            _LeechItemRow(
              item: item,
              onOpenItem: onOpenItem == null ? null : () => onOpenItem!(item),
              onOpenAnchorRoot:
                  item.hasAnchorRoot && onOpenAnchorRoot != null
                  ? () => onOpenAnchorRoot!(item.anchorRootId!)
                  : null,
            ),
      ],
    );
  }
}

class _LeechItemRow extends StatelessWidget {
  const _LeechItemRow({
    required this.item,
    this.onOpenItem,
    this.onOpenAnchorRoot,
  });

  final LeechReviewItemView item;
  final VoidCallback? onOpenItem;
  final VoidCallback? onOpenAnchorRoot;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    final accent = FixtureTokens.accent(context);
    final kindLabel = item.isRoot ? '词根' : '单词';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Semantics(
          button: true,
          label: '查看$kindLabel ${item.displayText}，${item.meaning}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpenItem,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: FixtureTokens.touchTarget,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            '${item.displayText} · $kindLabel',
                            style: const TextStyle(
                              fontWeight: FixtureTypography.headingWeight,
                            ),
                          ),
                          Text(item.meaning),
                          Text(
                            '累计遗忘 ${item.lapses} 次 · 复习 ${item.reps} 次',
                            style: TextStyle(color: secondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ExcludeSemantics(
                    child: Text('›', style: TextStyle(color: secondary)),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (item.hasAnchorRoot)
          Semantics(
            button: true,
            label: '回到词根 ${item.anchorRootDisplayForm ?? ''} 理解',
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(
                FixtureTokens.touchTarget,
                FixtureTokens.touchTarget,
              ),
              alignment: Alignment.centerLeft,
              color: FixtureTokens.background(context),
              onPressed: onOpenAnchorRoot,
              child: ExcludeSemantics(
                child: Text(
                  '回到词根 ${item.anchorRootDisplayForm ?? ''} 理解',
                  style: TextStyle(
                    color: accent,
                    fontWeight: FixtureTypography.bodyWeight,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Color _neutralTileColor(BuildContext context) =>
    const CupertinoDynamicColor.withBrightness(
      color: Color(0xFFE7DFD4),
      darkColor: Color(0xFF3A322D),
    ).resolveFrom(context);

/// Pushed read-only review statistics & leech recall page backed by
/// `getReviewStatsProvider`.
class ReviewStatsPage extends ConsumerStatefulWidget {
  const ReviewStatsPage({super.key});

  @override
  ConsumerState<ReviewStatsPage> createState() => _ReviewStatsPageState();
}

class _ReviewStatsPageState extends ConsumerState<ReviewStatsPage> {
  bool _loading = true;
  bool _failed = false;
  ReviewStatsViewData? _stats;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final result = await ref.read(getReviewStatsProvider)();
      if (!mounted) return;
      setState(() {
        _loading = false;
        switch (result) {
          case Success<ReviewStatsSnapshot>(:final value):
            _stats = reviewStatsViewDataFromDomain(value);
          case Failure<ReviewStatsSnapshot>():
            _failed = true;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _openItem(LeechReviewItemView item) async {
    await Navigator.of(context).push<void>(
      FixturePageRoute<void>(
        context: context,
        builder: (_) => item.isRoot
            ? RootCatalogDetailPage(rootId: item.contentId)
            : WordCatalogDetailPage(wordId: item.contentId),
      ),
    );
    if (mounted) await _loadStats();
  }

  Future<void> _openAnchorRoot(String anchorRootId) async {
    await Navigator.of(context).push<void>(
      FixturePageRoute<void>(
        context: context,
        builder: (_) => RootCatalogDetailPage(rootId: anchorRootId),
      ),
    );
    if (mounted) await _loadStats();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(studyDataRevisionProvider, (prev, next) {
      if (prev != next) _loadStats();
    });

    final secondary = FixtureTokens.secondary(context);
    return FixtureScaffold(
      title: '学习统计',
      leading: Semantics(
        button: true,
        label: '返回',
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: ExcludeSemantics(
            child: Text(
              '返回',
              style: TextStyle(color: FixtureTokens.accent(context)),
            ),
          ),
        ),
      ),
      children: [
        if (_loading)
          FixturePanel(
            children: [
              if (!MediaQuery.disableAnimationsOf(context))
                const ExcludeSemantics(child: CupertinoActivityIndicator()),
              Semantics(
                liveRegion: true,
                child: Text('正在汇总学习统计…', style: TextStyle(color: secondary)),
              ),
            ],
          )
        else if (_failed || _stats == null)
          FixturePanel(
            children: [
              const FixtureHeading('学习统计暂时无法加载'),
              Text(
                '请检查本机数据后重试，不会影响既有学习记录。',
                style: TextStyle(color: secondary),
              ),
              FixtureAction(
                label: '重试',
                primary: true,
                onPressed: _loadStats,
              ),
            ],
          )
        else ...[
          MasteryOverviewCard(
            rootMastery: _stats!.rootMastery,
            wordMastery: _stats!.wordMastery,
          ),
          RecentStudyCalendarCard(
            recent30Days: _stats!.recent30Days,
            todayLearningDay: _stats!.todayLearningDay,
            todayReviewCount: _stats!.todayReviewCount,
            totalReviewCount: _stats!.totalReviewCount,
          ),
          RetentionSummaryCard(retention: _stats!.retention),
          LeechReviewListCard(
            items: _stats!.leechItems,
            onOpenItem: _openItem,
            onOpenAnchorRoot: _openAnchorRoot,
          ),
        ],
      ],
    );
  }
}

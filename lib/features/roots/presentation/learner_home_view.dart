import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/providers.dart';
import '../../review/domain/review_models.dart';
import '../../review/presentation/daily_review_page.dart';
import '../../review/presentation/review_stats_views.dart';
import '../../shared/domain/catalog_overview.dart';
import '../../shared/domain/result.dart';
import '../../study/domain/study_models.dart';
import '../../study/presentation/resumable_session_prompt.dart';
import '../../study/presentation/study_session_page.dart';
import 'fixtures/root_learning_fixture.dart';
import 'root_learning_pages.dart';
import 'widgets/fixture_widgets.dart';

/// Availability of locally imported content for the learner home tab.
sealed class HomeCatalogState {
  const HomeCatalogState();
}

final class HomeCatalogLoading extends HomeCatalogState {
  const HomeCatalogLoading();
}

final class HomeCatalogEmpty extends HomeCatalogState {
  const HomeCatalogEmpty();
}

final class HomeCatalogReady extends HomeCatalogState {
  const HomeCatalogReady({
    required this.rootCount,
    required this.wordCount,
    this.dailyPlan,
    this.preferences = StudyPreferences.defaults,
    this.pauseNewWordsForCatchUp = false,
  });

  final int rootCount;
  final int wordCount;
  final DailyStudyPlan? dailyPlan;
  final StudyPreferences preferences;
  final bool pauseNewWordsForCatchUp;

  bool get hasRoots => rootCount > 0;
  bool get hasWords => wordCount > 0;
}

final class HomeCatalogError extends HomeCatalogState {
  const HomeCatalogError();
}

/// Dual-state learner home body:
/// - Empty local catalog: honest empty notice + clearly marked demo flow.
/// - Ready local catalog: gentle v0.2 daily study plan + recovery prompt + free practice.
class LearnerHomeView extends StatelessWidget {
  const LearnerHomeView({
    super.key,
    required this.state,
    this.resumableSession,
    this.recoveryBusy = false,
    this.recoveryError,
    this.onRetry,
    this.onResumeSession,
    this.onAbandonAndRestartSession,
    this.onTogglePauseNewWords,
    this.onStudyReturned,
  });

  final HomeCatalogState state;
  final ResumableSession? resumableSession;
  final bool recoveryBusy;
  final String? recoveryError;
  final VoidCallback? onRetry;
  final VoidCallback? onResumeSession;
  final VoidCallback? onAbandonAndRestartSession;
  final ValueChanged<bool>? onTogglePauseNewWords;
  final VoidCallback? onStudyReturned;

  @override
  Widget build(BuildContext context) {
    final text = FixtureTypography.theme(context).textTheme;
    return CupertinoTheme(
      data: FixtureTypography.theme(context),
      child: CupertinoPageScaffold(
        backgroundColor: FixtureTokens.background(context),
        navigationBar: CupertinoNavigationBar(
          border: null,
          backgroundColor: FixtureTokens.background(context),
          automaticallyImplyLeading: false,
          middle: const Text('Etyra'),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            children: [
              Semantics(
                header: true,
                child: Text(
                  '从词根开始，\n理解单词。',
                  style: text.navLargeTitleTextStyle.copyWith(
                    fontWeight: FontWeight.bold,
                    height: 1.25,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              ..._buildStateSection(context, text, state),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildStateSection(
    BuildContext context,
    CupertinoTextThemeData text,
    HomeCatalogState current,
  ) => switch (current) {
    HomeCatalogLoading() => [
      FixturePanel(
        children: [
          if (!MediaQuery.disableAnimationsOf(context))
            const ExcludeSemantics(child: CupertinoActivityIndicator()),
          Semantics(
            liveRegion: true,
            child: const FixtureHeading('正在检查本地词库'),
          ),
          Text(
            '正在确认本机是否已导入学习内容。',
            style: TextStyle(color: FixtureTokens.secondary(context)),
          ),
        ],
      ),
    ],
    HomeCatalogError() => [
      FixturePanel(
        children: [
          Semantics(
            liveRegion: true,
            child: const FixtureHeading('本地词库暂时无法读取'),
          ),
          const Text('请重试；也可以先进入词根或单词标签页查看。'),
          if (onRetry != null)
            FixtureAction(label: '重试', primary: true, onPressed: onRetry),
        ],
      ),
    ],
    HomeCatalogEmpty() => [
      FixturePanel(
        children: [
          Semantics(
            liveRegion: true,
            child: const FixtureHeading('本地词库尚未导入'),
          ),
          Text(
            '正式词库导入后，可在这里直接开始词根和单词学习。当前可先体验演示流程。',
            style: TextStyle(
              color: FixtureTokens.secondary(context),
              height: 1.4,
            ),
          ),
        ],
      ),
      const SizedBox(height: 20),
      FixtureAction(
        label: '开始学习演示',
        primary: true,
        onPressed: () => Navigator.of(context).push<void>(
          FixturePageRoute<void>(
            context: context,
            builder: (_) =>
                RootFixtureDetailPage(root: RootLearningFixture.samples.first),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        '演示内容 · 尚未接入真实词库，学习记录不会保存。',
        style: text.textStyle.copyWith(
          color: FixtureTokens.secondary(context),
          height: 1.4,
        ),
      ),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).push<void>(
            FixturePageRoute<void>(
              context: context,
              builder: (_) => const RootFixtureListPage(),
            ),
          ),
          child: Text(
            '浏览演示词根  ›',
            style: TextStyle(color: FixtureTokens.accent(context)),
          ),
        ),
      ),
    ],
    HomeCatalogReady(
      :final rootCount,
      :final wordCount,
      :final dailyPlan,
      :final preferences,
      :final pauseNewWordsForCatchUp,
    ) =>
      [
        if (resumableSession != null) ...[
          ResumableSessionPrompt(
            mode: resumableSession!.session.mode,
            completedCount: resumableSession!.completedCount,
            skippedCount: resumableSession!.skippedCount,
            totalCount: resumableSession!.totalCount,
            contextLabel: resumableSession!.session.mode == StudyMode.roots
                ? '全部词根'
                : '全部单词',
            busy: recoveryBusy,
            errorMessage: recoveryError,
            onResume: onResumeSession,
            onAbandonAndRestart: onAbandonAndRestartSession,
          ),
          const SizedBox(height: 20),
        ],
        if (dailyPlan != null) ...[
          _buildDailyPlanCard(
            context,
            dailyPlan,
            pauseNewWordsForCatchUp,
          ),
          const SizedBox(height: 16),
          if (dailyPlan.items.isNotEmpty) ...[
            FixtureAction(
              label: '开始今日学习',
              primary: true,
              onPressed: () async {
                await Navigator.of(context).push<bool>(
                  FixturePageRoute<bool>(
                    context: context,
                    builder: (_) => DailyReviewPage(
                      initialItems: dailyPlan.items,
                      ratingMode: preferences.ratingMode,
                      pronunciationAccent: preferences.pronunciationAccent,
                      autoPlayPronunciation: preferences.autoPlayPronunciation,
                    ),
                  ),
                );
                onStudyReturned?.call();
              },
            ),
            const SizedBox(height: 12),
            _buildFreePracticeRow(
              context,
              rootCount: rootCount,
              wordCount: wordCount,
              compactLabel: true,
            ),
          ] else
            _buildFreePracticeButtons(
              context,
              rootCount: rootCount,
              wordCount: wordCount,
            ),
        ] else
          _buildFreePracticeButtons(
            context,
            rootCount: rootCount,
            wordCount: wordCount,
          ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            button: true,
            label: '学习统计与难点词回顾',
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(vertical: 8),
              minimumSize: const Size(
                FixtureTokens.touchTarget,
                FixtureTokens.touchTarget,
              ),
              onPressed: () => Navigator.of(context).push<void>(
                FixturePageRoute<void>(
                  context: context,
                  builder: (_) => const ReviewStatsPage(),
                ),
              ),
              child: ExcludeSemantics(
                child: Text(
                  '学习统计与难点词回顾  ›',
                  style: TextStyle(
                    color: FixtureTokens.accent(context),
                    fontWeight: FixtureTypography.bodyWeight,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '本地词库已就绪 · $rootCount 个词根 · $wordCount 个单词 · 学习记录保存在本机。',
          style: text.textStyle.copyWith(
            color: FixtureTokens.secondary(context),
            height: 1.4,
          ),
        ),
      ],
  };

  Widget _buildDailyPlanCard(
    BuildContext context,
    DailyStudyPlan plan,
    bool pauseNewWordsForCatchUp,
  ) {
    final secondary = FixtureTokens.secondary(context);
    if (plan.items.isEmpty) {
      return FixturePanel(
        children: [
          Semantics(
            liveRegion: true,
            child: const FixtureHeading('今日计划已完成'),
          ),
          Text(
            '已完成今日安排的复习与新学，可在下方进行自由练习。',
            style: TextStyle(color: secondary),
          ),
        ],
      );
    }

    return FixturePanel(
      children: [
        const FixtureHeading('今日计划'),
        Text(
          '待复习 ${plan.plannedReviewCount} · 新学 ${plan.plannedNewCount}',
          style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
        ),
        if (plan.buriedSiblingCount > 0)
          Text(
            '已为同族词错峰 ${plan.buriedSiblingCount} 项',
            style: TextStyle(color: secondary),
          ),
        if (plan.backlogRecoveryRecommended) ...[
          Text(
            '到期项较多，建议先完成核心复习。',
            style: TextStyle(
              color: FixtureTokens.accent(context),
              fontWeight: FixtureTypography.bodyWeight,
            ),
          ),
          if (onTogglePauseNewWords != null)
            Align(
              alignment: Alignment.centerLeft,
              child: CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () =>
                    onTogglePauseNewWords!(!pauseNewWordsForCatchUp),
                child: Text(
                  pauseNewWordsForCatchUp ? '恢复今日新词' : '今日仅复习，暂停新词',
                  style: TextStyle(color: FixtureTokens.accent(context)),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildFreePracticeRow(
    BuildContext context, {
    required int rootCount,
    required int wordCount,
    required bool compactLabel,
  }) => Wrap(
    spacing: 20,
    runSpacing: 8,
    children: [
      if (rootCount > 0)
        CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => _openFreeSession(context, StudyMode.roots),
          child: Text(
            compactLabel ? '按词根自由练习' : '开始词根学习',
            style: TextStyle(color: FixtureTokens.accent(context)),
          ),
        ),
      if (wordCount > 0)
        CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => _openFreeSession(context, StudyMode.words),
          child: Text(
            compactLabel ? '按单词自由练习' : '开始单词学习',
            style: TextStyle(color: FixtureTokens.accent(context)),
          ),
        ),
    ],
  );

  Widget _buildFreePracticeButtons(
    BuildContext context, {
    required int rootCount,
    required int wordCount,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (rootCount > 0)
        FixtureAction(
          label: '按词根自由练习',
          primary: true,
          onPressed: () => _openFreeSession(context, StudyMode.roots),
        ),
      if (rootCount > 0 && wordCount > 0) const SizedBox(height: 12),
      if (wordCount > 0)
        FixtureAction(
          label: '按单词自由练习',
          primary: rootCount == 0,
          onPressed: () => _openFreeSession(context, StudyMode.words),
        ),
    ],
  );

  Future<void> _openFreeSession(BuildContext context, StudyMode mode) async {
    await Navigator.of(context).push<bool>(
      FixturePageRoute<bool>(
        context: context,
        builder: (_) => StudySessionPage(
          mode: mode,
          title: mode == StudyMode.roots ? '词根学习' : '单词学习',
          contextLabel: mode == StudyMode.roots ? '全部词根' : '全部单词',
        ),
      ),
    );
    onStudyReturned?.call();
  }
}

/// Real-catalog-aware home page wired to v0.2 daily plan and ADR-029 providers.
class CatalogHomePage extends ConsumerStatefulWidget {
  const CatalogHomePage({super.key});

  @override
  ConsumerState<CatalogHomePage> createState() => _CatalogHomePageState();
}

class _CatalogHomePageState extends ConsumerState<CatalogHomePage> {
  HomeCatalogState _state = const HomeCatalogLoading();
  ResumableSession? _resumableSession;
  bool _recoveryBusy = false;
  String? _recoveryError;
  bool _pauseNewWordsForCatchUp = false;
  int _generation = 0;
  int? _lastOwnRevision;

  void _bumpStudyDataRevision() {
    _lastOwnRevision = ref.read(studyDataRevisionProvider) + 1;
    ref.read(studyDataRevisionProvider.notifier).bump();
  }

  Future<void> _onStudyReturned() async {
    _bumpStudyDataRevision();
    await _loadHomeState();
  }

  @override
  void initState() {
    super.initState();
    _loadHomeState();
  }

  Future<void> _loadHomeState() async {
    final generation = ++_generation;
    setState(() {
      _state = const HomeCatalogLoading();
      _recoveryError = null;
    });

    try {
      await ref.read(abandonStaleSessionsProvider)();
    } catch (_) {
      // Ignore cleanup errors to keep home loading resilient.
    }

    try {
      final results = await Future.wait<Object>([
        ref.read(getCatalogOverviewProvider)(),
        ref.read(findResumableSessionProvider)(),
        ref.read(getStudyPreferencesProvider)(),
        ref.read(getDailyStudyPlanProvider)(
          pauseNewWordsForCatchUp: _pauseNewWordsForCatchUp,
        ),
      ]);
      if (!mounted || generation != _generation) return;

      final overviewResult = results[0] as Result<CatalogOverview>;
      final resumableResult = results[1] as Result<ResumableSession?>;
      final prefsResult = results[2] as Result<StudyPreferences>;
      final planResult = results[3] as Result<DailyStudyPlan>;

      switch (overviewResult) {
        case Failure<CatalogOverview>():
          setState(() {
            _state = const HomeCatalogError();
            _resumableSession = null;
          });
          return;
        case Success<CatalogOverview>(:final value):
          final hasContent = value.rootCount > 0 || value.wordCount > 0;
          final preferences = switch (prefsResult) {
            Success<StudyPreferences>(:final value) => value,
            Failure<StudyPreferences>() => StudyPreferences.defaults,
          };
          final dailyPlan = switch (planResult) {
            Success<DailyStudyPlan>(:final value) => value,
            Failure<DailyStudyPlan>() => null,
          };
          setState(() {
            _state = hasContent
                ? HomeCatalogReady(
                    rootCount: value.rootCount,
                    wordCount: value.wordCount,
                    dailyPlan: dailyPlan,
                    preferences: preferences,
                    pauseNewWordsForCatchUp: _pauseNewWordsForCatchUp,
                  )
                : const HomeCatalogEmpty();
            _resumableSession = switch (resumableResult) {
              Success<ResumableSession?>(:final value) => value,
              Failure<ResumableSession?>() => null,
            };
          });
      }
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _state = const HomeCatalogError();
        _resumableSession = null;
      });
    }
  }

  Future<void> _togglePauseNewWords(bool pause) async {
    _pauseNewWordsForCatchUp = pause;
    await _loadHomeState();
  }

  Future<void> _resumeSession() async {
    final resumed = _resumableSession;
    if (_recoveryBusy || resumed == null) return;
    final mode = resumed.session.mode;
    await Navigator.of(context).push<bool>(
      FixturePageRoute<bool>(
        context: context,
        builder: (_) => StudySessionPage(
          mode: mode,
          resumableSession: resumed,
          title: mode == StudyMode.roots ? '词根学习' : '单词学习',
          contextLabel: mode == StudyMode.roots ? '全部词根' : '全部单词',
        ),
      ),
    );
    if (!mounted) return;
    await _onStudyReturned();
  }

  Future<void> _abandonAndRestartSession() async {
    final resumed = _resumableSession;
    if (_recoveryBusy || resumed == null) return;

    setState(() {
      _recoveryBusy = true;
      _recoveryError = null;
    });

    try {
      final result = await ref.read(abandonSessionProvider)(resumed.session.id);
      if (!mounted) return;
      switch (result) {
        case Failure<SessionSummary>():
          setState(() {
            _recoveryBusy = false;
            _recoveryError = '放弃上次会话失败，请重试。';
          });
          return;
        case Success<SessionSummary>():
          final mode = resumed.session.mode;
          setState(() {
            _recoveryBusy = false;
            _resumableSession = null;
            _recoveryError = null;
          });
          await Navigator.of(context).push<bool>(
            FixturePageRoute<bool>(
              context: context,
              builder: (_) => StudySessionPage(
                mode: mode,
                title: mode == StudyMode.roots ? '词根学习' : '单词学习',
                contextLabel: mode == StudyMode.roots ? '全部词根' : '全部单词',
              ),
            ),
          );
          if (!mounted) return;
          await _onStudyReturned();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _recoveryBusy = false;
        _recoveryError = '放弃上次会话失败，请重试。';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(studyDataRevisionProvider, (_, next) {
      if (next == _lastOwnRevision) return;
      _loadHomeState();
    });
    return LearnerHomeView(
      state: _state,
      resumableSession: _resumableSession,
      recoveryBusy: _recoveryBusy,
      recoveryError: _recoveryError,
      onRetry: _loadHomeState,
      onResumeSession: _resumeSession,
      onAbandonAndRestartSession: _abandonAndRestartSession,
      onTogglePauseNewWords: _togglePauseNewWords,
      onStudyReturned: _onStudyReturned,
    );
  }
}
